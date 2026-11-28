import Foundation

/// キーボード設定のプロファイル。端末状態ごとに独立した設定を持つ。
public struct KeyboardProfile: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var states: [DeviceState: StateConfiguration]

    public init(id: UUID = UUID(), name: String, states: [DeviceState: StateConfiguration]) {
        self.id = id
        self.name = name
        self.states = states
    }

    /// すべての状態に同じ設定を持つプロファイル
    public init(id: UUID = UUID(), name: String, uniform configuration: StateConfiguration) {
        var states: [DeviceState: StateConfiguration] = [:]
        for state in DeviceState.allCases { states[state] = configuration }
        self.init(id: id, name: name, states: states)
    }

    public func configuration(for state: DeviceState) -> StateConfiguration {
        states[state] ?? states[.closedPortrait] ?? StateConfiguration()
    }

    public mutating func setConfiguration(_ configuration: StateConfiguration, for state: DeviceState) {
        states[state] = configuration
    }

    /// ある状態の設定を他の状態へコピーする
    public mutating func copyConfiguration(from source: DeviceState, to targets: [DeviceState]) {
        let configuration = configuration(for: source)
        for target in targets where target != source {
            states[target] = configuration
        }
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, states
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, default: UUID())
        name = c.value(.name, default: "プロファイル")
        // 未知の状態名は無視し、欠けている状態は閉じた状態・縦の設定で補う
        let raw: [String: StateConfiguration] = c.value(.states, default: [:])
        var states: [DeviceState: StateConfiguration] = [:]
        for (key, value) in raw {
            if let state = DeviceState(rawValue: key) { states[state] = value }
        }
        let base = states[.closedPortrait] ?? StateConfiguration()
        for state in DeviceState.allCases where states[state] == nil {
            states[state] = base
        }
        self.states = states
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        var raw: [String: StateConfiguration] = [:]
        for (state, configuration) in states { raw[state.rawValue] = configuration }
        try c.encode(raw, forKey: .states)
    }

    public mutating func sanitize() {
        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { name = "プロファイル" }
        if name.count > 40 { name = String(name.prefix(40)) }
        for state in DeviceState.allCases {
            var configuration = configuration(for: state)
            configuration.sanitize()
            states[state] = configuration
        }
    }
}

/// ユーザー辞書の単語
public struct UserDictionaryEntry: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    /// 読み（ひらがな）
    public var reading: String
    public var word: String

    public init(id: UUID = UUID(), reading: String, word: String) {
        self.id = id
        self.reading = reading
        self.word = word
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, default: UUID())
        reading = c.value(.reading, default: "")
        word = c.value(.word, default: "")
    }

    public var isValid: Bool {
        !reading.trimmingCharacters(in: .whitespaces).isEmpty && !word.isEmpty
    }
}

/// 定型文
public struct Phrase: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var title: String
    public var text: String

    public init(id: UUID = UUID(), title: String = "", text: String) {
        self.id = id
        self.title = title
        self.text = text
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, default: UUID())
        title = c.value(.title, default: "")
        text = c.value(.text, default: "")
    }

    public var displayTitle: String { title.isEmpty ? text : title }
}

/// 日本語変換の設定
public struct ConversionSettings: Codable, Hashable, Sendable {
    public var predictionEnabled: Bool
    public var learningEnabled: Bool
    public var typoCorrection: Bool
    public var emojiCandidates: Bool
    /// 確定後に次の語を予測する
    public var postCompositionPrediction: Bool
    /// かな入力時の空白を全角にする
    public var fullWidthSpace: Bool
    /// 学習データのリセット要求（値が変わったらキーボード側で初期化する）
    public var learningResetToken: Int

    public init() {
        predictionEnabled = true
        learningEnabled = true
        typoCorrection = false
        emojiCandidates = true
        postCompositionPrediction = true
        fullWidthSpace = true
        learningResetToken = 0
    }

    public init(from decoder: Decoder) throws {
        let d = ConversionSettings()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        predictionEnabled = c.value(.predictionEnabled, default: d.predictionEnabled)
        learningEnabled = c.value(.learningEnabled, default: d.learningEnabled)
        typoCorrection = c.value(.typoCorrection, default: d.typoCorrection)
        emojiCandidates = c.value(.emojiCandidates, default: d.emojiCandidates)
        postCompositionPrediction = c.value(.postCompositionPrediction, default: d.postCompositionPrediction)
        fullWidthSpace = c.value(.fullWidthSpace, default: d.fullWidthSpace)
        learningResetToken = c.value(.learningResetToken, default: d.learningResetToken)
    }
}

/// アプリ全体の設定（App Group で本体アプリとキーボードが共有する）
public struct AppSettings: Codable, Hashable, Sendable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var profiles: [KeyboardProfile]
    public var activeProfileID: UUID
    /// 手動で選んだプロファイルを固定し、端末状態による自動切り替えを止める
    public var profileLocked: Bool
    /// 端末状態ごとに自動で使うプロファイル（未指定なら activeProfileID）
    public var stateProfileMap: [DeviceState: UUID]
    public var detection: DetectionSettings
    public var conversion: ConversionSettings
    public var userDictionary: [UserDictionaryEntry]
    public var phrases: [Phrase]

    public init(
        profiles: [KeyboardProfile] = DefaultProfiles.all(),
        activeProfileID: UUID? = nil,
        profileLocked: Bool = false,
        stateProfileMap: [DeviceState: UUID] = [:],
        detection: DetectionSettings = DetectionSettings(),
        conversion: ConversionSettings = ConversionSettings(),
        userDictionary: [UserDictionaryEntry] = [],
        phrases: [Phrase] = DefaultProfiles.phrases()
    ) {
        schemaVersion = Self.currentSchemaVersion
        self.profiles = profiles
        self.activeProfileID = activeProfileID ?? profiles.first?.id ?? UUID()
        self.profileLocked = profileLocked
        self.stateProfileMap = stateProfileMap
        self.detection = detection
        self.conversion = conversion
        self.userDictionary = userDictionary
        self.phrases = phrases
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, profiles, activeProfileID, profileLocked, stateProfileMap
        case detection, conversion, userDictionary, phrases
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = c.value(.schemaVersion, default: Self.currentSchemaVersion)
        profiles = c.value(.profiles, default: LenientArray<KeyboardProfile>(elements: [])).elements
        activeProfileID = c.value(.activeProfileID, default: profiles.first?.id ?? UUID())
        profileLocked = c.value(.profileLocked, default: false)
        let rawMap: [String: UUID] = c.value(.stateProfileMap, default: [:])
        var map: [DeviceState: UUID] = [:]
        for (key, value) in rawMap {
            if let state = DeviceState(rawValue: key) { map[state] = value }
        }
        stateProfileMap = map
        detection = c.value(.detection, default: DetectionSettings())
        conversion = c.value(.conversion, default: ConversionSettings())
        userDictionary = c.value(.userDictionary, default: LenientArray<UserDictionaryEntry>(elements: [])).elements
        phrases = c.value(.phrases, default: LenientArray<Phrase>(elements: [])).elements
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(schemaVersion, forKey: .schemaVersion)
        try c.encode(profiles, forKey: .profiles)
        try c.encode(activeProfileID, forKey: .activeProfileID)
        try c.encode(profileLocked, forKey: .profileLocked)
        var rawMap: [String: UUID] = [:]
        for (state, id) in stateProfileMap { rawMap[state.rawValue] = id }
        try c.encode(rawMap, forKey: .stateProfileMap)
        try c.encode(detection, forKey: .detection)
        try c.encode(conversion, forKey: .conversion)
        try c.encode(userDictionary, forKey: .userDictionary)
        try c.encode(phrases, forKey: .phrases)
    }

    public var activeProfile: KeyboardProfile {
        profiles.first { $0.id == activeProfileID } ?? profiles.first ?? DefaultProfiles.standard()
    }

    public func profile(id: UUID) -> KeyboardProfile? {
        profiles.first { $0.id == id }
    }

    /// 端末状態に応じて使うプロファイル
    public func profile(for state: DeviceState) -> KeyboardProfile {
        if !profileLocked, let mapped = stateProfileMap[state], let profile = profile(id: mapped) {
            return profile
        }
        return activeProfile
    }

    public mutating func updateProfile(_ profile: KeyboardProfile) {
        if let index = profiles.firstIndex(where: { $0.id == profile.id }) {
            profiles[index] = profile
        }
    }

    /// 不正な値を補正し、必ず1つ以上のプロファイルを持つ状態にする
    public mutating func sanitize() {
        schemaVersion = Self.currentSchemaVersion
        var seen = Set<UUID>()
        profiles = profiles.compactMap { profile in
            var profile = profile
            if seen.contains(profile.id) { profile.id = UUID() }
            seen.insert(profile.id)
            profile.sanitize()
            return profile
        }
        if profiles.isEmpty { profiles = DefaultProfiles.all() }
        if !profiles.contains(where: { $0.id == activeProfileID }) {
            activeProfileID = profiles[0].id
        }
        stateProfileMap = stateProfileMap.filter { entry in profiles.contains { $0.id == entry.value } }
        detection.sanitize()
        userDictionary = userDictionary.filter(\.isValid)
    }
}
