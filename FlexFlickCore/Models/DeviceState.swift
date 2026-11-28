import Foundation

/// 個別のキーボード設定を持つ端末状態
public enum DeviceState: String, Codable, CaseIterable, Identifiable, Sendable {
    case closedPortrait
    case closedLandscape
    case openPortrait
    case openLandscape
    case halfOpen
    case book
    case laptop
    case tiltLeft
    case tiltRight
    case flat

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .closedPortrait: "閉じた状態・縦"
        case .closedLandscape: "閉じた状態・横"
        case .openPortrait: "開いた状態・縦"
        case .openLandscape: "開いた状態・横"
        case .halfOpen: "半開き"
        case .book: "ブックスタイル"
        case .laptop: "ノートPCスタイル"
        case .tiltLeft: "左に傾けた状態"
        case .tiltRight: "右に傾けた状態"
        case .flat: "水平に置いた状態"
        }
    }

    public var symbolName: String {
        switch self {
        case .closedPortrait: "iphone"
        case .closedLandscape: "iphone.landscape"
        case .openPortrait: "rectangle.portrait.split.2x1"
        case .openLandscape: "rectangle.split.2x1"
        case .halfOpen: "book"
        case .book: "book.pages"
        case .laptop: "laptopcomputer"
        case .tiltLeft: "rotate.left"
        case .tiltRight: "rotate.right"
        case .flat: "rectangle.on.rectangle.angled"
        }
    }

    public var isLandscape: Bool {
        switch self {
        case .closedLandscape, .openLandscape, .laptop: true
        default: false
        }
    }

    /// 既定で自動判定に使う状態（傾き・水平は誤判定を避けるため既定では無効）
    public static let defaultEnabled: Set<DeviceState> = [
        .closedPortrait, .closedLandscape, .openPortrait, .openLandscape, .halfOpen,
    ]

    /// 状態が無効な場合に代わりに使う状態
    public func fallback(isOpen: Bool, isLandscape: Bool) -> DeviceState {
        switch self {
        case .closedPortrait, .openPortrait: return self
        case .closedLandscape: return .closedPortrait
        case .openLandscape: return .openPortrait
        case .book, .laptop: return .halfOpen
        case .halfOpen: return isLandscape ? .openLandscape : .openPortrait
        case .tiltLeft, .tiltRight, .flat:
            switch (isOpen, isLandscape) {
            case (true, true): return .openLandscape
            case (true, false): return .openPortrait
            case (false, true): return .closedLandscape
            case (false, false): return .closedPortrait
            }
        }
    }
}

/// 端末状態の判定条件
public struct DetectionSettings: Codable, Hashable, Sendable {
    /// 端末状態を自動判定する
    public var autoDetect: Bool
    /// 手動で固定した端末状態（autoDetect が false のとき使用）
    public var manualState: DeviceState
    public var enabledStates: Set<DeviceState>
    /// ヒンジ情報（UIHingeInteraction）を使う
    public var useHinge: Bool
    /// 画面の縦横比（長辺 ÷ 短辺）がこの値未満なら「開いた状態」と推定する
    public var openAspectThreshold: Double
    /// 画面の高さが取れない場合、横幅がこの値以上なら「開いた状態」と推定する
    public var openWidthThreshold: Double
    /// 半開きをブック／ノートPCスタイルに分ける
    public var splitHalfOpen: Bool
    /// 半開きと判定するヒンジ角度の範囲（度）
    public var halfOpenMinAngle: Double
    public var halfOpenMaxAngle: Double
    /// 左右に傾けたと判定する角度（度）
    public var tiltAngle: Double
    /// 水平と判定する重力のZ成分の閾値（0〜1）
    public var flatThreshold: Double
    /// 状態が変わってから切り替えるまでの待ち時間（秒）
    public var stabilizationDelay: Double

    public init() {
        autoDetect = true
        manualState = .closedPortrait
        enabledStates = DeviceState.defaultEnabled
        useHinge = true
        openAspectThreshold = 1.6
        openWidthThreshold = 600
        splitHalfOpen = false
        halfOpenMinAngle = 30
        halfOpenMaxAngle = 150
        tiltAngle = 35
        flatThreshold = 0.88
        stabilizationDelay = 0.5
    }

    public init(from decoder: Decoder) throws {
        let d = DetectionSettings()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        autoDetect = c.value(.autoDetect, default: d.autoDetect)
        manualState = c.value(.manualState, default: d.manualState)
        let rawStates: [String] = c.value(.enabledStates, default: d.enabledStates.map(\.rawValue))
        enabledStates = Set(rawStates.compactMap(DeviceState.init(rawValue:)))
        useHinge = c.value(.useHinge, default: d.useHinge)
        openAspectThreshold = c.value(.openAspectThreshold, default: d.openAspectThreshold)
        openWidthThreshold = c.value(.openWidthThreshold, default: d.openWidthThreshold)
        splitHalfOpen = c.value(.splitHalfOpen, default: d.splitHalfOpen)
        halfOpenMinAngle = c.value(.halfOpenMinAngle, default: d.halfOpenMinAngle)
        halfOpenMaxAngle = c.value(.halfOpenMaxAngle, default: d.halfOpenMaxAngle)
        tiltAngle = c.value(.tiltAngle, default: d.tiltAngle)
        flatThreshold = c.value(.flatThreshold, default: d.flatThreshold)
        stabilizationDelay = c.value(.stabilizationDelay, default: d.stabilizationDelay)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(autoDetect, forKey: .autoDetect)
        try c.encode(manualState, forKey: .manualState)
        try c.encode(enabledStates.map(\.rawValue).sorted(), forKey: .enabledStates)
        try c.encode(useHinge, forKey: .useHinge)
        try c.encode(openAspectThreshold, forKey: .openAspectThreshold)
        try c.encode(openWidthThreshold, forKey: .openWidthThreshold)
        try c.encode(splitHalfOpen, forKey: .splitHalfOpen)
        try c.encode(halfOpenMinAngle, forKey: .halfOpenMinAngle)
        try c.encode(halfOpenMaxAngle, forKey: .halfOpenMaxAngle)
        try c.encode(tiltAngle, forKey: .tiltAngle)
        try c.encode(flatThreshold, forKey: .flatThreshold)
        try c.encode(stabilizationDelay, forKey: .stabilizationDelay)
    }

    private enum CodingKeys: String, CodingKey {
        case autoDetect, manualState, enabledStates, useHinge, openAspectThreshold, openWidthThreshold
        case splitHalfOpen, halfOpenMinAngle, halfOpenMaxAngle, tiltAngle, flatThreshold, stabilizationDelay
    }

    /// 傾き・水平の判定にモーションセンサーが必要か
    public var needsMotion: Bool {
        autoDetect && !enabledStates.isDisjoint(with: [.tiltLeft, .tiltRight, .flat])
    }

    public mutating func sanitize() {
        enabledStates.insert(.closedPortrait)
        openAspectThreshold = openAspectThreshold.sanitized(1.0...3.0, fallback: 1.6)
        openWidthThreshold = openWidthThreshold.sanitized(300...1500, fallback: 600)
        halfOpenMinAngle = halfOpenMinAngle.sanitized(1...179, fallback: 30)
        halfOpenMaxAngle = halfOpenMaxAngle.sanitized(halfOpenMinAngle...179, fallback: 150)
        tiltAngle = tiltAngle.sanitized(10...80, fallback: 35)
        flatThreshold = flatThreshold.sanitized(0.5...0.99, fallback: 0.88)
        stabilizationDelay = stabilizationDelay.sanitized(0...3, fallback: 0.5)
    }
}
