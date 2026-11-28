import FlexFlickCore
import SwiftUI

struct DesignSettingsView: View {
    @Environment(SettingsModel.self) private var model
    @State private var confirmReset = false

    var body: some View {
        let design = model.binding(\.design)
        let flick = model.binding(\.flick)
        List {
            EditingTargetSection()

            Section {
                ScaledKeyboardPreview(
                    settings: model.settings,
                    profileID: model.editingProfileID,
                    state: model.editingState,
                    mode: model.editingMode,
                    simulatedWidth: PreviewWidths.width(for: model.editingState)
                )
                .listRowInsets(EdgeInsets())
            }

            Section("背景") {
                Picker("外観", selection: design.appearance) {
                    ForEach(AppearanceMode.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                OptionalColorPicker(title: "背景色", color: design.backgroundColor, defaultColor: Color(white: 0.82))
                ValueSlider(title: "背景の不透明度", value: percent(design.backgroundOpacity), range: 0...100, unit: "%")
                ValueSlider(title: "全体の角丸", value: design.keyboardCornerRadius, range: 0...40, unit: "pt")
            }

            Section("キー") {
                OptionalColorPicker(title: "文字キーの色", color: design.keyColor, defaultColor: .white)
                OptionalColorPicker(title: "特殊キーの色", color: design.specialKeyColor, defaultColor: Color(white: 0.68))
                OptionalColorPicker(title: "強調キーの色", color: design.accentKeyColor, defaultColor: .blue)
                OptionalColorPicker(title: "押下時の色", color: design.pressedKeyColor, defaultColor: Color(white: 0.68))
                OptionalColorPicker(title: "枠線の色", color: design.borderColor, defaultColor: .gray)
                ValueSlider(title: "枠線の太さ", value: design.borderWidth, range: 0...6, step: 0.5, unit: "pt", format: "%.1f")
                ValueSlider(title: "キーの角丸", value: design.keyCornerRadius, range: 0...40, step: 0.5, unit: "pt", format: "%.1f")
                Toggle("影", isOn: design.shadowEnabled)
                ValueSlider(title: "キーの不透明度", value: percent(design.keyOpacity), range: 10...100, unit: "%")
            }

            Section("文字") {
                ValueSlider(title: "文字サイズ", value: design.fontSize, range: 8...48, unit: "pt")
                ValueSlider(title: "特殊キーの文字サイズ", value: design.specialFontSize, range: 8...40, unit: "pt")
                Picker("フォント", selection: design.fontDesign) {
                    ForEach(KeyFontDesign.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                Picker("文字の太さ", selection: design.fontWeight) {
                    ForEach(KeyFontWeight.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                OptionalColorPicker(title: "文字色", color: design.textColor, defaultColor: .black)
                Toggle("補助文字（フリック先）を表示", isOn: design.showSubLabels)
            }

            Section("変換候補欄") {
                ValueSlider(title: "高さ", value: model.binding(\.frame.candidateBarHeight), range: 0...80, unit: "pt")
                ValueSlider(title: "文字サイズ", value: design.candidateFontSize, range: 10...32, unit: "pt")
                OptionalColorPicker(title: "背景色", color: design.candidateBackgroundColor, defaultColor: Color(white: 0.9))
                Stepper("表示件数: \(design.wrappedValue.candidateMaxCount)", value: design.candidateMaxCount, in: 5...200, step: 5)
                ValueSlider(title: "候補の間隔", value: design.candidateSpacing, range: 4...60, unit: "pt")
            }

            Section {
                Toggle("入力時の振動", isOn: flick.hapticsEnabled)
                ValueSlider(title: "振動の強さ", value: percent(flick.hapticIntensity), range: 0...100, unit: "%")
                Toggle("入力時の効果音", isOn: flick.soundEnabled)
                Toggle("システムのキークリック音を使う", isOn: flick.useSystemClickSound)
                if !flick.wrappedValue.useSystemClickSound {
                    ValueSlider(title: "効果音の音量", value: percent(flick.soundVolume), range: 0...100, unit: "%")
                }
            } header: {
                Text("振動・効果音")
            } footer: {
                Text("キーボードでの振動・効果音は、フルアクセスが許可されていない場合 iOS により無効になることがあります。システムのクリック音の音量は端末の設定に従います。")
            }

            Section {
                Button("デザインを初期状態に戻す", role: .destructive) { confirmReset = true }
            }
        }
        .navigationTitle("デザイン")
        .confirmationDialog("この状態のデザイン設定を初期状態に戻しますか？", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("初期状態に戻す", role: .destructive) { model.resetEditingDesign() }
        }
    }

    private func percent(_ binding: Binding<Double>) -> Binding<Double> {
        Binding(get: { binding.wrappedValue * 100 }, set: { binding.wrappedValue = $0 / 100 })
    }
}
