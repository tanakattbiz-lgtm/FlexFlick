import Foundation
import Testing
@testable import FlexFlickCore

struct SettingsTests {
    private func temporaryStore() -> SettingsStore {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("FlexFlickTests-\(UUID().uuidString)")
        return SettingsStore(directory: directory)
    }

    @Test func defaultProfilesExistAndKeepFixedSize() {
        let settings = AppSettings()
        let names = settings.profiles.map(\.name)
        #expect(names == ["標準", "右手入力", "左手入力", "両手入力", "コンパクト", "寝ながら入力"])
        let standard = settings.profiles[0]
        // 開いた状態でも閉じた状態と同程度の固定サイズで右寄せ
        let closed = standard.configuration(for: .closedPortrait).frame
        let open = standard.configuration(for: .openPortrait).frame
        #expect(closed.sizeMode == .fixed && open.sizeMode == .fixed)
        #expect(closed.width == open.width)
        #expect(closed.alignment == .right && open.alignment == .right)
        #expect(standard.states.count == DeviceState.allCases.count)
    }

    @Test func defaultLayoutsContainRequiredKeys() {
        for mode in KeyboardMode.editable {
            #expect(DefaultLayouts.layout(for: mode).containsRequiredActions(for: mode))
        }
    }

    @Test func roundTripPreservesSettings() throws {
        var settings = AppSettings()
        settings.userDictionary = [UserDictionaryEntry(reading: "ふれっくす", word: "FlexFlick")]
        settings.stateProfileMap[.openLandscape] = settings.profiles[2].id
        var profile = settings.profiles[0]
        var configuration = profile.configuration(for: .openLandscape)
        configuration.frame.width = 350
        configuration.frame.alignment = .left
        configuration.layouts.kana.keys[0].actions.down = .deleteCount(7)
        profile.setConfiguration(configuration, for: .openLandscape)
        settings.updateProfile(profile)

        let decoded = try #require(SettingsCodec.decode(try SettingsCodec.encode(settings)))
        #expect(decoded == settings)
    }

    @Test func migrationMovesFullWidthSpaceToSpaceKeyLeftFlick() throws {
        var settings = AppSettings()
        // v1 の標準配置（空白キーの左フリック=カーソル左移動）を再現する
        var profile = settings.profiles[0]
        var configuration = profile.configuration(for: .closedPortrait)
        let index = try #require(configuration.layouts.kana.keys.firstIndex { $0.actions.tap == .space })
        configuration.layouts.kana.keys[index].actions.left = .cursorLeft
        profile.setConfiguration(configuration, for: .closedPortrait)
        settings.updateProfile(profile)
        settings.schemaVersion = 1

        let decoded = try #require(SettingsCodec.decode(try SettingsCodec.encode(settings)))
        let migrated = decoded.profiles[0].configuration(for: .closedPortrait).layouts.kana.keys[index]
        #expect(migrated.actions.left == .fullWidthSpace)
        #expect(decoded.schemaVersion == AppSettings.currentSchemaVersion)
    }

    @Test func localSettingsAreAdoptedIntoSharedStoreOnce() throws {
        let local = temporaryStore()
        let shared = temporaryStore()
        var settings = AppSettings()
        settings.profileLocked = true
        try local.save(settings)

        shared.adoptLocalSettingsIfNeeded(from: local)
        #expect(shared.load().settings.profileLocked)

        // 共有側にすでに設定があれば上書きしない
        var other = AppSettings()
        other.profileLocked = false
        try shared.save(other)
        shared.adoptLocalSettingsIfNeeded(from: local)
        #expect(!shared.load().settings.profileLocked)
    }

    @Test func storePersistsAcrossLoads() throws {
        let store = temporaryStore()
        var settings = AppSettings()
        settings.profileLocked = true
        try store.save(settings)
        let loaded = store.load()
        #expect(loaded.source == .file)
        #expect(loaded.settings.profileLocked)
    }

    @Test func corruptedFileRecoversToDefaults() throws {
        let store = temporaryStore()
        try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
        try Data("{ this is not json".utf8).write(to: store.fileURL)
        let loaded = store.load()
        #expect(loaded.source == .recovered)
        #expect(loaded.settings.profiles.count == 6)
        // 壊れたファイルは退避されている
        #expect(!FileManager.default.fileExists(atPath: store.fileURL.path))
    }

    @Test func missingFieldsUseDefaults() throws {
        let json = #"{"profiles":[{"name":"最小","states":{"closedPortrait":{"frame":{"width":280}}}}]}"#
        let settings = try #require(SettingsCodec.decode(Data(json.utf8)))
        #expect(settings.profiles.count == 1)
        let profile = settings.profiles[0]
        #expect(profile.name == "最小")
        #expect(profile.configuration(for: .closedPortrait).frame.width == 280)
        #expect(profile.configuration(for: .closedPortrait).frame.height == KeyboardFrame().height)
        // 欠けている状態は閉じた状態・縦の設定で補う
        #expect(profile.configuration(for: .openLandscape).frame.width == 280)
        #expect(settings.activeProfileID == profile.id)
    }

    @Test func invalidValuesAreSanitized() throws {
        let json = #"{"profiles":[{"name":"","states":{"closedPortrait":{"frame":{"width":99999,"height":-5,"positionX":4},"flick":{"threshold":0},"design":{"keyOpacity":0}}}}]}"#
        let settings = try #require(SettingsCodec.decode(Data(json.utf8)))
        let configuration = settings.profiles[0].configuration(for: .closedPortrait)
        #expect(configuration.frame.width == KeyboardFrame.widthRange.upperBound)
        #expect(configuration.frame.height == KeyboardFrame.heightRange.lowerBound)
        #expect(configuration.frame.positionX == 1)
        #expect(configuration.flick.threshold >= 4)
        #expect(configuration.design.keyOpacity >= 0.1)
        #expect(settings.profiles[0].name == "プロファイル")
    }

    @Test func emptyProfilesAreRestored() throws {
        let settings = try #require(SettingsCodec.decode(Data(#"{"profiles":[]}"#.utf8)))
        #expect(!settings.profiles.isEmpty)
    }

    @Test func unknownActionDecodesAsNone() throws {
        let json = #"{"tap":{"type":"teleport"},"left":{"type":"input","value":"い"}}"#
        let actions = try JSONDecoder().decode(KeyActions.self, from: Data(json.utf8))
        #expect(actions.tap == .none)
        #expect(actions.left == .input("い"))
    }

    @Test func profileExportImportAssignsNewIDsOnConflict() throws {
        let settings = AppSettings()
        let data = try SettingsCodec.exportProfiles([settings.profiles[0]])
        let imported = try SettingsCodec.importProfiles(from: data, existingIDs: Set(settings.profiles.map(\.id)))
        #expect(imported.count == 1)
        #expect(imported[0].name == "標準")
        #expect(imported[0].id != settings.profiles[0].id)
        #expect(imported[0].states == settings.profiles[0].states)
    }

    @Test func importRejectsInvalidJSON() {
        #expect(throws: SettingsCodec.ImportError.self) {
            try SettingsCodec.importProfiles(from: Data("[1,2,3]".utf8), existingIDs: [])
        }
    }

    @Test func copyConfigurationBetweenStates() {
        var profile = DefaultProfiles.standard()
        var configuration = profile.configuration(for: .closedPortrait)
        configuration.frame.width = 299
        profile.setConfiguration(configuration, for: .closedPortrait)
        profile.copyConfiguration(from: .closedPortrait, to: [.openPortrait, .openLandscape])
        #expect(profile.configuration(for: .openPortrait).frame.width == 299)
        #expect(profile.configuration(for: .openLandscape).frame.width == 299)
        #expect(profile.configuration(for: .closedLandscape).frame.width != 299)
    }

    @Test func stateProfileMapRespectsLock() {
        var settings = AppSettings()
        let left = settings.profiles[2]
        settings.stateProfileMap[.openLandscape] = left.id
        #expect(settings.profile(for: .openLandscape).id == left.id)
        settings.profileLocked = true
        #expect(settings.profile(for: .openLandscape).id == settings.activeProfileID)
    }

    @Test func duplicateKeyIDsAreRepaired() {
        var layout = DefaultLayouts.kana()
        layout.keys[1].id = layout.keys[0].id
        layout.sanitize()
        #expect(Set(layout.keys.map(\.id)).count == layout.keys.count)
    }

    @Test func missingRequiredKeysAreDetected() {
        var layout = DefaultLayouts.kana()
        layout.keys.removeAll { $0.actions.tap == .returnKey }
        #expect(!layout.containsRequiredActions(for: .kana))
    }
}
