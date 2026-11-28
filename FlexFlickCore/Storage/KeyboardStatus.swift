import Foundation

/// キーボード拡張が最後に起動したときの状態。
/// iOS にはキーボードの有効化状況を調べる公開 API がないため、拡張が App Group に書き込んだ記録で判断する。
public struct KeyboardStatus: Codable, Equatable, Sendable {
    public var lastLaunch: Date
    public var hasFullAccess: Bool
    public var lastState: DeviceState
    public var detectionReason: String
    public var containerWidth: Double

    public init(lastLaunch: Date, hasFullAccess: Bool, lastState: DeviceState, detectionReason: String, containerWidth: Double) {
        self.lastLaunch = lastLaunch
        self.hasFullAccess = hasFullAccess
        self.lastState = lastState
        self.detectionReason = detectionReason
        self.containerWidth = containerWidth
    }

    static var fileURL: URL? {
        SharedContainer.groupURL?.appendingPathComponent("keyboard-status.json")
    }

    public static func load() -> KeyboardStatus? {
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(KeyboardStatus.self, from: data)
    }

    public func save() {
        guard SharedContainer.isGroupAccessible, let url = Self.fileURL, let data = try? JSONEncoder().encode(self) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
