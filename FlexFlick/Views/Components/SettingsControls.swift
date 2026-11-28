import FlexFlickCore
import SwiftUI

/// スライダーと数値の直接入力を組み合わせた設定行
struct ValueSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 1
    var unit: String = ""
    var format: String = "%.0f"

    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                TextField("", text: $text)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 72)
                    .focused($focused)
                    .onSubmit(commit)
                    .onChange(of: focused) { _, isFocused in
                        if !isFocused { commit() }
                    }
                    .foregroundStyle(.secondary)
                if !unit.isEmpty {
                    Text(unit).foregroundStyle(.secondary)
                }
            }
            Slider(value: $value, in: range, step: step)
                .accessibilityLabel(title)
        }
        .onAppear { text = String(format: format, value) }
        .onChange(of: value) { _, newValue in
            if !focused { text = String(format: format, newValue) }
        }
    }

    private func commit() {
        if let number = Double(text.replacingOccurrences(of: ",", with: ".")), number.isFinite {
            value = min(max(number, range.lowerBound), range.upperBound)
        }
        text = String(format: format, value)
    }
}

/// 未指定（標準の配色）を許す色の選択
struct OptionalColorPicker: View {
    let title: String
    @Binding var color: RGBAColor?
    var defaultColor: Color = .gray

    var body: some View {
        HStack {
            Toggle(title, isOn: Binding(
                get: { color != nil },
                set: { enabled in
                    color = enabled ? RGBAColor(UIColor(defaultColor)) : nil
                }
            ))
            if color != nil {
                ColorPicker("", selection: Binding(
                    get: { Color(uiColor: color?.uiColor ?? .gray) },
                    set: { color = RGBAColor(UIColor($0)) }
                ))
                .labelsHidden()
                .frame(width: 44)
            }
        }
    }
}

/// 編集対象（プロファイル × 端末状態）の選択
struct EditingTargetSection: View {
    @Environment(SettingsModel.self) private var model
    @State private var showCopySheet = false

    var body: some View {
        @Bindable var model = model
        Section {
            Picker("プロファイル", selection: $model.editingProfileID) {
                ForEach(model.settings.profiles) { profile in
                    Text(profile.name).tag(profile.id)
                }
            }
            Picker("端末状態", selection: $model.editingState) {
                ForEach(DeviceState.allCases) { state in
                    Label(state.displayName, systemImage: state.symbolName).tag(state)
                }
            }
            Button("この状態の設定を他の状態にコピー…") { showCopySheet = true }
        } header: {
            Text("編集対象")
        } footer: {
            Text("設定は端末状態ごとに独立して保存されます。実際に端末を開閉しなくても、ここで状態を切り替えて編集できます。")
        }
        .sheet(isPresented: $showCopySheet) {
            CopyStateSheet()
        }
    }
}

/// ある端末状態の設定を他の状態へコピーするシート
struct CopyStateSheet: View {
    @Environment(SettingsModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var targets: Set<DeviceState> = []

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(DeviceState.allCases.filter { $0 != model.editingState }) { state in
                        Button {
                            if targets.contains(state) { targets.remove(state) } else { targets.insert(state) }
                        } label: {
                            HStack {
                                Label(state.displayName, systemImage: state.symbolName)
                                    .foregroundStyle(Color.primary)
                                Spacer()
                                if targets.contains(state) {
                                    Image(systemName: "checkmark").foregroundStyle(Color.accentColor)
                                }
                            }
                        }
                    }
                } header: {
                    Text("「\(model.editingState.displayName)」の設定をコピーする先")
                } footer: {
                    Text("サイズ・位置・キー配置・デザイン・操作設定をすべてコピーします。コピー後は各状態で個別に調整できます。")
                }
            }
            .navigationTitle("設定のコピー")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("キャンセル") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("コピー") {
                        model.copyEditingState(to: Array(targets))
                        dismiss()
                    }
                    .disabled(targets.isEmpty)
                }
            }
        }
    }
}

/// キーの機能の選択（種類 + パラメータ）
struct KeyActionPicker: View {
    let title: String
    @Binding var action: KeyAction

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Picker(title, selection: Binding(
                get: { action.kind },
                set: { kind in
                    if kind != action.kind { action = KeyAction(kind: kind) }
                }
            )) {
                ForEach(KeyAction.Kind.allCases) { kind in
                    Text(kind.displayName).tag(kind)
                }
            }
            switch action {
            case .input(let text):
                TextField("入力する文字・文字列", text: Binding(
                    get: { text },
                    set: { action = .input($0) }
                ), axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(1...4)
            case .deleteCount(let count):
                Stepper("削除する文字数: \(count)", value: Binding(
                    get: { count },
                    set: { action = .deleteCount(min(max(1, $0), 500)) }
                ), in: 1...500)
            case .switchMode(let mode):
                Picker("切り替え先", selection: Binding(
                    get: { mode },
                    set: { action = .switchMode($0) }
                )) {
                    ForEach(KeyboardMode.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)
            case .setAlignment(let alignment):
                Picker("位置", selection: Binding(
                    get: { alignment },
                    set: { action = .setAlignment($0) }
                )) {
                    ForEach([KeyboardAlignment.left, .center, .right], id: \.self) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)
            default:
                EmptyView()
            }
        }
    }
}

/// キーの全操作（タップ・4方向フリック・長押し）の割り当て
struct KeyActionsEditor: View {
    @Binding var actions: KeyActions

    var body: some View {
        KeyActionPicker(title: "タップ", action: $actions.tap)
        KeyActionPicker(title: "左フリック", action: $actions.left)
        KeyActionPicker(title: "上フリック", action: $actions.up)
        KeyActionPicker(title: "右フリック", action: $actions.right)
        KeyActionPicker(title: "下フリック", action: $actions.down)
        KeyActionPicker(title: "長押し", action: $actions.longPress)
    }
}
