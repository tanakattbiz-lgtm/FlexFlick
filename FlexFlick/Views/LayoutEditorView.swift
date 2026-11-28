import FlexFlickCore
import SwiftUI

/// 編集の取り消し・やり直し
struct EditHistory {
    private(set) var undoStack: [StateConfiguration] = []
    private(set) var redoStack: [StateConfiguration] = []

    mutating func record(_ configuration: StateConfiguration) {
        undoStack.append(configuration)
        if undoStack.count > 100 { undoStack.removeFirst() }
        redoStack.removeAll()
    }

    mutating func undo(current: StateConfiguration) -> StateConfiguration? {
        guard let previous = undoStack.popLast() else { return nil }
        redoStack.append(current)
        return previous
    }

    mutating func redo(current: StateConfiguration) -> StateConfiguration? {
        guard let next = redoStack.popLast() else { return nil }
        undoStack.append(current)
        return next
    }

    mutating func clear() {
        undoStack.removeAll()
        redoStack.removeAll()
    }
}

/// キーボードを視覚的に編集する画面
struct LayoutEditorView: View {
    @Environment(SettingsModel.self) private var model

    @State private var selection: Set<UUID> = []
    @State private var multiSelect = false
    @State private var showGrid = true
    @State private var snapToGrid = true
    @State private var gridStep = 0.5
    @State private var testMode = false
    @State private var history = EditHistory()
    @State private var dragOrigins: [UUID: KeyDefinition]?
    @State private var resizeOrigin: KeyDefinition?
    @State private var frameOrigin: KeyboardFrame?
    @State private var showInspector = false
    @State private var showCopySheet = false
    @State private var confirmReset = false
    @State private var simulatedWidth: Double = 402
    @State private var testDocument = BufferTextDocument()
    @State private var testText = ""
    @State private var converter: AzooKeyConverter?

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            canvas
                .padding(.vertical, 8)
                .background(Color(.systemGroupedBackground))
            if testMode {
                Text(testText.isEmpty ? "キーボードで入力を試せます" : testText)
                    .foregroundStyle(testText.isEmpty ? .secondary : .primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(Color(.secondarySystemBackground))
            }
            controls
        }
        .navigationTitle("レイアウトエディター")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { undo() } label: { Image(systemName: "arrow.uturn.backward") }
                    .disabled(history.undoStack.isEmpty)
                    .accessibilityLabel("取り消し")
                Button { redo() } label: { Image(systemName: "arrow.uturn.forward") }
                    .disabled(history.redoStack.isEmpty)
                    .accessibilityLabel("やり直し")
            }
        }
        .sheet(isPresented: $showInspector) {
            if let id = selection.first, model.editingLayout.key(id: id) != nil {
                NavigationStack {
                    KeyInspectorView(key: keyBinding(id), layout: model.editingLayout, onBeginEdit: recordHistory)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("完了") { showInspector = false }
                            }
                        }
                }
                .presentationDetents([.medium, .large])
            }
        }
        .sheet(isPresented: $showCopySheet) { CopyStateSheet() }
        .confirmationDialog("このモードのキー配置を標準に戻しますか？", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("標準に戻す", role: .destructive) {
                recordHistory()
                model.resetEditingLayout()
                selection.removeAll()
            }
        }
        .onAppear {
            simulatedWidth = PreviewWidths.width(for: model.editingState)
            testDocument.onChange = { testText = testDocument.fullText }
        }
        .onChange(of: model.editingState) { _, state in
            simulatedWidth = PreviewWidths.width(for: state)
            history.clear()
            selection.removeAll()
        }
        .onChange(of: model.editingMode) { _, _ in selection.removeAll() }
        .onChange(of: testMode) { _, enabled in
            if enabled, converter == nil { converter = AzooKeyConverter() }
            selection.removeAll()
        }
    }

    // MARK: - キャンバス

    private var canvas: some View {
        let configuration = model.editingConfiguration
        let geometry = LayoutEngine.geometry(for: configuration.frame, cursorPad: configuration.cursorPad, containerWidth: simulatedWidth)
        let height = geometry.containerSize.height
        return GeometryReader { proxy in
            let scale = min(1, proxy.size.width / simulatedWidth)
            ZStack(alignment: .topLeading) {
                KeyboardPreview(
                    settings: model.settings,
                    profileID: model.editingProfileID,
                    state: model.editingState,
                    mode: model.editingMode,
                    interactive: testMode,
                    document: testDocument,
                    converter: testMode ? converter : nil
                )
                if !testMode {
                    overlay(configuration: configuration, geometry: geometry)
                }
            }
            .frame(width: simulatedWidth, height: height, alignment: .topLeading)
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: simulatedWidth * scale, height: height * scale, alignment: .topLeading)
            .frame(maxWidth: .infinity)
        }
        .aspectRatio(simulatedWidth / max(height, 1), contentMode: .fit)
    }

    private func overlay(configuration: StateConfiguration, geometry: KeyboardGeometry) -> some View {
        let layout = model.editingLayout
        let keysRect = geometry.keysRect
        let cell = LayoutEngine.cellSize(for: layout, keysRect: keysRect)
        return ZStack(alignment: .topLeading) {
            if showGrid {
                gridPath(layout: layout, keysRect: keysRect, cell: cell)
                    .stroke(Color.accentColor.opacity(0.25), style: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
                    .allowsHitTesting(false)
            }
            // キーボード全体の枠：候補欄の位置をドラッグして移動
            Rectangle()
                .stroke(Color.accentColor.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                .frame(width: geometry.keyboardRect.width, height: geometry.keyboardRect.height)
                .offset(x: geometry.keyboardRect.minX, y: geometry.keyboardRect.minY)
                .allowsHitTesting(false)
            Color.accentColor.opacity(0.08)
                .overlay {
                    Label("ドラッグで移動", systemImage: "arrow.up.and.down.and.arrow.left.and.right")
                        .font(.caption)
                        .foregroundStyle(Color.accentColor)
                }
                .frame(width: geometry.candidateRect.width, height: max(24, geometry.candidateRect.height))
                .offset(x: geometry.candidateRect.minX, y: geometry.candidateRect.minY)
                .gesture(moveKeyboardGesture())
            // 全体のリサイズハンドル（左上）
            handle(color: .orange)
                .offset(x: geometry.keyboardRect.minX - 11, y: geometry.keyboardRect.minY - 11)
                .gesture(resizeKeyboardGesture())
                .accessibilityLabel("キーボードの大きさを変更")

            ForEach(layout.keys) { key in
                let rect = LayoutEngine.keyRect(for: key, in: layout, keysRect: keysRect)
                let selected = selection.contains(key.id)
                RoundedRectangle(cornerRadius: 6)
                    .fill(key.isHidden ? Color.gray.opacity(0.25) : Color.accentColor.opacity(selected ? 0.22 : 0.001))
                    .overlay {
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(selected ? Color.accentColor : Color.accentColor.opacity(0.35), lineWidth: selected ? 2.5 : 1)
                    }
                    .overlay {
                        if key.isHidden {
                            Image(systemName: "eye.slash").foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: rect.width, height: rect.height)
                    .offset(x: rect.minX, y: rect.minY)
                    .onTapGesture { toggleSelection(key.id) }
                    .gesture(moveKeysGesture(key: key, cell: cell))
            }

            if selection.count == 1, let id = selection.first, let key = layout.key(id: id) {
                let rect = LayoutEngine.keyRect(for: key, in: layout, keysRect: keysRect)
                handle(color: .accentColor)
                    .offset(x: rect.maxX - 11, y: rect.maxY - 11)
                    .gesture(resizeKeyGesture(key: key, cell: cell))
                    .accessibilityLabel("キーの大きさを変更")
            }
        }
        .frame(width: simulatedWidth, height: geometry.containerSize.height, alignment: .topLeading)
    }

    private func handle(color: Color) -> some View {
        Circle()
            .fill(color)
            .overlay(Circle().stroke(.white, lineWidth: 2))
            .frame(width: 22, height: 22)
            .shadow(radius: 1)
    }

    private func gridPath(layout: KeyLayout, keysRect: CGRect, cell: CGSize) -> Path {
        Path { path in
            let step = max(0.25, gridStep)
            var x = 0.0
            while x <= layout.columns + 0.001 {
                let px = keysRect.minX + CGFloat(x) * cell.width
                path.move(to: CGPoint(x: px, y: keysRect.minY))
                path.addLine(to: CGPoint(x: px, y: keysRect.maxY))
                x += step
            }
            var y = 0.0
            while y <= layout.rows + 0.001 {
                let py = keysRect.minY + CGFloat(y) * cell.height
                path.move(to: CGPoint(x: keysRect.minX, y: py))
                path.addLine(to: CGPoint(x: keysRect.maxX, y: py))
                y += step
            }
        }
    }

    // MARK: - ジェスチャー

    private func snap(_ value: Double) -> Double {
        guard snapToGrid else { return (value * 100).rounded() / 100 }
        return (value / gridStep).rounded() * gridStep
    }

    private func moveKeysGesture(key: KeyDefinition, cell: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                if dragOrigins == nil {
                    recordHistory()
                    if !selection.contains(key.id) { selection = [key.id] }
                    let layout = model.editingLayout
                    dragOrigins = Dictionary(uniqueKeysWithValues: layout.keys.filter { selection.contains($0.id) }.map { ($0.id, $0) })
                }
                guard let origins = dragOrigins else { return }
                let dx = Double(value.translation.width / max(cell.width, 1))
                let dy = Double(value.translation.height / max(cell.height, 1))
                var layout = model.editingLayout
                for index in layout.keys.indices {
                    guard let origin = origins[layout.keys[index].id] else { continue }
                    let maxX = max(0, layout.columns - origin.width)
                    let maxY = max(0, layout.rows - origin.height)
                    layout.keys[index].x = snap(origin.x + dx).clamped(to: 0...maxX)
                    layout.keys[index].y = snap(origin.y + dy).clamped(to: 0...maxY)
                }
                model.editingLayout = layout
            }
            .onEnded { _ in dragOrigins = nil }
    }

    private func resizeKeyGesture(key: KeyDefinition, cell: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { value in
                if resizeOrigin == nil {
                    recordHistory()
                    resizeOrigin = key
                }
                guard let origin = resizeOrigin else { return }
                var layout = model.editingLayout
                guard let index = layout.keys.firstIndex(where: { $0.id == origin.id }) else { return }
                let width = snap(origin.width + Double(value.translation.width / max(cell.width, 1)))
                let height = snap(origin.height + Double(value.translation.height / max(cell.height, 1)))
                layout.keys[index].width = width.clamped(to: 0.25...max(0.25, layout.columns - origin.x))
                layout.keys[index].height = height.clamped(to: 0.25...max(0.25, layout.rows - origin.y))
                model.editingLayout = layout
            }
            .onEnded { _ in resizeOrigin = nil }
    }

    private func moveKeyboardGesture() -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                if frameOrigin == nil {
                    recordHistory()
                    frameOrigin = model.editingConfiguration.frame
                }
                guard let origin = frameOrigin else { return }
                var frame = origin
                let originRect = LayoutEngine.geometry(for: origin, containerWidth: simulatedWidth).keyboardRect
                let available = simulatedWidth - origin.marginLeft - origin.marginRight - Double(originRect.width)
                if available > 0 {
                    let newX = Double(originRect.minX) - origin.marginLeft + Double(value.translation.width)
                    frame.alignment = .custom
                    frame.positionX = (newX / available).clamped(to: 0...1)
                    // 端に寄せたときは左寄せ・右寄せとして扱う
                    if frame.positionX < 0.01 { frame.alignment = .left; frame.positionX = 0 }
                    if frame.positionX > 0.99 { frame.alignment = .right; frame.positionX = 1 }
                }
                frame.marginBottom = (origin.marginBottom - Double(value.translation.height)).clamped(to: 0...200)
                model.editingConfiguration.frame = frame
            }
            .onEnded { _ in frameOrigin = nil }
    }

    private func resizeKeyboardGesture() -> some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { value in
                if frameOrigin == nil {
                    recordHistory()
                    frameOrigin = model.editingConfiguration.frame
                }
                guard let origin = frameOrigin else { return }
                var frame = origin
                // 右寄せでは左上ハンドルを左へ動かすと広がる。左寄せでは右へ動かすと狭まる
                let direction: Double = origin.alignment == .left ? 1 : -1
                let deltaWidth = Double(value.translation.width) * direction * (origin.alignment == .center ? 2 : 1)
                if frame.sizeMode == .fixed {
                    frame.width = (origin.width + deltaWidth).clamped(to: KeyboardFrame.widthRange)
                } else {
                    frame.widthRatio = (origin.widthRatio + deltaWidth / simulatedWidth).clamped(to: 0.2...1)
                }
                if frame.aspectLocked {
                    frame.height = (frame.width / max(frame.aspectRatio, 0.1)).clamped(to: KeyboardFrame.heightRange)
                } else {
                    frame.height = (origin.height - Double(value.translation.height)).clamped(to: KeyboardFrame.heightRange)
                }
                model.editingConfiguration.frame = frame
            }
            .onEnded { _ in frameOrigin = nil }
    }

    // MARK: - 操作パネル

    private var controls: some View {
        @Bindable var model = model
        return List {
            Section {
                Picker("モード", selection: $model.editingMode) {
                    ForEach(KeyboardMode.editable, id: \.self) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)
                Picker("端末状態", selection: $model.editingState) {
                    ForEach(DeviceState.allCases) { Text($0.displayName).tag($0) }
                }
                Toggle("入力テスト", isOn: $testMode)
            }
            if !testMode {
                Section("選択中のキー（\(selection.count)）") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            toolButton("追加", "plus.square", action: addKey)
                            toolButton("詳細", "slider.horizontal.3", disabled: selection.count != 1) { showInspector = true }
                            toolButton("削除", "trash", disabled: selection.isEmpty, action: deleteSelected)
                            toolButton("複製", "plus.square.on.square", disabled: selection.isEmpty, action: duplicateSelected)
                            toolButton("結合", "rectangle.compress.vertical", disabled: selection.count < 2, action: mergeSelected)
                            toolButton("表示切替", "eye", disabled: selection.isEmpty, action: toggleHidden)
                            toolButton("前面へ", "square.3.layers.3d.top.filled", disabled: selection.isEmpty) { reorder(toFront: true) }
                            toolButton("背面へ", "square.3.layers.3d.bottom.filled", disabled: selection.isEmpty) { reorder(toFront: false) }
                            toolButton("全選択", "checkmark.rectangle.stack") { selection = Set(model.editingLayout.keys.map(\.id)) }
                            toolButton("選択解除", "xmark.rectangle", disabled: selection.isEmpty) { selection.removeAll() }
                        }
                        .padding(.vertical, 4)
                    }
                    Toggle("複数選択", isOn: $multiSelect)
                }
                Section("グリッド") {
                    Toggle("グリッドを表示", isOn: $showGrid)
                    Toggle("グリッドに吸着", isOn: $snapToGrid)
                    Picker("刻み", selection: $gridStep) {
                        Text("1").tag(1.0)
                        Text("1/2").tag(0.5)
                        Text("1/4").tag(0.25)
                    }
                    .pickerStyle(.segmented)
                    Stepper("列数: \(model.editingLayout.columns, specifier: "%.1f")", value: layoutBinding(\.columns), in: 1...12, step: 0.5)
                    Stepper("行数: \(model.editingLayout.rows, specifier: "%.1f")", value: layoutBinding(\.rows), in: 1...10, step: 0.5)
                    ValueSlider(title: "キーの横間隔", value: layoutBinding(\.horizontalSpacing), range: 0...30, unit: "pt")
                    ValueSlider(title: "キーの縦間隔", value: layoutBinding(\.verticalSpacing), range: 0...30, unit: "pt")
                }
                Section("プレビュー") {
                    ValueSlider(title: "想定する画面幅", value: Binding(
                        get: { simulatedWidth },
                        set: {
                            simulatedWidth = $0
                            PreviewWidths.setWidth($0, for: model.editingState)
                        }
                    ), range: 300...1400, unit: "pt")
                }
                Section {
                    Button("他の端末状態へ設定をコピー…") { showCopySheet = true }
                    Button("このモードのキー配置を標準に戻す", role: .destructive) { confirmReset = true }
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    private func toolButton(_ title: String, _ symbol: String, disabled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.title3)
                Text(title).font(.caption2)
            }
            .frame(minWidth: 48)
        }
        .buttonStyle(.borderless)
        .disabled(disabled)
    }

    private func layoutBinding<Value>(_ keyPath: WritableKeyPath<KeyLayout, Value>) -> Binding<Value> {
        Binding(
            get: { model.editingLayout[keyPath: keyPath] },
            set: {
                recordHistory()
                model.editingLayout[keyPath: keyPath] = $0
            }
        )
    }

    private func keyBinding(_ id: UUID) -> Binding<KeyDefinition> {
        Binding(
            get: { model.editingLayout.key(id: id) ?? KeyDefinition(x: 0, y: 0, actions: KeyActions()) },
            set: { newValue in
                var layout = model.editingLayout
                guard let index = layout.keys.firstIndex(where: { $0.id == id }) else { return }
                layout.keys[index] = newValue
                model.editingLayout = layout
            }
        )
    }

    // MARK: - 編集操作

    private func recordHistory() {
        history.record(model.editingConfiguration)
    }

    private func undo() {
        if let previous = history.undo(current: model.editingConfiguration) {
            model.editingConfiguration = previous
        }
    }

    private func redo() {
        if let next = history.redo(current: model.editingConfiguration) {
            model.editingConfiguration = next
        }
    }

    private func toggleSelection(_ id: UUID) {
        if multiSelect {
            if selection.contains(id) { selection.remove(id) } else { selection.insert(id) }
        } else {
            selection = selection == [id] ? [] : [id]
        }
    }

    private func addKey() {
        recordHistory()
        var layout = model.editingLayout
        let key = KeyDefinition(x: 0, y: 0, label: "新規", style: .normal, actions: KeyActions(tap: .input("")))
        layout.keys.append(key)
        model.editingLayout = layout
        selection = [key.id]
        showInspector = true
    }

    private func deleteSelected() {
        recordHistory()
        var layout = model.editingLayout
        layout.keys.removeAll { selection.contains($0.id) }
        model.editingLayout = layout
        selection.removeAll()
    }

    private func duplicateSelected() {
        recordHistory()
        var layout = model.editingLayout
        var newIDs: Set<UUID> = []
        for key in layout.keys where selection.contains(key.id) {
            var copy = key
            copy.id = UUID()
            copy.x = min(copy.x + 0.5, max(0, layout.columns - copy.width))
            copy.y = min(copy.y + 0.5, max(0, layout.rows - copy.height))
            layout.keys.append(copy)
            newIDs.insert(copy.id)
        }
        model.editingLayout = layout
        selection = newIDs
    }

    /// 選択したキーを1つに結合する（最初のキーの機能を引き継ぐ）
    private func mergeSelected() {
        recordHistory()
        var layout = model.editingLayout
        let selected = layout.keys.filter { selection.contains($0.id) }
        guard var merged = selected.first else { return }
        let minX = selected.map(\.x).min() ?? 0
        let minY = selected.map(\.y).min() ?? 0
        let maxX = selected.map { $0.x + $0.width }.max() ?? 1
        let maxY = selected.map { $0.y + $0.height }.max() ?? 1
        merged.x = minX
        merged.y = minY
        merged.width = maxX - minX
        merged.height = maxY - minY
        layout.keys.removeAll { selection.contains($0.id) && $0.id != merged.id }
        if let index = layout.keys.firstIndex(where: { $0.id == merged.id }) { layout.keys[index] = merged }
        model.editingLayout = layout
        selection = [merged.id]
    }

    private func toggleHidden() {
        recordHistory()
        var layout = model.editingLayout
        let hide = layout.keys.contains { selection.contains($0.id) && !$0.isHidden }
        for index in layout.keys.indices where selection.contains(layout.keys[index].id) {
            layout.keys[index].isHidden = hide
        }
        model.editingLayout = layout
    }

    /// 重なったキーの前後関係（後ろの要素ほど前面でタッチ判定も優先）
    private func reorder(toFront: Bool) {
        recordHistory()
        var layout = model.editingLayout
        let selected = layout.keys.filter { selection.contains($0.id) }
        layout.keys.removeAll { selection.contains($0.id) }
        layout.keys = toFront ? layout.keys + selected : selected + layout.keys
        model.editingLayout = layout
    }
}
