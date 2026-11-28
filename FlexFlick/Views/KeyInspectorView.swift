import FlexFlickCore
import SwiftUI

/// 1つのキーの詳細設定（表示・位置・サイズ・見た目・操作）
struct KeyInspectorView: View {
    @Binding var key: KeyDefinition
    let layout: KeyLayout
    var onBeginEdit: () -> Void = {}

    @State private var recorded = false

    var body: some View {
        Form {
            Section("表示") {
                TextField("表示文字（空欄で自動）", text: optionalText(\.label))
                TextField("補助表示（例: ☆♪→）", text: optionalText(\.subLabel))
                TextField("アイコン（SF Symbols 名）", text: optionalText(\.icon))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Picker("種類", selection: edit(\.style)) {
                    ForEach(KeyStyle.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                Toggle("非表示", isOn: edit(\.isHidden))
            }

            Section("位置とサイズ（グリッド単位）") {
                ValueSlider(title: "横位置", value: edit(\.x), range: 0...max(0.1, layout.columns - key.width), step: 0.05, format: "%.2f")
                ValueSlider(title: "縦位置", value: edit(\.y), range: 0...max(0.1, layout.rows - key.height), step: 0.05, format: "%.2f")
                ValueSlider(title: "横幅", value: edit(\.width), range: 0.25...layout.columns, step: 0.05, format: "%.2f")
                ValueSlider(title: "高さ", value: edit(\.height), range: 0.25...layout.rows, step: 0.05, format: "%.2f")
            }

            Section("見た目") {
                Toggle("文字サイズを個別に指定", isOn: Binding(
                    get: { key.fontSize != nil },
                    set: { mutate { $0.fontSize = $1 ? 20 : nil }($0) }
                ))
                if key.fontSize != nil {
                    ValueSlider(title: "文字サイズ", value: Binding(
                        get: { key.fontSize ?? 20 },
                        set: { value in mutate { k, _ in k.fontSize = value }(true) }
                    ), range: 6...60, unit: "pt")
                }
                ValueSlider(title: "文字の横位置", value: edit(\.labelOffsetX), range: -40...40, unit: "pt")
                ValueSlider(title: "文字の縦位置", value: edit(\.labelOffsetY), range: -40...40, unit: "pt")
                Toggle("角丸を個別に指定", isOn: Binding(
                    get: { key.cornerRadius != nil },
                    set: { mutate { $0.cornerRadius = $1 ? 8 : nil }($0) }
                ))
                if key.cornerRadius != nil {
                    ValueSlider(title: "角丸", value: Binding(
                        get: { key.cornerRadius ?? 8 },
                        set: { value in mutate { k, _ in k.cornerRadius = value }(true) }
                    ), range: 0...40, unit: "pt")
                }
                OptionalColorPicker(title: "キーの色", color: edit(\.color), defaultColor: .white)
                OptionalColorPicker(title: "文字の色", color: edit(\.textColor), defaultColor: .black)
            }

            Section("操作") {
                KeyActionsEditor(actions: edit(\.actions))
            }
        }
        .navigationTitle(key.label ?? key.actions.tap.shortLabel)
        .navigationBarTitleDisplayMode(.inline)
    }

    /// 最初の変更時だけ取り消し履歴に記録する
    private func edit<Value>(_ keyPath: WritableKeyPath<KeyDefinition, Value>) -> Binding<Value> {
        Binding(
            get: { key[keyPath: keyPath] },
            set: { value in
                beginEdit()
                key[keyPath: keyPath] = value
            }
        )
    }

    private func mutate(_ change: @escaping (inout KeyDefinition, Bool) -> Void) -> (Bool) -> Void {
        { flag in
            beginEdit()
            var copy = key
            change(&copy, flag)
            key = copy
        }
    }

    private func optionalText(_ keyPath: WritableKeyPath<KeyDefinition, String?>) -> Binding<String> {
        Binding(
            get: { key[keyPath: keyPath] ?? "" },
            set: { value in
                beginEdit()
                key[keyPath: keyPath] = value.isEmpty ? nil : value
            }
        )
    }

    private func beginEdit() {
        guard !recorded else { return }
        recorded = true
        onBeginEdit()
    }
}
