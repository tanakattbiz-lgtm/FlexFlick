import FlexFlickCore
import SwiftUI

struct HomeView: View {
    @Environment(SettingsModel.self) private var model
    @Environment(DeviceStateMonitor.self) private var monitor

    var body: some View {
        @Bindable var model = model
        let detection = monitor.result(settings: model.settings.detection)
        List {
            if model.recoveredFromCorruption {
                Section {
                    Label("設定ファイルが破損していたため、標準設定に戻しました。", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
            }

            Section("キーボード") {
                keyboardStatusRow
                HStack {
                    Text("現在の端末状態")
                    Spacer()
                    Image(systemName: detection.state.symbolName).foregroundStyle(.secondary)
                    Text(detection.state.displayName).foregroundStyle(.secondary)
                }
                if !detection.reason.isEmpty {
                    LabeledContent("判定の根拠", value: detection.reason)
                        .font(.footnote)
                }
                Picker("使用中のプロファイル", selection: $model.settings.activeProfileID) {
                    ForEach(model.settings.profiles) { profile in
                        Text(profile.name).tag(profile.id)
                    }
                }
                Toggle("プロファイルを固定（自動切り替えしない）", isOn: $model.settings.profileLocked)
            }

            Section("プレビュー") {
                ScaledKeyboardPreview(
                    settings: model.settings,
                    profileID: model.settings.profile(for: detection.state).id,
                    state: detection.state,
                    mode: .kana,
                    simulatedWidth: max(320, monitor.windowSize.width)
                )
                .listRowInsets(EdgeInsets())
                NavigationLink {
                    InputTestView()
                } label: {
                    Label("入力テスト", systemImage: "character.cursor.ibeam")
                }
                NavigationLink {
                    LayoutEditorView()
                } label: {
                    Label("レイアウトエディター", systemImage: "square.resize")
                }
            }

            Section {
                NavigationLink {
                    OtherView()
                } label: {
                    Label("その他", systemImage: "ellipsis.circle")
                }
            }
        }
        .navigationTitle("FlexFlick")
        .refreshable { model.refreshKeyboardStatus() }
    }

    @ViewBuilder
    private var keyboardStatusRow: some View {
        if let status = model.keyboardStatus {
            LabeledContent("有効化状況") {
                Label("有効", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            }
            LabeledContent("フルアクセス", value: status.hasFullAccess ? "許可" : "未許可")
            LabeledContent("最終使用", value: status.lastLaunch.formatted(date: .abbreviated, time: .shortened))
        } else {
            NavigationLink {
                SetupGuideView()
            } label: {
                LabeledContent("有効化状況") {
                    Text("未確認").foregroundStyle(.secondary)
                }
            }
            Text("キーボードを有効にし、フルアクセスを許可して一度使用すると、ここに状況が表示されます。")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}

/// 設定アプリ内で実際にフリック入力を試す
struct InputTestView: View {
    @Environment(SettingsModel.self) private var model
    @Environment(DeviceStateMonitor.self) private var monitor
    @State private var document = BufferTextDocument()
    @State private var text = ""
    @State private var converter: AzooKeyConverter?
    @State private var state: DeviceState?

    var body: some View {
        let detected = monitor.result(settings: model.settings.detection).state
        let previewState = state ?? detected
        VStack(spacing: 0) {
            ScrollView {
                Text(text.isEmpty ? "ここに入力結果が表示されます" : text)
                    .foregroundStyle(text.isEmpty ? .secondary : .primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .textSelection(.enabled)
            }
            .background(Color(.secondarySystemBackground))
            Picker("端末状態", selection: Binding(get: { previewState }, set: { state = $0 })) {
                ForEach(DeviceState.allCases) { Text($0.displayName).tag($0) }
            }
            .padding(.horizontal)
            if let converter {
                ScaledKeyboardPreview(
                    settings: model.settings,
                    profileID: model.settings.profile(for: previewState).id,
                    state: previewState,
                    mode: .kana,
                    interactive: true,
                    document: document,
                    converter: converter,
                    simulatedWidth: max(320, monitor.windowSize.width)
                )
            } else {
                ProgressView("変換辞書を読み込み中…").padding()
            }
        }
        .navigationTitle("入力テスト")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("クリア") { document.clear() }
        }
        .onAppear {
            document.onChange = { text = document.fullText }
            if converter == nil { converter = AzooKeyConverter() }
        }
    }
}
