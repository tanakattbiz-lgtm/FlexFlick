import Foundation
import os

/// 本体アプリとキーボード拡張が共有する保存場所
public enum SharedContainer {
    public static let groupIdentifier = "group.jp.lustage.FlexFlick"

    /// App Group のコンテナ。フルアクセスがない場合などは nil
    public static var groupURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupIdentifier)
    }

    /// 書き込み可能な App Group コンテナかどうか。
    /// コンテナ直下は access(2) では書き込み不可と判定されることがあるため、実際に小さなファイルを書いて確かめる
    public static let isGroupAccessible: Bool = {
        guard let url = groupURL else { return false }
        let probe = url.appendingPathComponent(".write-probe")
        do {
            try Data().write(to: probe, options: .atomic)
            try? FileManager.default.removeItem(at: probe)
            return true
        } catch {
            logger.error("App Group に書き込めません: \(url.path, privacy: .public) \(String(describing: error), privacy: .public)")
            return false
        }
    }()

    static let logger = Logger(subsystem: "jp.lustage.FlexFlick", category: "SharedContainer")

    /// App Group コンテナの中身を読めるかどうか（フルアクセスのないキーボードでは読めないことがある）
    public static var isGroupReadable: Bool {
        guard let url = groupURL else { return false }
        return (try? FileManager.default.contentsOfDirectory(atPath: url.path)) != nil
    }

    /// プロセス固有の保存先（App Group が使えない場合の代替）
    public static var localURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("FlexFlick", isDirectory: true)
    }

    /// 変換学習データの保存先
    public static func learningDirectory() -> URL {
        let base = (isGroupAccessible ? groupURL : nil) ?? localURL
        let url = base.appendingPathComponent("ConversionMemory", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}

/// 設定ファイルの JSON 変換
public enum SettingsCodec {
    public static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    public static func encode(_ settings: AppSettings) throws -> Data {
        try encoder().encode(settings)
    }

    /// 復号して値を補正する。復号できない場合は nil
    public static func decode(_ data: Data) -> AppSettings? {
        guard var settings = try? JSONDecoder().decode(AppSettings.self, from: data) else { return nil }
        settings.migrate()
        settings.sanitize()
        return settings
    }

    // MARK: プロファイルのエクスポート／インポート

    public static let profileFormat = "FlexFlickProfile"

    private struct ProfileEnvelope: Codable {
        var format: String
        var version: Int
        var profiles: [KeyboardProfile]
    }

    public static func exportProfiles(_ profiles: [KeyboardProfile]) throws -> Data {
        try encoder().encode(ProfileEnvelope(format: profileFormat, version: AppSettings.currentSchemaVersion, profiles: profiles))
    }

    public enum ImportError: LocalizedError {
        case invalidFormat

        public var errorDescription: String? {
            switch self {
            case .invalidFormat: "プロファイルのJSON形式が正しくありません。"
            }
        }
    }

    /// エクスポート形式・単体プロファイル・プロファイル配列のいずれも受け付ける。
    /// 既存と ID が重複する場合は新しい ID を割り当てる。
    public static func importProfiles(from data: Data, existingIDs: Set<UUID>) throws -> [KeyboardProfile] {
        let decoder = JSONDecoder()
        var profiles: [KeyboardProfile]
        if let envelope = try? decoder.decode(ProfileEnvelope.self, from: data), envelope.format == profileFormat {
            profiles = envelope.profiles
        } else if let array = try? decoder.decode([KeyboardProfile].self, from: data), !array.isEmpty {
            profiles = array
        } else if let single = try? decoder.decode(KeyboardProfile.self, from: data),
                  (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["states"] != nil {
            profiles = [single]
        } else {
            throw ImportError.invalidFormat
        }
        var used = existingIDs
        for index in profiles.indices {
            if used.contains(profiles[index].id) { profiles[index].id = UUID() }
            used.insert(profiles[index].id)
            profiles[index].sanitize()
        }
        return profiles
    }
}

extension AppSettings {
    /// 古いスキーマからの移行
    mutating func migrate() {
        if schemaVersion < 1 {
            schemaVersion = 1
        }
        if schemaVersion < 2 {
            // v2：空白キーはタップで半角、左フリックで全角にした。
            // 旧標準の割り当て（左=カーソル左移動）のままのキーだけを書き換え、ユーザーが変えたものは残す。
            for profileIndex in profiles.indices {
                for (state, var configuration) in profiles[profileIndex].states {
                    for mode in KeyboardMode.editable {
                        for keyIndex in configuration.layouts[mode].keys.indices {
                            let actions = configuration.layouts[mode].keys[keyIndex].actions
                            if actions.tap == .space, actions.left == .cursorLeft {
                                configuration.layouts[mode].keys[keyIndex].actions.left = .fullWidthSpace
                            }
                        }
                    }
                    profiles[profileIndex].states[state] = configuration
                }
            }
            schemaVersion = 2
        }
        if schemaVersion < 3 {
            // v3：カーソル移動領域の標準の置き場所を、キーの下からツールバーに変えた。
            // 以前の標準（キーの下・28pt）のままなら新しい標準に移し、ユーザーが変えたものは残す
            for profileIndex in profiles.indices {
                for (state, var configuration) in profiles[profileIndex].states
                where configuration.cursorPad.position == .bottom && configuration.cursorPad.size == 28 {
                    configuration.cursorPad.position = .toolbar
                    profiles[profileIndex].states[state] = configuration
                }
            }
            schemaVersion = 3
        }
        if schemaVersion < 4 {
            // v4：左列を「→・↺・モード・地球儀」から「123・ABC・あいう・地球儀」に変えた。
            // 旧標準の並びのままのレイアウトだけを置き換える
            for profileIndex in profiles.indices {
                for (state, var configuration) in profiles[profileIndex].states {
                    configuration.layouts.kana.replaceLegacyModeColumn()
                    configuration.layouts.alphabet.replaceLegacyModeColumn()
                    configuration.layouts.number.replaceLegacyModeColumn()
                    profiles[profileIndex].states[state] = configuration
                }
            }
            schemaVersion = 4
        }
        if schemaVersion < 5 {
            // v5：PC 配列の文字キーに上フリック（数字・記号）を足した。上フリックが未設定のキーだけに入れる
            for profileIndex in profiles.indices {
                for (state, var configuration) in profiles[profileIndex].states {
                    for index in configuration.layouts.qwerty.keys.indices {
                        var key = configuration.layouts.qwerty.keys[index]
                        guard case .input(let text) = key.actions.tap, text.count == 1, let letter = text.first,
                              key.actions.up.isNone, let up = DefaultLayouts.qwertyUpFlicks[letter] else { continue }
                        key.actions.up = .input(up)
                        if key.subLabel == nil { key.subLabel = up }
                        configuration.layouts.qwerty.keys[index] = key
                    }
                    profiles[profileIndex].states[state] = configuration
                }
            }
            schemaVersion = 5
        }
        if schemaVersion < 6 {
            // 標準の空白キーを縮めてピリオド専用キーを追加する。カスタム配列は保持する。
            for profileIndex in profiles.indices {
                for (state, var configuration) in profiles[profileIndex].states {
                    var layout = configuration.layouts.qwerty
                    guard layout.columns == 10, layout.rows == 4,
                          !layout.keys.contains(where: { $0.actions.tap == .input(".") && !$0.isHidden }),
                          let spaceIndex = layout.keys.firstIndex(where: {
                              $0.x == 3.75 && $0.y == 3 && $0.width == 4 && $0.height == 1 &&
                              $0.actions.tap == .space && !$0.isHidden
                          }),
                          !layout.keys.enumerated().contains(where: { index, key in
                              index != spaceIndex && !key.isHidden &&
                              key.x < 7.75 && key.x + key.width > 6.75 &&
                              key.y < 4 && key.y + key.height > 3
                          }),
                          let period = DefaultLayouts.qwerty().keys.first(where: { $0.actions.tap == .input(".") })
                    else { continue }
                    layout.keys[spaceIndex].width = 3
                    layout.keys.append(period)
                    configuration.layouts.qwerty = layout
                    profiles[profileIndex].states[state] = configuration
                }
            }
            schemaVersion = 6
        }
        if schemaVersion < 7 {
            // PC 配列の旧標準スペースだけ、誤フリックを起こさないタップ専用へ移行する。
            for profileIndex in profiles.indices {
                for (state, var configuration) in profiles[profileIndex].states {
                    for index in configuration.layouts.qwerty.keys.indices {
                        let actions = configuration.layouts.qwerty.keys[index].actions
                        if actions == KeyActions(tap: .space, left: .fullWidthSpace, right: .cursorRight) {
                            configuration.layouts.qwerty.keys[index].actions = KeyActions(tap: .space)
                        }
                    }
                    profiles[profileIndex].states[state] = configuration
                }
            }
            schemaVersion = 7
        }
        if schemaVersion < 8 {
            // PC 配列のピリオドキーの空いている下フリックにスラッシュを追加する。
            for profileIndex in profiles.indices {
                for (state, var configuration) in profiles[profileIndex].states {
                    for index in configuration.layouts.qwerty.keys.indices {
                        var key = configuration.layouts.qwerty.keys[index]
                        guard key.actions.tap == .input("."), key.actions.down.isNone else { continue }
                        key.actions.down = .input("/")
                        if key.subLabel == nil { key.subLabel = "/" }
                        configuration.layouts.qwerty.keys[index] = key
                    }
                    profiles[profileIndex].states[state] = configuration
                }
            }
            schemaVersion = 8
        }
    }
}

extension KeyLayout {
    /// 旧標準の左列（→・↺・モード切替・地球儀）が残っていれば、新しい左列に置き換える
    mutating func replaceLegacyModeColumn() {
        func index(at row: Double) -> Int? {
            keys.firstIndex { $0.x == 0 && $0.y == row && $0.width == 1 && $0.height == 1 && !$0.isHidden }
        }
        guard let cursor = index(at: 0), keys[cursor].actions.tap == .cursorRight,
              let undo = index(at: 1), keys[undo].actions.tap == .undo,
              let mode = index(at: 2), case .switchMode = keys[mode].actions.tap,
              let globe = index(at: 3), keys[globe].actions.tap == .globeOrEmoji else { return }
        let replacements = DefaultLayouts.modeColumn()
        for (position, keyIndex) in [cursor, undo, mode, globe].enumerated() {
            keys[keyIndex] = replacements[position]
        }
    }
}

/// 設定の保存・読み込み。破損時は標準設定へ復旧する。
public final class SettingsStore: @unchecked Sendable {
    public enum LoadSource: Equatable, Sendable {
        case file
        case defaults
        /// 破損していたため標準設定に戻した
        case recovered
    }

    public static let changeNotificationName = "jp.lustage.FlexFlick.settingsChanged"
    public static let fileName = "settings.json"

    public let directory: URL
    private let lock = NSLock()

    public init(directory: URL) {
        self.directory = directory
    }

    /// App Group が使えればそこを、使えなければプロセス固有の場所を使う
    public static func shared() -> SettingsStore {
        let local = SettingsStore(directory: SharedContainer.localURL)
        SharedContainer.logger.info("App Group: url=\(SharedContainer.groupURL?.path ?? "nil", privacy: .public) writable=\(SharedContainer.isGroupAccessible, privacy: .public)")
        guard let group = SharedContainer.groupURL.map(SettingsStore.init(directory:)) else { return local }
        if SharedContainer.isGroupAccessible {
            group.adoptLocalSettingsIfNeeded(from: local)
            return group
        }
        // 書き込めなくても、共有の設定が読めるならそれに従う
        if SharedContainer.isGroupReadable, FileManager.default.fileExists(atPath: group.fileURL.path) {
            return group
        }
        return local
    }

    /// 以前 App Group を使えずプロセス固有の場所に保存していた設定を、共有の場所へ引き継ぐ
    func adoptLocalSettingsIfNeeded(from local: SettingsStore) {
        let manager = FileManager.default
        guard !manager.fileExists(atPath: fileURL.path), manager.fileExists(atPath: local.fileURL.path) else { return }
        try? manager.createDirectory(at: directory, withIntermediateDirectories: true)
        try? manager.copyItem(at: local.fileURL, to: fileURL)
    }

    public var fileURL: URL { directory.appendingPathComponent(Self.fileName) }

    public func load() -> (settings: AppSettings, source: LoadSource) {
        lock.lock()
        defer { lock.unlock() }
        guard let data = try? Data(contentsOf: fileURL) else {
            return (AppSettings(), .defaults)
        }
        if let settings = SettingsCodec.decode(data) {
            return (settings, .file)
        }
        // 壊れたファイルは退避して標準設定で起動する
        let backup = directory.appendingPathComponent("settings-corrupted-\(Int(Date().timeIntervalSince1970)).json")
        try? FileManager.default.moveItem(at: fileURL, to: backup)
        return (AppSettings(), .recovered)
    }

    public func save(_ settings: AppSettings) throws {
        lock.lock()
        defer { lock.unlock() }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var sanitized = settings
        sanitized.sanitize()
        let data = try SettingsCodec.encode(sanitized)
        try data.write(to: fileURL, options: .atomic)
        Self.postChangeNotification()
    }

    public var modificationDate: Date? {
        (try? FileManager.default.attributesOfItem(atPath: fileURL.path))?[.modificationDate] as? Date
    }

    // MARK: プロセス間通知（本体アプリ → キーボード）

    public static func postChangeNotification() {
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        CFNotificationCenterPostNotification(center, CFNotificationName(changeNotificationName as CFString), nil, nil, true)
    }
}

/// Darwin 通知で設定変更を監視する
public final class SettingsChangeObserver {
    private let handler: () -> Void

    public init(handler: @escaping () -> Void) {
        self.handler = handler
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        let observer = Unmanaged.passUnretained(self).toOpaque()
        CFNotificationCenterAddObserver(center, observer, { _, observer, _, _, _ in
            guard let observer else { return }
            let instance = Unmanaged<SettingsChangeObserver>.fromOpaque(observer).takeUnretainedValue()
            DispatchQueue.main.async { instance.handler() }
        }, SettingsStore.changeNotificationName as CFString, nil, .deliverImmediately)
    }

    deinit {
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        CFNotificationCenterRemoveObserver(center, Unmanaged.passUnretained(self).toOpaque(), nil, nil)
    }
}
