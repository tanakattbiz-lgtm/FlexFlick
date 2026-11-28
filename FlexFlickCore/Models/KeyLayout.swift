import Foundation

/// キーの見た目の分類（配色の切り替えに使用）
public enum KeyStyle: String, Codable, CaseIterable, Sendable {
    /// 文字キー
    case normal
    /// 機能キー（削除・モード切替など）
    case special
    /// 強調キー（確定・改行など）
    case accent

    public var displayName: String {
        switch self {
        case .normal: "文字キー"
        case .special: "特殊キー"
        case .accent: "強調キー"
        }
    }
}

/// 1つのキーの定義。座標・サイズはグリッド単位（小数可）で保持する。
public struct KeyDefinition: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double
    /// 表示文字。nil の場合はタップ動作から自動決定する
    public var label: String?
    /// 補助表示（例: 数字キーの「☆♪→」）
    public var subLabel: String?
    /// SF Symbols 名。指定時は文字ラベルより優先する
    public var icon: String?
    public var style: KeyStyle
    public var actions: KeyActions
    public var isHidden: Bool
    /// 個別の文字サイズ（nil でデザイン設定に従う）
    public var fontSize: Double?
    public var labelOffsetX: Double
    public var labelOffsetY: Double
    /// 個別の角丸（nil でデザイン設定に従う）
    public var cornerRadius: Double?
    /// 個別のキー背景色（nil でデザイン設定に従う）
    public var color: RGBAColor?
    /// 個別の文字色
    public var textColor: RGBAColor?

    public init(
        id: UUID = UUID(),
        x: Double,
        y: Double,
        width: Double = 1,
        height: Double = 1,
        label: String? = nil,
        subLabel: String? = nil,
        icon: String? = nil,
        style: KeyStyle = .normal,
        actions: KeyActions,
        isHidden: Bool = false,
        fontSize: Double? = nil,
        labelOffsetX: Double = 0,
        labelOffsetY: Double = 0,
        cornerRadius: Double? = nil,
        color: RGBAColor? = nil,
        textColor: RGBAColor? = nil
    ) {
        self.id = id
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.label = label
        self.subLabel = subLabel
        self.icon = icon
        self.style = style
        self.actions = actions
        self.isHidden = isHidden
        self.fontSize = fontSize
        self.labelOffsetX = labelOffsetX
        self.labelOffsetY = labelOffsetY
        self.cornerRadius = cornerRadius
        self.color = color
        self.textColor = textColor
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, default: UUID())
        x = c.value(.x, default: 0)
        y = c.value(.y, default: 0)
        width = c.value(.width, default: 1)
        height = c.value(.height, default: 1)
        label = c.optionalValue(.label)
        subLabel = c.optionalValue(.subLabel)
        icon = c.optionalValue(.icon)
        style = c.value(.style, default: .normal)
        actions = c.value(.actions, default: KeyActions())
        isHidden = c.value(.isHidden, default: false)
        fontSize = c.optionalValue(.fontSize)
        labelOffsetX = c.value(.labelOffsetX, default: 0)
        labelOffsetY = c.value(.labelOffsetY, default: 0)
        cornerRadius = c.optionalValue(.cornerRadius)
        color = c.optionalValue(.color)
        textColor = c.optionalValue(.textColor)
    }

    /// 不正な値を安全な範囲に補正する
    public mutating func sanitize(columns: Double, rows: Double) {
        width = width.sanitized(0.2...columns, fallback: 1)
        height = height.sanitized(0.2...rows, fallback: 1)
        x = x.sanitized(0...max(0, columns - width), fallback: 0)
        y = y.sanitized(0...max(0, rows - height), fallback: 0)
        if let size = fontSize { fontSize = size.sanitized(6...60, fallback: 20) }
        labelOffsetX = labelOffsetX.sanitized(-40...40, fallback: 0)
        labelOffsetY = labelOffsetY.sanitized(-40...40, fallback: 0)
        if let radius = cornerRadius { cornerRadius = radius.sanitized(0...40, fallback: 8) }
    }

    public var frame: CGRect { CGRect(x: x, y: y, width: width, height: height) }
}

/// 1つの入力モードのキー配置
public struct KeyLayout: Codable, Hashable, Sendable {
    /// グリッドの列数（キー座標の基準）
    public var columns: Double
    /// グリッドの行数
    public var rows: Double
    /// キー同士の横方向の間隔（pt）
    public var horizontalSpacing: Double
    /// キー同士の縦方向の間隔（pt）
    public var verticalSpacing: Double
    public var keys: [KeyDefinition]

    public init(columns: Double, rows: Double, horizontalSpacing: Double = 6, verticalSpacing: Double = 6, keys: [KeyDefinition]) {
        self.columns = columns
        self.rows = rows
        self.horizontalSpacing = horizontalSpacing
        self.verticalSpacing = verticalSpacing
        self.keys = keys
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        columns = c.value(.columns, default: 5)
        rows = c.value(.rows, default: 4)
        horizontalSpacing = c.value(.horizontalSpacing, default: 6)
        verticalSpacing = c.value(.verticalSpacing, default: 6)
        keys = c.value(.keys, default: LenientArray<KeyDefinition>(elements: [])).elements
    }

    public func key(id: UUID) -> KeyDefinition? {
        keys.first { $0.id == id }
    }

    public mutating func sanitize() {
        columns = columns.sanitized(1...12, fallback: 5)
        rows = rows.sanitized(1...10, fallback: 4)
        horizontalSpacing = horizontalSpacing.sanitized(0...30, fallback: 6)
        verticalSpacing = verticalSpacing.sanitized(0...30, fallback: 6)
        // 重複IDは新しいIDに振り直す
        var seen = Set<UUID>()
        for index in keys.indices {
            if seen.contains(keys[index].id) { keys[index].id = UUID() }
            seen.insert(keys[index].id)
            keys[index].sanitize(columns: columns, rows: rows)
        }
    }

    /// 入力に必須の機能（削除・改行・モード切替）がすべて表示キーに含まれるか
    public func containsRequiredActions(for mode: KeyboardMode) -> Bool {
        let visible = keys.filter { !$0.isHidden }.flatMap { $0.actions.allActions }
        let hasDelete = visible.contains { $0.isDeletion }
        let hasReturn = visible.contains { $0 == .returnKey || $0 == .confirm }
        let hasModeSwitch = visible.contains {
            switch $0 {
            case .switchMode, .cycleMode: true
            default: false
            }
        }
        return hasDelete && hasReturn && hasModeSwitch
    }
}

/// 英字入力の配列
public enum AlphabetLayoutStyle: String, Codable, CaseIterable, Sendable {
    /// 12キーのフリック入力
    case flick
    /// PC と同じ QWERTY 配列
    case qwerty

    public var displayName: String {
        switch self {
        case .flick: "フリック"
        case .qwerty: "PC配列"
        }
    }
}

/// モードごとのキー配置一式
public struct KeyLayoutSet: Codable, Hashable, Sendable {
    public var kana: KeyLayout
    /// 英字のフリック配列
    public var alphabet: KeyLayout
    /// 英字の PC 配列（切り替えてもフリック配列の編集内容は残す）
    public var qwerty: KeyLayout
    public var alphabetStyle: AlphabetLayoutStyle
    public var number: KeyLayout

    public init(
        kana: KeyLayout,
        alphabet: KeyLayout,
        number: KeyLayout,
        qwerty: KeyLayout = DefaultLayouts.qwerty(),
        alphabetStyle: AlphabetLayoutStyle = .flick
    ) {
        self.kana = kana
        self.alphabet = alphabet
        self.qwerty = qwerty
        self.alphabetStyle = alphabetStyle
        self.number = number
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kana = c.value(.kana, default: DefaultLayouts.kana())
        alphabet = c.value(.alphabet, default: DefaultLayouts.alphabet())
        qwerty = c.value(.qwerty, default: DefaultLayouts.qwerty())
        alphabetStyle = c.value(.alphabetStyle, default: .flick)
        number = c.value(.number, default: DefaultLayouts.number())
    }

    /// そのモードで今使っている配列の標準レイアウト（リセットや必須キー欠落時の代替に使う）
    public func defaultLayout(for mode: KeyboardMode) -> KeyLayout {
        mode == .alphabet && alphabetStyle == .qwerty ? DefaultLayouts.qwerty() : DefaultLayouts.layout(for: mode)
    }

    public subscript(mode: KeyboardMode) -> KeyLayout {
        get {
            switch mode {
            case .kana, .emoji: kana
            case .alphabet: alphabetStyle == .qwerty ? qwerty : alphabet
            case .number: number
            }
        }
        set {
            switch mode {
            case .kana, .emoji: kana = newValue
            case .alphabet:
                if alphabetStyle == .qwerty { qwerty = newValue } else { alphabet = newValue }
            case .number: number = newValue
            }
        }
    }

    public static func standard() -> KeyLayoutSet {
        KeyLayoutSet(kana: DefaultLayouts.kana(), alphabet: DefaultLayouts.alphabet(), number: DefaultLayouts.number())
    }

    public mutating func sanitize() {
        kana.sanitize()
        alphabet.sanitize()
        qwerty.sanitize()
        number.sanitize()
    }
}
