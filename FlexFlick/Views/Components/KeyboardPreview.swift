import FlexFlickCore
import SwiftUI

/// プレビュー時に想定する画面幅（実機を開閉しなくても各状態を編集できるようにする）
enum PreviewWidths {
    static func defaultWidth(for state: DeviceState) -> Double {
        switch state {
        case .closedPortrait, .tiltLeft, .tiltRight, .flat: 402
        case .closedLandscape: 874
        case .openPortrait, .halfOpen, .book: 720
        case .openLandscape, .laptop: 960
        }
    }

    static func width(for state: DeviceState) -> Double {
        let stored = UserDefaults.standard.double(forKey: "previewWidth.\(state.rawValue)")
        return stored > 0 ? stored : defaultWidth(for: state)
    }

    static func setWidth(_ width: Double, for state: DeviceState) {
        UserDefaults.standard.set(width, forKey: "previewWidth.\(state.rawValue)")
    }
}

/// 実際のキーボードと同じ KeyboardView を使ったプレビュー
struct KeyboardPreview: UIViewRepresentable {
    var settings: AppSettings
    var profileID: UUID
    var state: DeviceState
    var mode: KeyboardMode
    var interactive: Bool
    var document: BufferTextDocument?
    var converter: JapaneseConverting?

    @Environment(\.colorScheme) private var colorScheme

    final class Coordinator {
        let controller: KeyboardController
        var lastSettings: AppSettings?
        var lastMode: KeyboardMode?

        @MainActor
        init(document: BufferTextDocument?, converter: JapaneseConverting?, settings: AppSettings) {
            controller = KeyboardController(document: document ?? BufferTextDocument(), converter: converter, settings: settings)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(document: document, converter: converter, settings: settings)
    }

    func makeUIView(context: Context) -> KeyboardView {
        let controller = context.coordinator.controller
        controller.forcedProfileID = profileID
        controller.forcedState = state
        return controller.view
    }

    func updateUIView(_ view: KeyboardView, context: Context) {
        let coordinator = context.coordinator
        let controller = coordinator.controller
        if coordinator.lastSettings != settings {
            coordinator.lastSettings = settings
            controller.apply(settings: settings)
        }
        if controller.forcedProfileID != profileID { controller.forcedProfileID = profileID }
        if controller.forcedState != state { controller.forcedState = state }
        if coordinator.lastMode != mode {
            coordinator.lastMode = mode
            controller.engine.setMode(mode)
        }
        controller.systemIsDark = colorScheme == .dark
        controller.needsInputModeSwitchKey = false
        view.isInteractive = interactive
        view.setNeedsLayout()
    }
}

/// 想定画面幅でキーボードを描画し、表示領域に収まるよう縮小する
struct ScaledKeyboardPreview: View {
    var settings: AppSettings
    var profileID: UUID
    var state: DeviceState
    var mode: KeyboardMode
    var interactive = false
    var document: BufferTextDocument?
    var converter: JapaneseConverting?
    var simulatedWidth: Double

    var body: some View {
        let configuration = (settings.profile(id: profileID) ?? settings.activeProfile).configuration(for: state)
        let height = LayoutEngine.geometry(for: configuration.frame, containerWidth: simulatedWidth).containerSize.height
        GeometryReader { proxy in
            let scale = min(1, proxy.size.width / simulatedWidth)
            KeyboardPreview(
                settings: settings,
                profileID: profileID,
                state: state,
                mode: mode,
                interactive: interactive,
                document: document,
                converter: converter
            )
            .frame(width: simulatedWidth, height: height)
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: simulatedWidth * scale, height: height * scale, alignment: .topLeading)
        }
        .aspectRatio(simulatedWidth / max(height, 1), contentMode: .fit)
        .accessibilityLabel("キーボードのプレビュー")
    }
}
