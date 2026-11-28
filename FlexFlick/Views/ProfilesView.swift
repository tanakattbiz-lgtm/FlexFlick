import FlexFlickCore
import SwiftUI
import UniformTypeIdentifiers

/// エクスポート用の JSON ファイル
struct ProfileJSONDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct ProfilesView: View {
    @Environment(SettingsModel.self) private var model
    @State private var newName = ""
    @State private var showNewAlert = false
    @State private var renaming: KeyboardProfile?
    @State private var renameText = ""
    @State private var exportDocument: ProfileJSONDocument?
    @State private var exportName = "FlexFlick"
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var message: String?
    @State private var resetting: KeyboardProfile?

    var body: some View {
        @Bindable var model = model
        List {
            Section {
                ForEach(model.settings.profiles) { profile in
                    row(profile)
                }
                .onMove { model.move(from: $0, to: $1) }
                .onDelete { offsets in
                    model.delete(Set(offsets.map { model.settings.profiles[$0].id }))
                }
            } header: {
                Text("プロファイル")
            } footer: {
                Text("タップで使用中のプロファイルに設定します。各プロファイルは端末状態ごとに独立した設定を持ちます。")
            }

            Section {
                Toggle("プロファイルを固定（自動切り替えしない）", isOn: $model.settings.profileLocked)
                NavigationLink("端末状態ごとのプロファイル") { StateProfileMapView() }
            }

            Section {
                Button {
                    newName = ""
                    showNewAlert = true
                } label: {
                    Label("新規作成", systemImage: "plus")
                }
                Button {
                    showImporter = true
                } label: {
                    Label("JSONからインポート", systemImage: "square.and.arrow.down")
                }
                Button {
                    export(model.settings.profiles, name: "FlexFlick-全プロファイル")
                } label: {
                    Label("すべてをJSONでエクスポート", systemImage: "square.and.arrow.up")
                }
            }
        }
        .navigationTitle("プロファイル")
        .toolbar { EditButton() }
        .alert("新しいプロファイル", isPresented: $showNewAlert) {
            TextField("名前", text: $newName)
            Button("作成") { model.addProfile(named: newName) }
            Button("キャンセル", role: .cancel) {}
        }
        .alert("名前を変更", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("名前", text: $renameText)
            Button("変更") {
                if let renaming { model.rename(renaming, to: renameText) }
                renaming = nil
            }
            Button("キャンセル", role: .cancel) { renaming = nil }
        }
        .confirmationDialog("プロファイルを初期化しますか？", isPresented: Binding(get: { resetting != nil }, set: { if !$0 { resetting = nil } }), titleVisibility: .visible) {
            Button("初期化", role: .destructive) {
                if let resetting { model.resetProfile(resetting) }
                resetting = nil
            }
        }
        .fileExporter(isPresented: $showExporter, document: exportDocument, contentType: .json, defaultFilename: exportName) { result in
            if case .failure(let error) = result { message = error.localizedDescription }
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url):
                let accessing = url.startAccessingSecurityScopedResource()
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                do {
                    let data = try Data(contentsOf: url)
                    let count = try model.importProfiles(from: data)
                    message = "\(count)件のプロファイルをインポートしました。"
                } catch {
                    message = error.localizedDescription
                }
            case .failure(let error):
                message = error.localizedDescription
            }
        }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK") { message = nil }
        }
    }

    private func row(_ profile: KeyboardProfile) -> some View {
        Button {
            model.activate(profile)
        } label: {
            HStack {
                VStack(alignment: .leading) {
                    Text(profile.name).foregroundStyle(Color.primary)
                    let frame = profile.configuration(for: .closedPortrait).frame
                    Text("\(Int(frame.width))×\(Int(frame.height))pt・\(frame.alignment.displayName)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if profile.id == model.settings.activeProfileID {
                    Image(systemName: "checkmark").foregroundStyle(Color.accentColor)
                }
            }
        }
        .contextMenu {
            Button("編集") {
                model.editingProfileID = profile.id
            }
            Button("名前を変更") {
                renameText = profile.name
                renaming = profile
            }
            Button("複製") { model.duplicate(profile) }
            Button("エクスポート") { export([profile], name: "FlexFlick-\(profile.name)") }
            Button("初期化") { resetting = profile }
            Button("削除", role: .destructive) { model.delete([profile.id]) }
                .disabled(model.settings.profiles.count <= 1)
        }
        .swipeActions(edge: .leading) {
            Button("複製") { model.duplicate(profile) }.tint(.blue)
        }
    }

    private func export(_ profiles: [KeyboardProfile], name: String) {
        do {
            exportDocument = ProfileJSONDocument(data: try model.exportData(for: profiles))
            exportName = name
            showExporter = true
        } catch {
            message = error.localizedDescription
        }
    }
}
