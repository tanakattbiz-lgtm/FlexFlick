import UIKit

/// 描画に必要な情報一式
public struct KeyboardRenderModel {
    public var configuration: StateConfiguration
    public var engineState: EngineState
    public var systemIsDark: Bool
    public var needsInputModeSwitchKey: Bool
    public var toolbar: ToolbarInfo

    public init(configuration: StateConfiguration, engineState: EngineState, systemIsDark: Bool, needsInputModeSwitchKey: Bool, toolbar: ToolbarInfo) {
        self.configuration = configuration
        self.engineState = engineState
        self.systemIsDark = systemIsDark
        self.needsInputModeSwitchKey = needsInputModeSwitchKey
        self.toolbar = toolbar
    }
}

/// キーボード本体のビュー。キーの描画とタッチ（タップ・フリック・長押し）の判定を行う。
/// 設定アプリのプレビューでも同じビューを使い、表示の差異をなくす。
public final class KeyboardView: UIView {
    // MARK: 外部への通知
    public var onKeyAction: ((KeyAction, KeyDefinition) -> Void)?
    public var onCandidate: ((Int) -> Void)?
    public var onToolbar: ((ToolbarAction) -> Void)?
    public var onEmoji: ((String) -> Void)?
    public var onEmojiBack: (() -> Void)?
    public var onPhrase: ((Phrase) -> Void)?
    public var onQuickMenu: ((QuickMenuAction) -> Void)?
    public var onSideSwitch: (() -> Void)?
    /// 地球儀キーのタッチイベント（UIInputViewController.handleInputModeList に渡す）
    public var onInputModeListEvent: ((UIView, UIEvent) -> Void)?
    public var onDeleteFromPanel: (() -> Void)?
    /// カーソル移動領域のスワイプによる移動
    public var onCursorMove: ((CursorPadTracker.Movement) -> Void)?

    /// false の場合はタッチを受け付けない（レイアウトエディターのプレビュー用）
    public var isInteractive = true

    public private(set) var model: KeyboardRenderModel?
    public private(set) var geometry: KeyboardGeometry?
    /// 必須キーが欠けていたため標準レイアウトで代替表示しているか
    public private(set) var isUsingFallbackLayout = false

    private let keyboardBackground = UIView()
    private let candidateBar = CandidateBarView()
    private let keysContainer = UIView()
    private let guideView = FlickGuideView()
    private let cursorPad = CursorPadView()
    private let sideSwitchButton = UIButton(type: .system)
    private let candidateList = CandidateListView()
    private let emojiPanel = EmojiPanelView()
    private let quickMenu = QuickMenuView()
    private let phraseList = PhraseListView()
    private var keyViews: [UUID: KeyView] = [:]
    private var theme = KeyboardTheme(design: KeyboardDesign(), systemIsDark: false)
    private let feedback = FeedbackPlayer()

    private enum Overlay {
        case none
        case candidates
        case quickMenu
        case phrases
    }

    private var overlay: Overlay = .none
    private var activeTouches: [ObjectIdentifier: TouchState] = [:]
    private var inputModeTouch: UITouch?
    /// カーソル移動領域で操作中のタッチ
    private var cursorTouch: UITouch?
    private var cursorTracker: CursorPadTracker?
    private var lastFireTime: TimeInterval = 0

    private final class TouchState {
        let touch: UITouch
        let key: KeyDefinition
        let keyRect: CGRect
        let start: CGPoint
        var physicalDirection: FlickDirection = .center
        var direction: FlickDirection = .center
        var consumed = false
        var guideShown = false
        var guideTimer: Timer?
        var longPressTimer: Timer?
        var repeatTimer: Timer?
        var repeatCount = 0

        init(touch: UITouch, key: KeyDefinition, keyRect: CGRect, start: CGPoint) {
            self.touch = touch
            self.key = key
            self.keyRect = keyRect
            self.start = start
        }

        func invalidateTimers() {
            guideTimer?.invalidate()
            longPressTimer?.invalidate()
            repeatTimer?.invalidate()
            guideTimer = nil
            longPressTimer = nil
            repeatTimer = nil
        }
    }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        clipsToBounds = true
        keyboardBackground.isUserInteractionEnabled = false
        keysContainer.isUserInteractionEnabled = false
        addSubview(keyboardBackground)
        addSubview(candidateBar)
        addSubview(keysContainer)
        keysContainer.addSubview(cursorPad)
        addSubview(sideSwitchButton)
        for view in [candidateList, emojiPanel, quickMenu, phraseList] as [UIView] {
            view.isHidden = true
            addSubview(view)
        }
        addSubview(guideView)
        guideView.hide()

        sideSwitchButton.addAction(UIAction { [weak self] _ in self?.onSideSwitch?() }, for: .touchUpInside)
        sideSwitchButton.accessibilityLabel = "キーボードの位置を切り替え"
        candidateBar.onSelect = { [weak self] index in
            self?.onCandidate?(index)
            self?.closeOverlay()
        }
        candidateBar.onExpand = { [weak self] in self?.showOverlay(.candidates) }
        candidateBar.onToolbar = { [weak self] action in self?.onToolbar?(action) }
        candidateList.onSelect = { [weak self] index in
            self?.onCandidate?(index)
            self?.closeOverlay()
        }
        candidateList.onClose = { [weak self] in self?.closeOverlay() }
        emojiPanel.onSelect = { [weak self] emoji in self?.onEmoji?(emoji) }
        emojiPanel.onBack = { [weak self] in self?.onEmojiBack?() }
        emojiPanel.onDelete = { [weak self] in self?.onDeleteFromPanel?() }
        quickMenu.onAction = { [weak self] action in
            if case .close = action { self?.closeOverlay() }
            self?.onQuickMenu?(action)
        }
        phraseList.onSelect = { [weak self] phrase in
            self?.onPhrase?(phrase)
            self?.closeOverlay()
        }
        phraseList.onClose = { [weak self] in self?.closeOverlay() }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - 更新

    public func update(_ model: KeyboardRenderModel) {
        let previous = self.model
        self.model = model
        let newTheme = KeyboardTheme(design: model.configuration.design, systemIsDark: model.systemIsDark)
        let themeChanged = newTheme.isDark != theme.isDark || newTheme.design != theme.design
        theme = newTheme
        feedback.apply(model.configuration.flick)

        if previous?.configuration.frame != model.configuration.frame || previous?.configuration.cursorPad != model.configuration.cursorPad {
            setNeedsLayout()
        }
        if previous?.engineState.mode != model.engineState.mode || themeChanged {
            if model.engineState.mode == .emoji { emojiPanel.reload(theme: theme) }
        }
        emojiPanel.isHidden = model.engineState.mode != .emoji
        if overlay == .candidates {
            if model.engineState.candidates.isEmpty {
                closeOverlay()
            } else {
                candidateList.update(candidates: model.engineState.candidates, selectedIndex: model.engineState.selectedCandidateIndex, theme: theme)
            }
        }
        applyStaticColors()
        candidateBar.update(
            candidates: Array(model.engineState.candidates.prefix(model.configuration.design.candidateMaxCount)),
            selectedIndex: model.engineState.selectedCandidateIndex,
            toolbar: model.toolbar,
            theme: theme
        )
        reloadKeys()
        layoutCursorPad()
    }

    private func layoutCursorPad() {
        guard let model, let rect = geometry?.cursorPadRect else {
            cursorPad.isHidden = true
            return
        }
        cursorPad.isHidden = false
        cursorPad.frame = rect
        cursorPad.configure(theme: theme, settings: model.configuration.cursorPad)
    }

    private func applyStaticColors() {
        guard let model else { return }
        backgroundColor = theme.background
        keyboardBackground.backgroundColor = .clear
        keyboardBackground.layer.cornerRadius = model.configuration.design.keyboardCornerRadius
        sideSwitchButton.tintColor = theme.subText
    }

    /// 現在のモードで表示するレイアウト（必須キーが欠けていれば標準レイアウトで復旧）
    public var currentLayout: KeyLayout {
        guard let model else { return DefaultLayouts.kana() }
        let mode = model.engineState.mode
        let layout = model.configuration.layouts[mode]
        return layout.containsRequiredActions(for: mode) ? layout : model.configuration.layouts.defaultLayout(for: mode)
    }

    private func reloadKeys() {
        guard let model, let geometry else { return }
        let mode = model.engineState.mode
        let configured = model.configuration.layouts[mode]
        isUsingFallbackLayout = !configured.containsRequiredActions(for: mode)
        let layout = currentLayout
        var used = Set<UUID>()
        for key in layout.keys where !key.isHidden {
            used.insert(key.id)
            let view = keyViews[key.id] ?? {
                let view = KeyView()
                keysContainer.addSubview(view)
                keyViews[key.id] = view
                return view
            }()
            view.frame = LayoutEngine.keyRect(for: key, in: layout, keysRect: geometry.keysRect)
            view.configure(appearance(for: key, model: model), theme: theme)
        }
        for (id, view) in keyViews where !used.contains(id) {
            view.removeFromSuperview()
            keyViews[id] = nil
        }
    }

    /// キーの表示文字を決める（未指定ならタップ動作と入力状態から自動決定）
    func appearance(for key: KeyDefinition, model: KeyboardRenderModel) -> KeyAppearance {
        let design = model.configuration.design
        var title = key.label
        var symbol = key.icon
        if title == nil, symbol == nil {
            switch key.actions.tap {
            case .space:
                title = model.engineState.spaceLabel
            case .returnKey:
                title = model.engineState.returnLabel
            case .globeOrEmoji:
                symbol = model.needsInputModeSwitchKey ? "globe" : "face.smiling"
            case .input(let text):
                let state = model.engineState
                let upper = state.mode == .alphabet && (state.isUppercaseNext || state.isCapsLock) && text.count == 1
                title = upper ? text.uppercased() : text
            case .shift:
                let state = model.engineState
                symbol = state.isCapsLock ? "capslock.fill" : (state.isUppercaseNext ? "shift.fill" : "shift")
            default:
                symbol = key.actions.tap.defaultSymbolName
                if symbol == nil { title = key.actions.tap.shortLabel }
            }
        }
        var subTitle = key.subLabel
        if subTitle == nil, design.showSubLabels, key.actions.hasFlickActions {
            subTitle = [key.actions.left, key.actions.up, key.actions.right, key.actions.down]
                .map(\.shortLabel).filter { !$0.isEmpty }.joined()
        }
        let fontSize: CGFloat
        if let custom = key.fontSize {
            fontSize = custom
        } else if key.style == .normal {
            fontSize = (title?.count ?? 1) >= 3 ? design.fontSize * 0.72 : design.fontSize
        } else {
            fontSize = symbol != nil ? design.specialFontSize * 1.25 : design.specialFontSize
        }
        let highlighted = key.style == .accent && model.engineState.returnLabel != "改行"
        return KeyAppearance(
            title: title,
            symbolName: symbol,
            subTitle: subTitle,
            style: key.style,
            highlighted: highlighted,
            fontSize: fontSize,
            cornerRadius: key.cornerRadius ?? design.keyCornerRadius,
            labelOffset: CGPoint(x: key.labelOffsetX, y: key.labelOffsetY),
            color: key.color,
            textColor: key.textColor
        )
    }

    // MARK: - レイアウト

    public func preferredHeight(forWidth width: CGFloat) -> CGFloat {
        guard let model else { return 260 }
        return LayoutEngine.geometry(for: model.configuration.frame, containerWidth: width).containerSize.height
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        guard let model, bounds.width > 0 else { return }
        let geometry = LayoutEngine.geometry(
            for: model.configuration.frame,
            cursorPad: model.configuration.cursorPad,
            containerWidth: bounds.width,
            maximumHeight: max(bounds.height, 120)
        )
        self.geometry = geometry
        keyboardBackground.frame = geometry.keyboardRect
        candidateBar.frame = geometry.candidateRect
        candidateBar.isHidden = geometry.candidateRect.height < 8
        keysContainer.frame = bounds
        guideView.frame = bounds
        let panelRect = CGRect(
            x: geometry.keyboardRect.minX,
            y: geometry.candidateRect.maxY,
            width: geometry.keyboardRect.width,
            height: geometry.keyboardRect.maxY - geometry.candidateRect.maxY
        )
        emojiPanel.frame = panelRect
        candidateList.frame = panelRect
        quickMenu.frame = panelRect
        phraseList.frame = panelRect
        layoutSideSwitchButton(geometry: geometry, frame: model.configuration.frame)
        reloadKeys()
        layoutCursorPad()
    }

    private func layoutSideSwitchButton(geometry: KeyboardGeometry, frame: KeyboardFrame) {
        let leftSpace = geometry.keyboardRect.minX
        let rightSpace = bounds.width - geometry.keyboardRect.maxX
        let minimum: CGFloat = 36
        guard frame.showSideSwitchButton, max(leftSpace, rightSpace) >= minimum, frame.alignment != .center else {
            sideSwitchButton.isHidden = true
            return
        }
        sideSwitchButton.isHidden = false
        let onLeft = leftSpace > rightSpace
        let width = min(60, onLeft ? leftSpace : rightSpace)
        let configuration = UIImage.SymbolConfiguration(pointSize: 22, weight: .medium)
        sideSwitchButton.setImage(UIImage(systemName: onLeft ? "chevron.compact.left" : "chevron.compact.right", withConfiguration: configuration), for: .normal)
        sideSwitchButton.frame = CGRect(
            x: onLeft ? (leftSpace - width) / 2 : geometry.keyboardRect.maxX + (rightSpace - width) / 2,
            y: geometry.keysRect.midY - 40,
            width: width,
            height: 80
        )
    }

    // MARK: - オーバーレイ

    private func showOverlay(_ overlay: Overlay) {
        closeOverlay()
        self.overlay = overlay
        guard let model else { return }
        switch overlay {
        case .none:
            break
        case .candidates:
            candidateList.update(candidates: model.engineState.candidates, selectedIndex: model.engineState.selectedCandidateIndex, theme: theme)
            candidateList.isHidden = false
        case .quickMenu:
            quickMenu.isHidden = false
        case .phrases:
            phraseList.isHidden = false
        }
    }

    public func showQuickMenu(_ menu: QuickMenuModel) {
        showOverlay(.quickMenu)
        quickMenu.update(menu, theme: theme)
    }

    public func updateQuickMenu(_ menu: QuickMenuModel) {
        guard overlay == .quickMenu else { return }
        quickMenu.update(menu, theme: theme)
    }

    public func showPhrases(_ phrases: [Phrase]) {
        showOverlay(.phrases)
        phraseList.update(phrases: phrases, theme: theme)
    }

    public func closeOverlay() {
        overlay = .none
        candidateList.isHidden = true
        quickMenu.isHidden = true
        phraseList.isHidden = true
    }

    // MARK: - タッチ処理

    public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard isInteractive, let model, let geometry else { return }
        for touch in touches {
            let point = touch.location(in: self)
            // カーソル操作中は、ほかの指が触れても文字を入力しない
            if cursorTouch != nil { continue }
            // 新しいタッチが始まったら、押下中のキーを先に確定する（連続入力の取りこぼし防止）
            for state in activeTouches.values where !state.consumed {
                finish(state, cancelled: false)
            }
            if let padRect = geometry.cursorPadRect, padRect.insetBy(dx: -2, dy: -2).contains(point) {
                beginCursorTouch(touch, at: point, settings: model.configuration.cursorPad)
                continue
            }
            let layout = currentLayout
            guard let key = LayoutEngine.key(at: point, in: layout, keysRect: geometry.keysRect) else { continue }
            if isInputModeKey(key), let event {
                inputModeTouch = touch
                keyViews[key.id]?.isPressed = true
                onInputModeListEvent?(self, event)
                continue
            }
            let rect = LayoutEngine.keyRect(for: key, in: layout, keysRect: geometry.keysRect)
            let state = TouchState(touch: touch, key: key, keyRect: rect, start: point)
            activeTouches[ObjectIdentifier(touch)] = state
            keyViews[key.id]?.isPressed = true
            feedback.prepare()
            scheduleTimers(for: state, model: model)
        }
    }

    private func isInputModeKey(_ key: KeyDefinition) -> Bool {
        guard let model else { return false }
        switch key.actions.tap {
        case .nextKeyboard: return true
        case .globeOrEmoji: return model.needsInputModeSwitchKey
        default: return false
        }
    }

    private func scheduleTimers(for state: TouchState, model: KeyboardRenderModel) {
        let flick = model.configuration.flick
        if flick.showGuide, state.key.actions.hasFlickActions {
            state.guideTimer = Timer.scheduledTimer(withTimeInterval: max(0.01, flick.guideDelay), repeats: false) { [weak self, weak state] _ in
                MainActor.assumeIsolated {
                    guard let self, let state, !state.consumed else { return }
                    state.guideShown = true
                    self.updateGuide(for: state)
                }
            }
        }
        let longPress = state.key.actions.longPress
        if longPress.isDeletion {
            let delay = model.configuration.delete.repeatDelay
            state.longPressTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self, weak state] _ in
                MainActor.assumeIsolated {
                    guard let self, let state, state.direction == .center, !state.consumed else { return }
                    state.consumed = true
                    self.guideView.hide()
                    self.startRepeat(state)
                }
            }
        } else if !longPress.isNone {
            state.longPressTimer = Timer.scheduledTimer(withTimeInterval: flick.longPressDuration, repeats: false) { [weak self, weak state] _ in
                MainActor.assumeIsolated {
                    guard let self, let state, state.direction == .center, !state.consumed else { return }
                    state.consumed = true
                    self.guideView.hide()
                    self.fire(longPress, key: state.key)
                }
            }
        }
    }

    private func startRepeat(_ state: TouchState) {
        guard let model else { return }
        let settings = model.configuration.delete
        fire(state.key.actions.longPress, key: state.key, ignoreInterval: true)
        state.repeatCount = 1
        func schedule(_ interval: TimeInterval) {
            state.repeatTimer?.invalidate()
            state.repeatTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self, weak state] _ in
                MainActor.assumeIsolated {
                    guard let self, let state else { return }
                    self.fire(state.key.actions.longPress, key: state.key, ignoreInterval: true)
                    state.repeatCount += 1
                    // 一定回数続いたら加速する
                    if settings.repeatAcceleration, state.repeatCount == 15 {
                        schedule(settings.repeatInterval * 0.5)
                    }
                }
            }
        }
        schedule(settings.repeatInterval)
    }

    public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let model else { return }
        for touch in touches {
            if touch == inputModeTouch, let event {
                onInputModeListEvent?(self, event)
                continue
            }
            if touch == cursorTouch {
                moveCursorTouch(touch, event: event)
                continue
            }
            guard let state = activeTouches[ObjectIdentifier(touch)], !state.consumed else { continue }
            let point = touch.location(in: self)
            let translation = CGVector(dx: point.x - state.start.x, dy: point.y - state.start.y)
            let flick = model.configuration.flick
            let physical = FlickResolver.physicalDirection(for: translation, settings: flick)
            let logical = flick.logicalDirection(for: physical)
            guard logical != state.direction || physical != state.physicalDirection else { continue }
            state.physicalDirection = physical
            state.direction = logical
            if logical != .center {
                // フリックが始まったら長押しは無効
                state.longPressTimer?.invalidate()
                state.longPressTimer = nil
            }
            if flick.commitTiming == .onDirection, logical != .center, !state.key.actions[logical].isNone {
                state.consumed = true
                fire(state.key.actions[logical], key: state.key)
                guideView.hide()
                continue
            }
            if flick.showGuide, state.key.actions.hasFlickActions {
                updateGuide(for: state)
            }
        }
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            if touch == inputModeTouch {
                if let event { onInputModeListEvent?(self, event) }
                releaseInputModeTouch()
                continue
            }
            if touch == cursorTouch {
                endCursorTouch()
                continue
            }
            guard let state = activeTouches[ObjectIdentifier(touch)] else { continue }
            finish(state, cancelled: false)
        }
    }

    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            if touch == inputModeTouch {
                if let event { onInputModeListEvent?(self, event) }
                releaseInputModeTouch()
                continue
            }
            if touch == cursorTouch {
                endCursorTouch()
                continue
            }
            guard let state = activeTouches[ObjectIdentifier(touch)] else { continue }
            finish(state, cancelled: true)
        }
    }

    // MARK: カーソル移動領域

    private func beginCursorTouch(_ touch: UITouch, at point: CGPoint, settings: CursorPadSettings) {
        cursorTouch = touch
        cursorTracker = CursorPadTracker(settings: settings, start: point, time: touch.timestamp)
        cursorPad.isActive = true
        guideView.hide()
        if settings.hapticsEnabled { feedback.prepareCursorTick() }
    }

    private func moveCursorTouch(_ touch: UITouch, event: UIEvent?) {
        guard var tracker = cursorTracker else { return }
        // 指の動きを取りこぼさないよう、まとめて届いた途中の位置も順に処理する
        let samples = event?.coalescedTouches(for: touch) ?? [touch]
        var total = CursorPadTracker.Movement.zero
        for sample in samples {
            let movement = tracker.move(to: sample.location(in: self), time: sample.timestamp)
            total.characters += movement.characters
            total.lines += movement.lines
        }
        cursorTracker = tracker
        guard !total.isZero else { return }
        if tracker.settings.hapticsEnabled { feedback.cursorTick() }
        onCursorMove?(total)
    }

    private func endCursorTouch() {
        cursorTouch = nil
        cursorTracker = nil
        cursorPad.isActive = false
    }

    private func releaseInputModeTouch() {
        inputModeTouch = nil
        keyViews.values.forEach { $0.isPressed = false }
    }

    private func finish(_ state: TouchState, cancelled: Bool) {
        state.invalidateTimers()
        if !cancelled, !state.consumed {
            let action = state.key.actions[state.direction]
            fire(action, key: state.key)
        }
        state.consumed = true
        keyViews[state.key.id]?.isPressed = false
        activeTouches[ObjectIdentifier(state.touch)] = nil
        if activeTouches.isEmpty { guideView.hide() }
    }

    private func fire(_ action: KeyAction, key: KeyDefinition, ignoreInterval: Bool = false) {
        guard let model, !action.isNone else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if !ignoreInterval, now - lastFireTime < model.configuration.flick.minimumInterval {
            return
        }
        lastFireTime = now
        let kind: FeedbackKind
        if action.isDeletion {
            kind = .delete
        } else if key.style == .normal {
            kind = .character
        } else {
            kind = .modifier
        }
        feedback.play(kind)
        onKeyAction?(action, key)
    }

    private func updateGuide(for state: TouchState) {
        guard let model else { return }
        let flick = model.configuration.flick
        var labels: [FlickDirection: String] = [:]
        for physical in FlickDirection.allCases {
            let logical = flick.logicalDirection(for: physical)
            var label = state.key.actions[logical].shortLabel
            if logical == .center, let title = state.key.label, !state.key.actions.tap.isInputAction {
                label = title
            }
            labels[physical] = label
        }
        guideView.show(
            keyRect: state.keyRect,
            labels: labels,
            active: state.physicalDirection,
            showAll: state.guideShown,
            scale: CGFloat(flick.guideScale),
            theme: theme,
            fontSize: model.configuration.design.fontSize
        )
    }

    // MARK: - プレビュー用

    /// 指定したキーの描画矩形（レイアウトエディターの重ね表示に使う）
    public func rect(forKey id: UUID) -> CGRect? {
        guard let geometry, let key = currentLayout.key(id: id) else { return nil }
        return LayoutEngine.keyRect(for: key, in: currentLayout, keysRect: geometry.keysRect)
    }
}

extension KeyAction {
    var isInputAction: Bool {
        if case .input = self { return true }
        return false
    }
}
