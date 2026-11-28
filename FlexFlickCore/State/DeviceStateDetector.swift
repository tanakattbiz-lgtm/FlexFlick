import CoreGraphics
import Foundation

/// ヒンジの状態（UIHinge.Status を OS バージョンに依存しない形で保持する）
public enum HingeStatus: String, Codable, Sendable {
    case unknown
    case closed
    case partiallyOpen
    case fullyOpen
}

/// 状態判定に使う端末情報。取得できない項目は nil。
public struct DeviceSignals: Equatable, Sendable {
    /// キーボードが表示されている画面の大きさ（取得できれば）
    public var screenSize: CGSize?
    /// キーボード領域の幅（常に取得可能）
    public var containerWidth: CGFloat
    /// 画面の向きが横か（取得できれば）
    public var isLandscape: Bool?
    public var hingeStatus: HingeStatus?
    /// ヒンジ角度（度）
    public var hingeAngle: Double?
    /// 重力ベクトル（端末座標系, 単位 G）
    public var gravity: SIMD3<Double>?

    public init(
        screenSize: CGSize? = nil,
        containerWidth: CGFloat,
        isLandscape: Bool? = nil,
        hingeStatus: HingeStatus? = nil,
        hingeAngle: Double? = nil,
        gravity: SIMD3<Double>? = nil
    ) {
        self.screenSize = screenSize
        self.containerWidth = containerWidth
        self.isLandscape = isLandscape
        self.hingeStatus = hingeStatus
        self.hingeAngle = hingeAngle
        self.gravity = gravity
    }
}

/// 判定の内訳（ホーム画面・デバッグ表示用）
public struct DetectionResult: Equatable, Sendable {
    public var rawState: DeviceState
    public var state: DeviceState
    public var isOpen: Bool
    public var isLandscape: Bool
    public var reason: String
}

public enum DeviceStateDetector {
    public static func detect(_ signals: DeviceSignals, settings: DetectionSettings) -> DetectionResult {
        if !settings.autoDetect {
            return DetectionResult(
                rawState: settings.manualState,
                state: settings.manualState,
                isOpen: !settings.manualState.rawValue.hasPrefix("closed"),
                isLandscape: settings.manualState.isLandscape,
                reason: "手動で固定"
            )
        }

        // 向き
        let landscape: Bool
        if let isLandscape = signals.isLandscape {
            landscape = isLandscape
        } else if let size = signals.screenSize {
            landscape = size.width > size.height
        } else {
            landscape = false
        }

        // 開閉：ヒンジ情報 → 画面の縦横比 → 横幅の順で推定する
        var isOpen = false
        var halfOpen = false
        var reasons: [String] = []
        if settings.useHinge, let status = signals.hingeStatus, status != .unknown {
            switch status {
            case .closed:
                isOpen = false
            case .fullyOpen:
                isOpen = true
            case .partiallyOpen:
                isOpen = true
                if let angle = signals.hingeAngle {
                    halfOpen = (settings.halfOpenMinAngle...settings.halfOpenMaxAngle).contains(angle)
                } else {
                    halfOpen = true
                }
            case .unknown:
                break
            }
            reasons.append("ヒンジ: \(status.rawValue)" + (signals.hingeAngle.map { String(format: " %.0f°", $0) } ?? ""))
        } else if let size = signals.screenSize, size.width > 0, size.height > 0 {
            let aspect = max(size.width, size.height) / min(size.width, size.height)
            isOpen = Double(aspect) < settings.openAspectThreshold
            reasons.append(String(format: "画面比 %.2f", Double(aspect)))
        } else {
            isOpen = Double(signals.containerWidth) >= settings.openWidthThreshold && !landscape
            reasons.append(String(format: "幅 %.0fpt", Double(signals.containerWidth)))
        }

        var state: DeviceState
        if halfOpen {
            if settings.splitHalfOpen {
                // ヒンジが縦（横長の内側画面）ならブック、横ならノートPCスタイル
                let wide = signals.screenSize.map { $0.width > $0.height } ?? landscape
                state = wide ? .book : .laptop
            } else {
                state = .halfOpen
            }
        } else {
            switch (isOpen, landscape) {
            case (true, true): state = .openLandscape
            case (true, false): state = .openPortrait
            case (false, true): state = .closedLandscape
            case (false, false): state = .closedPortrait
            }
        }

        // 傾き・水平（モーションセンサー）
        if let g = signals.gravity {
            let flatCandidate = abs(g.z) >= settings.flatThreshold
            if flatCandidate, settings.enabledStates.contains(.flat) {
                state = .flat
                reasons.append("水平")
            } else if !flatCandidate {
                // 画面の正立方向に対する左右の傾き
                let roll = atan2(g.x, -g.y) * 180 / .pi
                if roll <= -settings.tiltAngle, roll > -150, settings.enabledStates.contains(.tiltLeft) {
                    state = .tiltLeft
                    reasons.append(String(format: "左傾き %.0f°", roll))
                } else if roll >= settings.tiltAngle, roll < 150, settings.enabledStates.contains(.tiltRight) {
                    state = .tiltRight
                    reasons.append(String(format: "右傾き %.0f°", roll))
                }
            }
        }

        let raw = state
        state = resolveEnabled(state, enabled: settings.enabledStates, isOpen: isOpen, isLandscape: landscape)
        return DetectionResult(rawState: raw, state: state, isOpen: isOpen, isLandscape: landscape, reason: reasons.joined(separator: " / "))
    }

    /// 無効化された状態を、有効な代替状態にたどる
    static func resolveEnabled(_ state: DeviceState, enabled: Set<DeviceState>, isOpen: Bool, isLandscape: Bool) -> DeviceState {
        var current = state
        var visited: Set<DeviceState> = []
        while !enabled.contains(current), !visited.contains(current) {
            visited.insert(current)
            current = current.fallback(isOpen: isOpen, isLandscape: isLandscape)
        }
        return enabled.contains(current) ? current : .closedPortrait
    }
}

/// 状態の誤判定による頻繁なレイアウト切り替えを防ぐ。
/// 新しい状態が一定時間続いた場合のみ確定する（回転・開閉など確実な変化は即時に反映）。
public struct DeviceStateStabilizer: Sendable {
    public private(set) var current: DeviceState?
    private var pending: DeviceState?
    private var pendingSince: Date?

    public init() {}

    /// - Parameters:
    ///   - immediate: 画面幅や向きが変わった場合など、即時に切り替えてよい変化か
    /// - Returns: 確定した状態
    public mutating func update(_ state: DeviceState, at date: Date, delay: TimeInterval, immediate: Bool) -> DeviceState {
        guard let current else {
            self.current = state
            return state
        }
        if state == current {
            pending = nil
            pendingSince = nil
            return current
        }
        if immediate || delay <= 0 {
            self.current = state
            pending = nil
            pendingSince = nil
            return state
        }
        if pending != state {
            pending = state
            pendingSince = date
            return current
        }
        if let since = pendingSince, date.timeIntervalSince(since) >= delay {
            self.current = state
            pending = nil
            pendingSince = nil
            return state
        }
        return current
    }

    public var hasPending: Bool { pending != nil }

    public mutating func reset() {
        current = nil
        pending = nil
        pendingSince = nil
    }
}
