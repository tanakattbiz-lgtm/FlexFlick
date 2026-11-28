import FlexFlickCore
import SwiftUI

struct InputSettingsView: View {
    @Environment(SettingsModel.self) private var model

    var body: some View {
        let flick = model.binding(\.flick)
        List {
            EditingTargetSection()

            Section {
                ValueSlider(title: "フリック判定距離", value: flick.threshold, range: 4...120, unit: "pt")
                ValueSlider(title: "フリック感度", value: flick.sensitivity, range: 0.2...4, step: 0.05, unit: "倍", format: "%.2f")
                ValueSlider(title: "フリック判定角度（片側）", value: flick.angleTolerance, range: 10...45, unit: "°")
                ValueSlider(title: "長押し判定時間", value: flick.longPressDuration, range: 0.15...2, step: 0.05, unit: "秒", format: "%.2f")
                Picker("入力確定タイミング", selection: flick.commitTiming) {
                    ForEach(CommitTiming.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                ValueSlider(title: "連続入力の最小間隔", value: flick.minimumInterval, range: 0...0.5, step: 0.01, unit: "秒", format: "%.2f")
                NavigationLink("フリック方向の変更") { DirectionMapView() }
            } header: {
                Text("フリック")
            } footer: {
                Text("判定角度を45°未満にすると、斜め方向のフリックはタップとして扱います。")
            }

            Section("フリックガイド") {
                Toggle("フリックガイドを表示", isOn: flick.showGuide)
                ValueSlider(title: "ガイドのサイズ", value: flick.guideScale, range: 0.5...2, step: 0.05, unit: "倍", format: "%.2f")
                ValueSlider(title: "表示までの時間", value: flick.guideDelay, range: 0...1.5, step: 0.01, unit: "秒", format: "%.2f")
            }

            Section {
                Picker("英字の配列", selection: model.binding(\.layouts.alphabetStyle)) {
                    ForEach(AlphabetLayoutStyle.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)
                Button("この配列をすべての端末状態に適用") { applyAlphabetStyleToAllStates() }
            } header: {
                Text("英字入力")
            } footer: {
                Text("PC配列ではシフトキーで次の1文字が大文字になり、2回続けて押すと大文字に固定されます。配列を切り替えても、それぞれのキー配置の編集内容は残ります。")
            }

            Section("削除・キー操作") {
                NavigationLink("カーソル移動") { CursorPadSettingsView() }
                NavigationLink("削除キーの設定") { DeleteSettingsView() }
                NavigationLink("キー操作の割り当て") { KeyAssignmentListView() }
            }

            Section("日本語変換") {
                NavigationLink("日本語変換設定") { ConversionSettingsView() }
                NavigationLink("ユーザー辞書（\(model.settings.userDictionary.count)）") { UserDictionaryView() }
                NavigationLink("定型文（\(model.settings.phrases.count)）") { PhrasesView() }
            }
        }
        .navigationTitle("入力・操作")
    }

    private func applyAlphabetStyleToAllStates() {
        let style = model.editingConfiguration.layouts.alphabetStyle
        var profile = model.editingProfile
        for state in DeviceState.allCases {
            var configuration = profile.configuration(for: state)
            configuration.layouts.alphabetStyle = style
            profile.setConfiguration(configuration, for: state)
        }
        model.editingProfile = profile
    }
}

struct CursorPadSettingsView: View {
    @Environment(SettingsModel.self) private var model

    var body: some View {
        let pad = model.binding(\.cursorPad)
        List {
            EditingTargetSection()

            Section {
                Toggle("カーソル移動領域を使う", isOn: pad.enabled)
            } footer: {
                Text("帯の上を左右にスワイプすると、指を離さずに続けてカーソルを動かせます。帯の上では文字は入力されません。")
            }

            if pad.wrappedValue.enabled {
                Section {
                    ScaledKeyboardPreview(
                        settings: model.settings,
                        profileID: model.editingProfileID,
                        state: model.editingState,
                        mode: model.editingMode,
                        simulatedWidth: PreviewWidths.width(for: model.editingState)
                    )
                    .listRowInsets(EdgeInsets())
                    Picker("配置", selection: pad.position) {
                        ForEach(CursorPadPosition.allCases, id: \.self) { Text($0.displayName).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    if pad.wrappedValue.position != .toolbar {
                        ValueSlider(
                            title: pad.wrappedValue.position.isVertical ? "領域の幅" : "領域の高さ",
                            value: pad.size,
                            range: CursorPadSettings.sizeRange,
                            unit: "pt"
                        )
                    }
                } header: {
                    Text("領域")
                } footer: {
                    if pad.wrappedValue.position == .toolbar {
                        Text("候補欄のツールバーの空いた幅に表示します。キーは小さくなりませんが、変換候補や予測候補が出ている間は表示されません。")
                    } else {
                        Text("領域の分だけキーが小さくなります。キーが小さくなりすぎないよう、太さはキー領域の4割までに抑えます。")
                    }
                }

                Section {
                    ValueSlider(title: "スワイプ感度", value: pad.sensitivity, range: 0.2...3, step: 0.05, unit: "倍", format: "%.2f")
                    ValueSlider(title: "移動速度", value: pad.speed, range: 0.2...4, step: 0.05, unit: "倍", format: "%.2f")
                    Toggle("速く動かすと加速する", isOn: pad.accelerationEnabled)
                    if pad.wrappedValue.accelerationEnabled {
                        ValueSlider(title: "加速の強さ", value: pad.acceleration, range: 0...3, step: 0.05, unit: "倍", format: "%.2f")
                    }
                } header: {
                    Text("動き")
                } footer: {
                    Text("感度を上げると、少し指を動かしただけで動き始めます。ゆっくり動かすと1文字ずつ、速く大きく動かすと加速して多くの文字を移動します。")
                }

                Section {
                    Toggle("上下のスワイプで行を移動", isOn: pad.verticalEnabled)
                } footer: {
                    Text("iOS からは文字列しか取得できないため、改行で区切られた行の間を移動します。折り返して表示されている行の間は移動できません。")
                }

                Section {
                    Toggle("カーソル移動時に振動", isOn: pad.hapticsEnabled)
                } footer: {
                    Text("キーボードのフルアクセスが許可されていない場合、iOS によって振動が無効になることがあります。")
                }

                Section {
                    Button("この状態のカーソル移動設定を標準に戻す") { pad.wrappedValue = CursorPadSettings() }
                }
            }
        }
        .navigationTitle("カーソル移動")
    }
}

struct DirectionMapView: View {
    @Environment(SettingsModel.self) private var model

    var body: some View {
        let flick = model.binding(\.flick)
        List {
            Section {
                ForEach([FlickDirection.left, .up, .right, .down], id: \.self) { physical in
                    Picker(physical.displayName.replacingOccurrences(of: "フリック", with: "へ動かす"), selection: Binding(
                        get: { flick.wrappedValue.logicalDirection(for: physical) },
                        set: { logical in
                            if logical == physical {
                                flick.wrappedValue.directionMap[physical.rawValue] = nil
                            } else {
                                flick.wrappedValue.directionMap[physical.rawValue] = logical.rawValue
                            }
                        }
                    )) {
                        ForEach([FlickDirection.left, .up, .right, .down], id: \.self) { logical in
                            Text(logical.displayName).tag(logical)
                        }
                    }
                }
            } footer: {
                Text("指を動かした方向を、どの方向のフリックとして扱うかを変更します。例えば「上」と「下」を入れ替えると、下に動かしたときに上フリックの文字が入力されます。")
            }
            Section {
                Button("標準に戻す") { flick.wrappedValue.directionMap = [:] }
            }
        }
        .navigationTitle("フリック方向")
    }
}

struct DeleteSettingsView: View {
    @Environment(SettingsModel.self) private var model
    @State private var newDelimiter = ""

    private func isDeleteKey(_ key: KeyDefinition) -> Bool {
        key.actions.tap.isDeletion || key.icon == "delete.left"
    }

    /// すべての入力モードの削除キーに同じ操作を設定する
    private var deleteKeyActions: Binding<KeyActions> {
        Binding(
            get: {
                model.editingConfiguration.layouts.kana.keys.first(where: isDeleteKey)?.actions ?? KeyActions(tap: .deleteBackward)
            },
            set: { actions in
                var configuration = model.editingConfiguration
                for mode in KeyboardMode.editable {
                    var layout = configuration.layouts[mode]
                    for index in layout.keys.indices where isDeleteKey(layout.keys[index]) {
                        layout.keys[index].actions = actions
                    }
                    configuration.layouts[mode] = layout
                }
                model.editingConfiguration = configuration
            }
        )
    }

    var body: some View {
        let delete = model.binding(\.delete)
        List {
            Section {
                KeyActionsEditor(actions: deleteKeyActions)
            } header: {
                Text("削除キーの操作")
            } footer: {
                Text("初期設定：タップ＝1文字削除、左＝句読点・改行単位、上＝行単位、右＝削除取り消し、長押し＝連続削除。かな・英字・数字のすべてのモードに適用されます。")
            }

            Section {
                ForEach(delete.wrappedValue.delimiters, id: \.self) { delimiter in
                    Text(delimiter == "\n" ? "改行" : delimiter)
                }
                .onDelete { offsets in delete.wrappedValue.delimiters.remove(atOffsets: offsets) }
                .onMove { source, destination in delete.wrappedValue.delimiters.move(fromOffsets: source, toOffset: destination) }
                HStack {
                    TextField("区切り文字を追加（1文字）", text: $newDelimiter)
                    Button("追加") {
                        let value = String(newDelimiter.prefix(1))
                        if !value.isEmpty, !delete.wrappedValue.delimiters.contains(value) {
                            delete.wrappedValue.delimiters.append(value)
                        }
                        newDelimiter = ""
                    }
                    .disabled(newDelimiter.isEmpty)
                }
                if !delete.wrappedValue.delimiters.contains("\n") {
                    Button("改行を区切り文字に追加") { delete.wrappedValue.delimiters.append("\n") }
                }
                Button("標準の区切り文字に戻す") { delete.wrappedValue.delimiters = DeleteSettings.defaultDelimiters }
            } header: {
                Text("一括削除の区切り文字")
            } footer: {
                Text("「今日は仕事です。明日は休みです。」で左フリックすると「今日は仕事です。」になります。末尾が句読点の場合は、直前の文章もまとめて削除します。")
            }

            Section {
                Toggle("区切り文字も削除する", isOn: delete.includeDelimiter)
                Stepper("指定文字数削除: \(delete.wrappedValue.deleteCount)文字", value: delete.deleteCount, in: 1...500)
            } footer: {
                Text("「区切り文字も削除する」をオフにすると、末尾の句読点を残して手前の文章だけを削除します。")
            }

            Section("長押しの連続削除") {
                ValueSlider(title: "開始までの時間", value: delete.repeatDelay, range: 0.1...1.5, step: 0.05, unit: "秒", format: "%.2f")
                ValueSlider(title: "削除の間隔", value: delete.repeatInterval, range: 0.02...0.5, step: 0.01, unit: "秒", format: "%.2f")
                Toggle("だんだん速くする", isOn: delete.repeatAcceleration)
            }

            Section {
                Toggle("削除の取り消しを有効にする", isOn: delete.undoEnabled)
            } footer: {
                Text("入力欄やカーソル位置が削除直後から変わっている場合は、誤挿入を防ぐため取り消しを行いません。")
            }
        }
        .navigationTitle("削除キー")
        .toolbar { EditButton() }
    }
}

/// モードごとのキー一覧と、キーごとの機能の割り当て
struct KeyAssignmentListView: View {
    @Environment(SettingsModel.self) private var model

    var body: some View {
        @Bindable var model = model
        List {
            Section {
                Picker("モード", selection: $model.editingMode) {
                    ForEach(KeyboardMode.editable, id: \.self) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            Section {
                ForEach(model.editingLayout.keys) { key in
                    NavigationLink {
                        KeyInspectorView(key: Binding(
                            get: { model.editingLayout.key(id: key.id) ?? key },
                            set: { newValue in
                                var layout = model.editingLayout
                                if let index = layout.keys.firstIndex(where: { $0.id == key.id }) {
                                    layout.keys[index] = newValue
                                    model.editingLayout = layout
                                }
                            }
                        ), layout: model.editingLayout)
                    } label: {
                        HStack {
                            Text(key.label ?? key.actions.tap.shortLabel)
                                .frame(minWidth: 60, alignment: .leading)
                            Text(summary(key.actions))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            if key.isHidden {
                                Image(systemName: "eye.slash").foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .onMove { source, destination in model.editingLayout.keys.move(fromOffsets: source, toOffset: destination) }
                .onDelete { offsets in model.editingLayout.keys.remove(atOffsets: offsets) }
            } footer: {
                Text("並び順は重なったキーの前後関係（下にあるほど前面）です。必須キー（削除・改行・モード切替）がなくなった場合、キーボードは標準レイアウトで表示されます。")
            }
            Section {
                Button("このモードを標準に戻す", role: .destructive) { model.resetEditingLayout() }
            }
        }
        .navigationTitle("キー操作の割り当て")
        .toolbar { EditButton() }
    }

    private func summary(_ actions: KeyActions) -> String {
        [("←", actions.left), ("↑", actions.up), ("→", actions.right), ("↓", actions.down), ("長", actions.longPress)]
            .filter { !$0.1.isNone }
            .map { "\($0.0)\($0.1.shortLabel)" }
            .joined(separator: " ")
    }
}

struct ConversionSettingsView: View {
    @Environment(SettingsModel.self) private var model
    @State private var confirmReset = false

    var body: some View {
        @Bindable var model = model
        let conversion = $model.settings.conversion
        List {
            Section {
                Toggle("予測変換", isOn: conversion.predictionEnabled)
                Toggle("確定後の次の語を予測", isOn: conversion.postCompositionPrediction)
                Toggle("入力ミスを補正", isOn: conversion.typoCorrection)
                Toggle("絵文字を候補に表示", isOn: conversion.emojiCandidates)
            } footer: {
                Text("変換はすべて端末内で行われ、入力内容が外部に送信されることはありません。変換エンジンには AzooKeyKanaKanjiConverter を使用しています。")
            }
            Section {
                Toggle("変換を学習する", isOn: conversion.learningEnabled)
                Button("学習データをリセット", role: .destructive) { confirmReset = true }
            } footer: {
                Text("学習データは端末内にのみ保存されます。")
            }
        }
        .navigationTitle("日本語変換")
        .confirmationDialog("学習データをリセットしますか？", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("リセット", role: .destructive) { model.resetLearning() }
        }
    }
}

struct UserDictionaryView: View {
    @Environment(SettingsModel.self) private var model
    @State private var reading = ""
    @State private var word = ""

    var body: some View {
        @Bindable var model = model
        List {
            Section {
                TextField("読み（ひらがな）", text: $reading)
                TextField("単語", text: $word)
                Button("追加") {
                    let entry = UserDictionaryEntry(reading: KanaTransform.hiragana(reading.trimmingCharacters(in: .whitespaces)), word: word)
                    if entry.isValid { model.settings.userDictionary.append(entry) }
                    reading = ""
                    word = ""
                }
                .disabled(reading.isEmpty || word.isEmpty)
            } header: {
                Text("単語を追加")
            }
            Section("登録済み") {
                ForEach($model.settings.userDictionary) { $entry in
                    VStack(alignment: .leading) {
                        TextField("単語", text: $entry.word).font(.body)
                        TextField("読み", text: $entry.reading).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .onDelete { model.settings.userDictionary.remove(atOffsets: $0) }
            }
        }
        .navigationTitle("ユーザー辞書")
        .toolbar { EditButton() }
    }
}

struct PhrasesView: View {
    @Environment(SettingsModel.self) private var model
    @State private var title = ""
    @State private var text = ""

    var body: some View {
        @Bindable var model = model
        List {
            Section {
                TextField("タイトル（省略可）", text: $title)
                TextField("定型文", text: $text, axis: .vertical).lineLimit(1...5)
                Button("追加") {
                    model.settings.phrases.append(Phrase(title: title, text: text))
                    title = ""
                    text = ""
                }
                .disabled(text.isEmpty)
            } header: {
                Text("定型文を追加")
            } footer: {
                Text("キーボードの候補欄のツールバー、または「定型文一覧」を割り当てたキーから入力できます。キーの機能に「文字・文字列入力」で直接割り当てることもできます。")
            }
            Section("登録済み") {
                ForEach($model.settings.phrases) { $phrase in
                    VStack(alignment: .leading) {
                        TextField("タイトル", text: $phrase.title).font(.headline)
                        TextField("定型文", text: $phrase.text, axis: .vertical).font(.body)
                    }
                }
                .onDelete { model.settings.phrases.remove(atOffsets: $0) }
                .onMove { model.settings.phrases.move(fromOffsets: $0, toOffset: $1) }
            }
        }
        .navigationTitle("定型文")
        .toolbar { EditButton() }
    }
}
