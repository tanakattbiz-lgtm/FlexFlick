import CoreMotion
import FlexFlickCore
import UIKit

/// カスタムキーボード拡張のエントリーポイント
final class KeyboardViewController: UIInputViewController {
    private var controller: KeyboardController!
    private var heightConstraint: NSLayoutConstraint?
    private let store = SettingsStore.shared()
    private var settingsDate: Date?
    private var settingsObserver: SettingsChangeObserver?
    private let motionManager = CMMotionManager()
    private var hingeStatus: HingeStatus?
    private var hingeAngle: Double?
    private var gravity: SIMD3<Double>?
    private var lastDocumentID: UUID?
    private var lastWidth: CGFloat = 0
    private var lastLandscape: Bool?

    override func viewDidLoad() {
        super.viewDidLoad()
        let loaded = store.load()
        settingsDate = store.modificationDate

        let document = ProxyTextDocument { [unowned self] in self.textDocumentProxy }
        controller = KeyboardController(document: document, converter: AzooKeyConverter(), settings: loaded.settings)
        controller.onNextKeyboard = { [weak self] in self?.advanceToNextInputMode() }
        controller.onInputModeListEvent = { [weak self] view, event in self?.handleInputModeList(from: view, with: event) }
        controller.onDismiss = { [weak self] in self?.dismissKeyboard() }
        controller.onSettingsChanged = { [weak self] settings in self?.persist(settings) }
        controller.onPreferredHeightChange = { [weak self] height in self?.updateHeight(height) }
        controller.onStateChange = { [weak self] state, detection in self?.recordStatus(state: state, detection: detection) }

        let keyboardView = controller.view
        keyboardView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(keyboardView)
        NSLayoutConstraint.activate([
            keyboardView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            keyboardView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            keyboardView.topAnchor.constraint(equalTo: view.topAnchor),
            keyboardView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        let height = view.heightAnchor.constraint(equalToConstant: 262)
        height.priority = UILayoutPriority(999)
        height.isActive = true
        heightConstraint = height

        installHingeObserver()
        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitHorizontalSizeClass.self]) { (self: Self, _) in
            self.updateEnvironment()
        }
        settingsObserver = SettingsChangeObserver { [weak self] in self?.reloadSettingsIfNeeded(force: true) }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reloadSettingsIfNeeded(force: false)
        updateEnvironment()
        if let mode = InputEngine.preferredMode(for: textDocumentProxy.keyboardType ?? .default) {
            controller.engine.setMode(mode)
        } else if controller.engine.state.mode != .kana {
            controller.engine.setMode(.kana)
        }
        lastDocumentID = textDocumentProxy.documentIdentifier
        updateMotionUpdates()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        controller.engine.finishComposition()
        motionManager.stopDeviceMotionUpdates()
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        controller.needsInputModeSwitchKey = needsInputModeSwitchKey
        updateEnvironment()
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        coordinator.animate(alongsideTransition: nil) { [weak self] _ in self?.updateEnvironment() }
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        // 別の入力欄に移った場合は未確定状態を破棄する（ホスト側で既に確定されている）
        let id = textDocumentProxy.documentIdentifier
        if id != lastDocumentID {
            lastDocumentID = id
            controller.engine.documentDidChange()
            if let mode = InputEngine.preferredMode(for: textDocumentProxy.keyboardType ?? .default) {
                controller.engine.setMode(mode)
            }
        }
        controller.systemIsDark = isDarkAppearance
        controller.engine.refreshDisplay()
    }

    // MARK: - 端末状態

    private var isDarkAppearance: Bool {
        textDocumentProxy.keyboardAppearance == .dark || traitCollection.userInterfaceStyle == .dark
    }

    private func updateEnvironment() {
        guard let controller else { return }
        controller.systemIsDark = isDarkAppearance
        let width = view.bounds.width
        guard width > 0 else { return }
        let scene = view.window?.windowScene
        let screenSize = scene?.screen.bounds.size
        var landscape: Bool?
        if let orientation = scene?.effectiveGeometry.interfaceOrientation, orientation != .unknown {
            landscape = orientation.isLandscape
        } else if let screenSize {
            landscape = screenSize.width > screenSize.height
        }
        let signals = DeviceSignals(
            screenSize: screenSize,
            containerWidth: width,
            isLandscape: landscape,
            hingeStatus: hingeStatus,
            hingeAngle: hingeAngle,
            gravity: gravity
        )
        // 幅や向きが変わった（開閉・回転）場合は即時に切り替える
        let immediate = abs(width - lastWidth) > 1 || landscape != lastLandscape
        lastWidth = width
        lastLandscape = landscape
        controller.updateSignals(signals, immediate: immediate)
    }

    private func installHingeObserver() {
        guard #available(iOS 27.1, *) else { return }
        let interaction = UIHingeInteraction { [weak self] _, update in
            guard let self else { return }
            if let hinge = update.hinge {
                switch hinge.status {
                case .closed: self.hingeStatus = .closed
                case .partiallyOpen: self.hingeStatus = .partiallyOpen
                case .fullyOpen: self.hingeStatus = .fullyOpen
                default: self.hingeStatus = .unknown
                }
                self.hingeAngle = Double(hinge.angle) * 180 / .pi
            } else {
                // ヒンジ情報が得られない環境では画面サイズによる判定に切り替える
                self.hingeStatus = nil
                self.hingeAngle = nil
            }
            self.updateEnvironment()
        }
        view.addInteraction(interaction)
    }

    private func updateMotionUpdates() {
        guard controller.settings.detection.needsMotion, motionManager.isDeviceMotionAvailable else {
            motionManager.stopDeviceMotionUpdates()
            gravity = nil
            return
        }
        guard !motionManager.isDeviceMotionActive else { return }
        motionManager.deviceMotionUpdateInterval = 0.2
        motionManager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let g = motion?.gravity else { return }
            self.gravity = SIMD3(g.x, g.y, g.z)
            self.updateEnvironment()
        }
    }

    // MARK: - 設定

    private func reloadSettingsIfNeeded(force: Bool) {
        let date = store.modificationDate
        guard force || date != settingsDate else { return }
        settingsDate = date
        controller.apply(settings: store.load().settings)
        updateMotionUpdates()
    }

    /// キーボード上での変更（プロファイル切替・位置切替）を保存する。
    /// フルアクセスがない場合は App Group に書き込めないため、このセッション内だけ反映する。
    private func persist(_ settings: AppSettings) {
        guard hasFullAccess, SharedContainer.isGroupAccessible else { return }
        try? store.save(settings)
        settingsDate = store.modificationDate
    }

    private var lastRecordedState: DeviceState?

    /// 本体アプリに有効化状況・判定結果を伝えるための記録（App Group に書き込める場合のみ）
    private func recordStatus(state: DeviceState, detection: DetectionResult?) {
        guard state != lastRecordedState else { return }
        lastRecordedState = state
        KeyboardStatus(
            lastLaunch: Date(),
            hasFullAccess: hasFullAccess,
            lastState: state,
            detectionReason: detection?.reason ?? "",
            containerWidth: Double(view.bounds.width)
        ).save()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        lastRecordedState = nil
        recordStatus(state: controller.currentState, detection: controller.detection)
    }

    private func updateHeight(_ height: CGFloat) {
        guard let heightConstraint, abs(heightConstraint.constant - height) > 0.5 else { return }
        heightConstraint.constant = height
    }
}
