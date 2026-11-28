import UIKit

/// 設定・端末状態・入力エンジン・描画をまとめるコントローラー。
/// キーボード拡張と設定アプリ（プレビュー・入力テスト）で共通に使う。
@MainActor
public final class KeyboardController {
    public let view = KeyboardView()
    public let engine: InputEngine
    public private(set) var settings: AppSettings
    public private(set) var detection: DetectionResult?
    /// 確定した（安定化後の）端末状態
    public private(set) var currentState: DeviceState = .closedPortrait
    /// キーボード上で手動選択した端末状態（このセッションのみ）
    public var manualStateOverride: DeviceState? {
        didSet { reevaluateState(immediate: true) }
    }

    /// プレビュー用：表示する状態・プロファイルを固定する
    public var forcedState: DeviceState? {
        didSet { reevaluateState(immediate: true) }
    }
    public var forcedProfileID: UUID? {
        didSet { applyConfiguration() }
    }

    public var systemIsDark = false {
        didSet { if oldValue != systemIsDark { render() } }
    }
    public var needsInputModeSwitchKey = false {
        didSet { if oldValue != needsInputModeSwitchKey { render() } }
    }

    // MARK: ホストへの通知
    public var onNextKeyboard: (() -> Void)?
    public var onDismiss: (() -> Void)?
    public var onInputModeListEvent: ((UIView, UIEvent) -> Void)? {
        didSet { view.onInputModeListEvent = onInputModeListEvent }
    }
    /// キーボード上で設定が変更された（保存はホストが行う）
    public var onSettingsChanged: ((AppSettings) -> Void)?
    /// 必要な高さが変わった
    public var onPreferredHeightChange: ((CGFloat) -> Void)?
    /// 端末状態が変わった
    public var onStateChange: ((DeviceState, DetectionResult?) -> Void)?

    private var signals = DeviceSignals(containerWidth: 0)
    private var stabilizer = DeviceStateStabilizer()
    private var stabilizationTimer: Timer?
    private var lastPreferredHeight: CGFloat = 0

    public init(document: TextDocument, converter: JapaneseConverting?, settings: AppSettings) {
        self.settings = settings
        engine = InputEngine(document: document, converter: converter)
        engine.onStateChange = { [weak self] _ in self?.render() }
        engine.onHostRequest = { [weak self] request in self?.handle(request) }
        bindView()
        apply(settings: settings)
    }

    // MARK: - 設定

    public func apply(settings: AppSettings) {
        self.settings = settings
        engine.conversionSettings = settings.conversion
        engine.phrases = settings.phrases
        engine.converter?.apply(settings: settings.conversion, userDictionary: settings.userDictionary)
        reevaluateState(immediate: true)
        applyConfiguration()
    }

    public var currentProfile: KeyboardProfile {
        if let id = forcedProfileID, let profile = settings.profile(id: id) { return profile }
        return settings.profile(for: currentState)
    }

    public var currentConfiguration: StateConfiguration {
        currentProfile.configuration(for: currentState)
    }

    private func applyConfiguration() {
        let configuration = currentConfiguration
        engine.deleteSettings = configuration.delete
        engine.candidateLimit = configuration.design.candidateMaxCount
        render()
    }

    // MARK: - 端末状態

    /// 端末情報を更新する。
    /// - Parameter immediate: 幅や向きの変化など確実な変化のときは待たずに切り替える
    public func updateSignals(_ signals: DeviceSignals, immediate: Bool) {
        self.signals = signals
        reevaluateState(immediate: immediate)
    }

    private func reevaluateState(immediate: Bool) {
        if let forcedState {
            setState(forcedState, detection: nil)
            return
        }
        var detectionSettings = settings.detection
        if let manual = manualStateOverride {
            detectionSettings.autoDetect = false
            detectionSettings.manualState = manual
        }
        let result = DeviceStateDetector.detect(signals, settings: detectionSettings)
        detection = result
        let stable = stabilizer.update(result.state, at: Date(), delay: detectionSettings.stabilizationDelay, immediate: immediate)
        setState(stable, detection: result)
        stabilizationTimer?.invalidate()
        if stabilizer.hasPending {
            // 一定時間後に再判定して、状態が続いていれば切り替える
            stabilizationTimer = Timer.scheduledTimer(withTimeInterval: detectionSettings.stabilizationDelay + 0.05, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.reevaluateState(immediate: false) }
            }
        }
    }

    private func setState(_ state: DeviceState, detection: DetectionResult?) {
        let changed = state != currentState
        currentState = state
        if changed {
            // 状態が変わっても入力中の文字列や変換状態はそのまま維持する
            applyConfiguration()
        }
        onStateChange?(state, detection)
    }

    // MARK: - 描画

    public func render() {
        let profile = currentProfile
        let isManual = settings.profileLocked || manualStateOverride != nil || !settings.detection.autoDetect
        let model = KeyboardRenderModel(
            configuration: profile.configuration(for: currentState),
            engineState: engine.state,
            systemIsDark: systemIsDark,
            needsInputModeSwitchKey: needsInputModeSwitchKey,
            toolbar: ToolbarInfo(profileName: profile.name, stateName: currentState.displayName, isManual: isManual)
        )
        view.update(model)
        view.updateQuickMenu(quickMenuModel())
        let width = view.bounds.width > 0 ? view.bounds.width : signals.containerWidth
        if width > 0 {
            let height = view.preferredHeight(forWidth: width)
            if abs(height - lastPreferredHeight) > 0.5 {
                lastPreferredHeight = height
                onPreferredHeightChange?(height)
            }
        }
    }

    public func preferredHeight(forWidth width: CGFloat) -> CGFloat {
        view.preferredHeight(forWidth: width)
    }

    // MARK: - ビューからの入力

    private func bindView() {
        view.onKeyAction = { [weak self] action, _ in
            guard let self else { return }
            if case .globeOrEmoji = action, self.needsInputModeSwitchKey {
                self.onNextKeyboard?()
                return
            }
            self.engine.perform(action)
        }
        view.onCandidate = { [weak self] index in self?.engine.selectCandidate(at: index) }
        view.onToolbar = { [weak self] action in
            guard let self else { return }
            switch action {
            case .quickMenu: self.handle(.showQuickMenu)
            case .nextProfile: self.handle(.nextProfile)
            case .cycleAlignment: self.handle(.cycleAlignment)
            case .phrases: self.handle(.showPhrases)
            case .dismiss:
                self.engine.finishComposition()
                self.onDismiss?()
            }
        }
        view.onEmoji = { [weak self] emoji in self?.engine.insertDirect(emoji) }
        view.onEmojiBack = { [weak self] in self?.engine.setMode(.kana) }
        view.onDeleteFromPanel = { [weak self] in self?.engine.perform(.deleteBackward) }
        view.onPhrase = { [weak self] phrase in self?.engine.insertDirect(phrase.text) }
        view.onSideSwitch = { [weak self] in self?.handle(.cycleAlignment) }
        view.onCursorMove = { [weak self] movement in
            guard let self else { return }
            self.engine.moveCursor(byLines: movement.lines)
            self.engine.moveCursor(by: movement.characters)
        }
        view.onQuickMenu = { [weak self] action in self?.handle(action) }
    }

    private func handle(_ request: HostRequest) {
        switch request {
        case .nextKeyboard:
            onNextKeyboard?()
        case .dismissKeyboard:
            onDismiss?()
        case .nextProfile:
            let profiles = settings.profiles
            guard let index = profiles.firstIndex(where: { $0.id == currentProfile.id }), profiles.count > 1 else { return }
            settings.activeProfileID = profiles[(index + 1) % profiles.count].id
            // キーボード上で選んだプロファイルは自動切り替えで上書きされないよう固定する
            settings.profileLocked = true
            commitSettingsChange()
        case .cycleAlignment:
            let current = currentConfiguration.frame.alignment
            let next: KeyboardAlignment
            switch current {
            case .right: next = .left
            case .left: next = .right
            case .center: next = .right
            case .custom: next = currentConfiguration.frame.positionX >= 0.5 ? .left : .right
            }
            setAlignment(next)
        case .setAlignment(let alignment):
            setAlignment(alignment)
        case .showPhrases:
            view.showPhrases(settings.phrases)
        case .showQuickMenu:
            view.showQuickMenu(quickMenuModel())
        }
    }

    private func handle(_ action: QuickMenuAction) {
        switch action {
        case .selectProfile(let id):
            settings.activeProfileID = id
            settings.profileLocked = true
            commitSettingsChange()
        case .toggleLock:
            settings.profileLocked.toggle()
            commitSettingsChange()
        case .selectState(let state):
            manualStateOverride = state
            render()
        case .setAlignment(let alignment):
            setAlignment(alignment)
        case .openSettingsHint, .close:
            break
        }
    }

    private func setAlignment(_ alignment: KeyboardAlignment) {
        var profile = currentProfile
        var configuration = profile.configuration(for: currentState)
        configuration.frame.alignment = alignment
        configuration.frame.positionX = alignment == .left ? 0 : (alignment == .center ? 0.5 : 1)
        // 左右の余白も入れ替えて、反対側へ寄せたときに同じ見た目にする
        if alignment == .left, configuration.frame.marginLeft == 0 {
            configuration.frame.marginLeft = configuration.frame.marginRight
            configuration.frame.marginRight = 0
        } else if alignment == .right, configuration.frame.marginRight == 0 {
            configuration.frame.marginRight = configuration.frame.marginLeft
            configuration.frame.marginLeft = 0
        }
        profile.setConfiguration(configuration, for: currentState)
        settings.updateProfile(profile)
        commitSettingsChange()
    }

    private func commitSettingsChange() {
        applyConfiguration()
        onSettingsChanged?(settings)
    }

    private func quickMenuModel() -> QuickMenuModel {
        QuickMenuModel(
            profiles: settings.profiles.map { ($0.id, $0.name) },
            activeProfileID: currentProfile.id,
            profileLocked: settings.profileLocked,
            states: DeviceState.allCases,
            manualState: manualStateOverride,
            currentState: currentState,
            alignment: currentConfiguration.frame.alignment
        )
    }
}
