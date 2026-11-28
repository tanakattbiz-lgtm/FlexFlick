import FlexFlickCore
import SwiftUI

struct LayoutSettingsView: View {
    @Environment(SettingsModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let frame = model.binding(\.frame)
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
                NavigationLink {
                    LayoutEditorView()
                } label: {
                    Label("レイアウトエディターで編集", systemImage: "square.resize")
                }
            }

            Section {
                Picker("サイズの指定", selection: frame.sizeMode) {
                    ForEach(SizeMode.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)
                if frame.wrappedValue.sizeMode == .fixed {
                    ValueSlider(title: "横幅", value: Binding(
                        get: { frame.wrappedValue.width },
                        set: { width in
                            frame.wrappedValue.width = width
                            if frame.wrappedValue.aspectLocked {
                                frame.wrappedValue.height = (width / frame.wrappedValue.aspectRatio).clamped(to: KeyboardFrame.heightRange)
                            }
                        }
                    ), range: KeyboardFrame.widthRange, unit: "pt")
                } else {
                    ValueSlider(title: "横幅（画面幅に対する割合）", value: Binding(
                        get: { frame.wrappedValue.widthRatio * 100 },
                        set: { frame.wrappedValue.widthRatio = $0 / 100 }
                    ), range: 20...100, unit: "%")
                }
                ValueSlider(title: "高さ", value: Binding(
                    get: { frame.wrappedValue.height },
                    set: { height in
                        frame.wrappedValue.height = height
                        if frame.wrappedValue.aspectLocked {
                            frame.wrappedValue.aspectRatio = frame.wrappedValue.width / height
                        }
                    }
                ), range: KeyboardFrame.heightRange, unit: "pt")
                Toggle("縦横比を固定", isOn: Binding(
                    get: { frame.wrappedValue.aspectLocked },
                    set: { locked in
                        frame.wrappedValue.aspectLocked = locked
                        if locked { frame.wrappedValue.aspectRatio = frame.wrappedValue.width / frame.wrappedValue.height }
                    }
                ))
                if frame.wrappedValue.aspectLocked {
                    ValueSlider(title: "縦横比（幅÷高さ）", value: frame.aspectRatio, range: 0.5...4, step: 0.01, format: "%.2f")
                }
                ValueSlider(title: "変換候補欄の高さ", value: frame.candidateBarHeight, range: 0...80, unit: "pt")
                ValueSlider(title: "キー領域の高さ", value: frame.keyAreaHeight, range: 60...480, unit: "pt")
            } header: {
                Text("キーボードサイズ")
            } footer: {
                Text("固定サイズの場合、端末を開いて画面が広くなってもキーボードは拡大しません。表示領域を超える場合のみ縮小します。")
            }

            Section("内側の余白") {
                ValueSlider(title: "上", value: frame.paddingTop, range: 0...60, unit: "pt")
                ValueSlider(title: "下", value: frame.paddingBottom, range: 0...60, unit: "pt")
                ValueSlider(title: "左", value: frame.paddingLeft, range: 0...60, unit: "pt")
                ValueSlider(title: "右", value: frame.paddingRight, range: 0...60, unit: "pt")
            }

            Section {
                Picker("配置", selection: Binding(
                    get: { frame.wrappedValue.alignment },
                    set: { alignment in
                        frame.wrappedValue.alignment = alignment
                        switch alignment {
                        case .left: frame.wrappedValue.positionX = 0
                        case .center: frame.wrappedValue.positionX = 0.5
                        case .right: frame.wrappedValue.positionX = 1
                        case .custom: break
                        }
                    }
                )) {
                    ForEach(KeyboardAlignment.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)
                if frame.wrappedValue.alignment == .custom {
                    ValueSlider(title: "横位置", value: Binding(
                        get: { frame.wrappedValue.positionX * 100 },
                        set: { frame.wrappedValue.positionX = $0 / 100 }
                    ), range: 0...100, unit: "%")
                }
                ValueSlider(title: "上端からの余白", value: frame.marginTop, range: 0...200, unit: "pt")
                ValueSlider(title: "下端からの余白（縦位置）", value: frame.marginBottom, range: 0...200, unit: "pt")
                ValueSlider(title: "左端からの余白", value: frame.marginLeft, range: 0...400, unit: "pt")
                ValueSlider(title: "右端からの余白", value: frame.marginRight, range: 0...400, unit: "pt")
                Toggle("空いた側に位置切り替えボタンを表示", isOn: frame.showSideSwitchButton)
            } header: {
                Text("キーボード位置")
            } footer: {
                Text("位置は iOS がキーボードに割り当てる表示領域の中で調整されます。")
            }

            Section {
                NavigationLink("端末状態の判定") { DetectionSettingsView() }
                NavigationLink("端末状態ごとのプロファイル") { StateProfileMapView() }
            } header: {
                Text("端末状態")
            }

            Section("プレビューの想定画面幅") {
                PreviewWidthRow(state: model.editingState)
            }
        }
        .navigationTitle("レイアウト")
    }
}

struct PreviewWidthRow: View {
    let state: DeviceState
    @State private var width: Double = 0

    var body: some View {
        ValueSlider(title: "\(state.displayName)の画面幅", value: $width, range: 300...1400, unit: "pt")
            .onAppear { width = PreviewWidths.width(for: state) }
            .onChange(of: state) { _, newState in width = PreviewWidths.width(for: newState) }
            .onChange(of: width) { _, newWidth in PreviewWidths.setWidth(newWidth, for: state) }
    }
}

struct DetectionSettingsView: View {
    @Environment(SettingsModel.self) private var model
    @Environment(DeviceStateMonitor.self) private var monitor

    var body: some View {
        @Bindable var model = model
        let detection = $model.settings.detection
        let result = monitor.result(settings: model.settings.detection)
        List {
            Section {
                LabeledContent("現在の判定", value: result.state.displayName)
                LabeledContent("根拠", value: result.reason)
                Toggle("端末状態を自動判定", isOn: detection.autoDetect)
                if !detection.wrappedValue.autoDetect {
                    Picker("固定する状態", selection: detection.manualState) {
                        ForEach(DeviceState.allCases) { Text($0.displayName).tag($0) }
                    }
                }
            }

            Section {
                ForEach(DeviceState.allCases) { state in
                    Toggle(isOn: Binding(
                        get: { detection.wrappedValue.enabledStates.contains(state) },
                        set: { enabled in
                            if enabled {
                                detection.wrappedValue.enabledStates.insert(state)
                            } else if state != .closedPortrait {
                                detection.wrappedValue.enabledStates.remove(state)
                            }
                        }
                    )) {
                        Label(state.displayName, systemImage: state.symbolName)
                    }
                    .disabled(state == .closedPortrait)
                }
            } header: {
                Text("判定に使う状態")
            } footer: {
                Text("無効にした状態は近い状態の設定で代用します（例：ブックスタイル → 半開き → 開いた状態）。")
            }

            Section {
                Toggle("ヒンジ情報を使う", isOn: detection.useHinge)
                Toggle("半開きをブック／ノートPCスタイルに分ける", isOn: detection.splitHalfOpen)
                ValueSlider(title: "半開きとする最小角度", value: detection.halfOpenMinAngle, range: 1...179, unit: "°")
                ValueSlider(title: "半開きとする最大角度", value: detection.halfOpenMaxAngle, range: 1...179, unit: "°")
            } header: {
                Text("開閉の判定")
            } footer: {
                Text("ヒンジ情報が取得できない場合は、画面の縦横比や横幅で開閉を推定します。")
            }

            Section("ヒンジ情報がない場合の推定") {
                ValueSlider(title: "開いた状態とみなす縦横比（未満）", value: detection.openAspectThreshold, range: 1...3, step: 0.01, format: "%.2f")
                ValueSlider(title: "開いた状態とみなす横幅（以上）", value: detection.openWidthThreshold, range: 300...1500, unit: "pt")
            }

            Section {
                ValueSlider(title: "傾きと判定する角度", value: detection.tiltAngle, range: 10...80, unit: "°")
                ValueSlider(title: "水平と判定する閾値", value: detection.flatThreshold, range: 0.5...0.99, step: 0.01, format: "%.2f")
            } header: {
                Text("傾き・水平")
            } footer: {
                Text("「左に傾けた状態」「右に傾けた状態」「水平に置いた状態」を有効にすると、モーションセンサーを使って判定します。")
            }

            Section {
                ValueSlider(title: "切り替えまでの待ち時間", value: detection.stabilizationDelay, range: 0...3, step: 0.1, unit: "秒", format: "%.1f")
            } footer: {
                Text("誤判定で頻繁にレイアウトが切り替わらないよう、状態が一定時間続いた場合のみ切り替えます。回転や開閉による画面幅の変化は即座に反映されます。")
            }
        }
        .navigationTitle("端末状態の判定")
    }
}

struct StateProfileMapView: View {
    @Environment(SettingsModel.self) private var model

    var body: some View {
        @Bindable var model = model
        List {
            Section {
                ForEach(DeviceState.allCases) { state in
                    Picker(selection: Binding(
                        get: { model.settings.stateProfileMap[state] },
                        set: { model.settings.stateProfileMap[state] = $0 }
                    )) {
                        Text("使用中のプロファイル").tag(UUID?.none)
                        ForEach(model.settings.profiles) { profile in
                            Text(profile.name).tag(Optional(profile.id))
                        }
                    } label: {
                        Label(state.displayName, systemImage: state.symbolName)
                    }
                }
            } footer: {
                Text("端末状態に応じてプロファイルを自動で切り替えます。「プロファイルを固定」がオンのときは、使用中のプロファイルのみを使います。")
            }
        }
        .navigationTitle("状態ごとのプロファイル")
    }
}
