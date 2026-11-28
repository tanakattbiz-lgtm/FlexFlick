import FlexFlickCore
import Observation
import SwiftUI

/// 設定アプリ側での端末状態の判定（キーボードと同じ判定ロジックを使う）
@MainActor
@Observable
final class DeviceStateMonitor {
    var windowSize: CGSize = .zero
    var hingeStatus: HingeStatus?
    var hingeAngle: Double?

    func result(settings: DetectionSettings) -> DetectionResult {
        let signals = DeviceSignals(
            screenSize: windowSize == .zero ? nil : windowSize,
            containerWidth: windowSize.width,
            isLandscape: windowSize == .zero ? nil : windowSize.width > windowSize.height,
            hingeStatus: hingeStatus,
            hingeAngle: hingeAngle
        )
        return DeviceStateDetector.detect(signals, settings: settings)
    }
}

extension View {
    /// ウィンドウサイズとヒンジの状態を監視する
    func monitorDeviceState(_ monitor: DeviceStateMonitor) -> some View {
        background {
            GeometryReader { proxy in
                Color.clear
                    .onAppear { monitor.windowSize = proxy.size }
                    .onChange(of: proxy.size) { _, size in monitor.windowSize = size }
            }
            .ignoresSafeArea()
        }
        .modifier(HingeMonitorModifier(monitor: monitor))
    }
}

private struct HingeMonitorModifier: ViewModifier {
    let monitor: DeviceStateMonitor

    func body(content: Content) -> some View {
        if #available(iOS 27.1, *) {
            content.onHingeChange { _, context in
                guard let hinge = context.hinge else {
                    monitor.hingeStatus = nil
                    monitor.hingeAngle = nil
                    return
                }
                switch hinge.status {
                case .closed: monitor.hingeStatus = .closed
                case .partiallyOpen: monitor.hingeStatus = .partiallyOpen
                case .fullyOpen: monitor.hingeStatus = .fullyOpen
                default: monitor.hingeStatus = .unknown
                }
                monitor.hingeAngle = hinge.angle.degrees
            }
        } else {
            content
        }
    }
}
