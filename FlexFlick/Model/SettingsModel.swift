import FlexFlickCore
import Foundation
import Observation
import SwiftUI

/// 設定アプリ全体の状態。変更は自動的に保存され、キーボードへ通知される。
@MainActor
@Observable
final class SettingsModel {
    var settings: AppSettings {
        didSet { scheduleSave() }
    }

    /// 編集対象のプロファイル・端末状態・入力モード
    var editingProfileID: UUID
    var editingState: DeviceState = .closedPortrait
    var editingMode: KeyboardMode = .kana

    /// 読み込み時に設定ファイルが壊れていたか
    private(set) var recoveredFromCorruption = false
    private(set) var saveError: String?
    private(set) var keyboardStatus: KeyboardStatus?

    @ObservationIgnored private let store: SettingsStore
    @ObservationIgnored private var saveTask: Task<Void, Never>?

    init(store: SettingsStore = .shared()) {
        self.store = store
        let loaded = store.load()
        settings = loaded.settings
        editingProfileID = loaded.settings.activeProfileID
        recoveredFromCorruption = loaded.source == .recovered
        refreshKeyboardStatus()
    }

    var isSharedContainerAvailable: Bool { SharedContainer.isGroupAccessible }

    // MARK: - 保存

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    func saveNow() {
        do {
            try store.save(settings)
            saveError = nil
        } catch {
            saveError = error.localizedDescription
        }
    }

    func refreshKeyboardStatus() {
        keyboardStatus = KeyboardStatus.load()
    }

    // MARK: - 編集対象

    var editingProfile: KeyboardProfile {
        get { settings.profile(id: editingProfileID) ?? settings.activeProfile }
        set { settings.updateProfile(newValue) }
    }

    /// 編集中の（プロファイル × 端末状態）の設定
    var editingConfiguration: StateConfiguration {
        get { editingProfile.configuration(for: editingState) }
        set {
            var profile = editingProfile
            profile.setConfiguration(newValue, for: editingState)
            editingProfile = profile
        }
    }

    var editingLayout: KeyLayout {
        get { editingConfiguration.layouts[editingMode == .emoji ? .kana : editingMode] }
        set { editingConfiguration.layouts[editingMode == .emoji ? .kana : editingMode] = newValue }
    }

    func binding<Value>(_ keyPath: WritableKeyPath<StateConfiguration, Value>) -> Binding<Value> {
        Binding(
            get: { self.editingConfiguration[keyPath: keyPath] },
            set: { self.editingConfiguration[keyPath: keyPath] = $0 }
        )
    }

    func settingsBinding<Value>(_ keyPath: WritableKeyPath<AppSettings, Value>) -> Binding<Value> {
        Binding(
            get: { self.settings[keyPath: keyPath] },
            set: { self.settings[keyPath: keyPath] = $0 }
        )
    }

    // MARK: - プロファイル管理

    func addProfile(named name: String) {
        var profile = DefaultProfiles.standard()
        profile.id = UUID()
        profile.name = name.isEmpty ? "新しいプロファイル" : name
        settings.profiles.append(profile)
        editingProfileID = profile.id
    }

    func duplicate(_ profile: KeyboardProfile) {
        var copy = profile
        copy.id = UUID()
        copy.name = profile.name + " のコピー"
        if let index = settings.profiles.firstIndex(where: { $0.id == profile.id }) {
            settings.profiles.insert(copy, at: index + 1)
        } else {
            settings.profiles.append(copy)
        }
    }

    func rename(_ profile: KeyboardProfile, to name: String) {
        var renamed = profile
        renamed.name = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? profile.name : name
        settings.updateProfile(renamed)
    }

    func delete(_ ids: Set<UUID>) {
        let remaining = settings.profiles.filter { !ids.contains($0.id) }
        // 最後の1つは削除しない
        guard !remaining.isEmpty else { return }
        settings.profiles = remaining
        if ids.contains(settings.activeProfileID) { settings.activeProfileID = remaining[0].id }
        if ids.contains(editingProfileID) { editingProfileID = settings.activeProfileID }
        settings.stateProfileMap = settings.stateProfileMap.filter { !ids.contains($0.value) }
    }

    func move(from source: IndexSet, to destination: Int) {
        settings.profiles.move(fromOffsets: source, toOffset: destination)
    }

    /// プロファイルを初期状態に戻す（名前が初期プロファイルと一致すればその内容に、それ以外は標準に）
    func resetProfile(_ profile: KeyboardProfile) {
        var reset = DefaultProfiles.all().first { $0.name == profile.name } ?? DefaultProfiles.standard()
        reset.id = profile.id
        reset.name = profile.name
        settings.updateProfile(reset)
    }

    func activate(_ profile: KeyboardProfile) {
        settings.activeProfileID = profile.id
    }

    func copyEditingState(to targets: [DeviceState]) {
        var profile = editingProfile
        profile.copyConfiguration(from: editingState, to: targets)
        editingProfile = profile
    }

    func importProfiles(from data: Data) throws -> Int {
        let imported = try SettingsCodec.importProfiles(from: data, existingIDs: Set(settings.profiles.map(\.id)))
        settings.profiles.append(contentsOf: imported)
        return imported.count
    }

    func exportData(for profiles: [KeyboardProfile]) throws -> Data {
        try SettingsCodec.exportProfiles(profiles)
    }

    // MARK: - リセット

    func resetEditingLayout() {
        editingLayout = editingConfiguration.layouts.defaultLayout(for: editingMode)
    }

    func resetEditingDesign() {
        editingConfiguration.design = KeyboardDesign()
    }

    func resetAll() {
        settings = AppSettings()
        editingProfileID = settings.activeProfileID
        editingState = .closedPortrait
        editingMode = .kana
    }

    func resetLearning() {
        settings.conversion.learningResetToken += 1
        // 本体アプリ側からも学習データを削除しておく
        let directory = SharedContainer.learningDirectory()
        if let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
            files.forEach { try? FileManager.default.removeItem(at: $0) }
        }
    }
}
