import CoreGraphics
import Foundation

/// カーソル移動領域のスワイプを、移動する文字数・行数に変換する。
/// 描画やタッチイベントに依存しないので、ユニットテストで挙動を確かめられる。
public struct CursorPadTracker: Sendable {
    /// 1回の指の移動で発生したカーソル移動量
    public struct Movement: Equatable, Sendable {
        /// 文字数（負なら左）
        public var characters: Int
        /// 行数（負なら上）
        public var lines: Int

        public static let zero = Movement(characters: 0, lines: 0)
        public var isZero: Bool { characters == 0 && lines == 0 }
    }

    public let settings: CursorPadSettings
    /// 遊びの距離を超えて、カーソル移動が始まったか
    public private(set) var isActive = false

    private let start: CGPoint
    private var last: CGPoint
    private var lastTime: TimeInterval
    private var residualX: Double = 0
    private var residualY: Double = 0

    public init(settings: CursorPadSettings, start: CGPoint, time: TimeInterval) {
        self.settings = settings
        self.start = start
        last = start
        lastTime = time
    }

    public mutating func move(to point: CGPoint, time: TimeInterval) -> Movement {
        if !isActive {
            let distance = hypot(point.x - start.x, point.y - start.y)
            guard Double(distance) >= settings.startThreshold else { return .zero }
            // 動き始めた位置を基準にして、遊びの分だけ急に飛ばないようにする
            isActive = true
            last = point
            lastTime = time
            return .zero
        }
        let dx = Double(point.x - last.x)
        let dy = Double(point.y - last.y)
        let dt = max(time - lastTime, 0.008)
        last = point
        lastTime = time

        // 斜めの揺れで意図しない行移動が起きないよう、その瞬間の主な方向だけを数える
        if settings.verticalEnabled, abs(dy) > abs(dx) * 1.5 {
            residualY += dy
        } else {
            let velocity = hypot(dx, dy) / dt
            residualX += dx * settings.accelerationFactor(forVelocity: velocity)
        }

        let characters = Int(residualX / settings.stepDistance)
        residualX -= Double(characters) * settings.stepDistance
        let lines = Int(residualY / settings.lineStepDistance)
        residualY -= Double(lines) * settings.lineStepDistance
        return Movement(characters: characters, lines: lines)
    }
}
