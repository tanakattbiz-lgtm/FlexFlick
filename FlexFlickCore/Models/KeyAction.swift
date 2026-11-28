import Foundation

/// キーボードの入力モード
public enum KeyboardMode: String, Codable, CaseIterable, Sendable {
    case kana
    case alphabet
    case number
    case emoji

    public var displayName: String {
        switch self {
        case .kana: "かな"
        case .alphabet: "英字"
        case .number: "数字・記号"
        case .emoji: "絵文字"
        }
    }

    /// レイアウトを持つ（キー編集できる）モード
    public static let editable: [KeyboardMode] = [.kana, .alphabet, .number]
}

/// キーボードの横方向の配置
public enum KeyboardAlignment: String, Codable, CaseIterable, Sendable {
    case left
    case center
    case right
    case custom

    public var displayName: String {
        switch self {
        case .left: "左寄せ"
        case .center: "中央"
        case .right: "右寄せ"
        case .custom: "任意位置"
        }
    }
}

/// フリック方向
public enum FlickDirection: String, Codable, CaseIterable, Sendable {
    case center
    case left
    case up
    case right
    case down

    public var displayName: String {
        switch self {
        case .center: "タップ"
        case .left: "左フリック"
        case .up: "上フリック"
        case .right: "右フリック"
        case .down: "下フリック"
        }
    }
}

/// キーに割り当て可能な機能
public enum KeyAction: Hashable, Sendable {
    case none
    /// 任意の文字・文字列の入力（記号・定型文も含む）
    case input(String)
    case deleteBackward
    case deleteSentence
    case deleteLine
    case deleteWord
    case deleteCount(Int)
    case undoDelete
    /// 文脈に応じた取り消し（変換の取り消し → 削除の取り消し）
    case undo
    case cursorLeft
    case cursorRight
    case switchMode(KeyboardMode)
    case cycleMode
    case nextProfile
    case cycleAlignment
    case setAlignment(KeyboardAlignment)
    case convert
    case confirm
    case space
    /// 全角空白の入力（未確定文字列があれば確定してから入れる）
    case fullWidthSpace
    case returnKey
    /// ゛゜小 の巡回
    case modifierCycle
    case dakuten
    case handakuten
    case smallKana
    case toggleCase
    /// 次の1文字を大文字にする（2回続けて押すと大文字固定）
    case shift
    /// キーボード切り替えが必要な環境では地球儀、不要なら絵文字
    case globeOrEmoji
    case nextKeyboard
    case dismissKeyboard
    case phraseList
    case quickMenu
}

extension KeyAction {
    /// UI で選択するための機能の種類
    public enum Kind: String, CaseIterable, Identifiable, Sendable {
        case none, input, deleteBackward, deleteSentence, deleteLine, deleteWord, deleteCount
        case undoDelete, undo, cursorLeft, cursorRight, switchMode, cycleMode, nextProfile
        case cycleAlignment, setAlignment, convert, confirm, space, fullWidthSpace, returnKey
        case modifierCycle, dakuten, handakuten, smallKana, toggleCase, shift
        case globeOrEmoji, nextKeyboard, dismissKeyboard, phraseList, quickMenu

        public var id: String { rawValue }

        public var displayName: String {
            switch self {
            case .none: "機能なし"
            case .input: "文字・文字列入力"
            case .deleteBackward: "1文字削除"
            case .deleteSentence: "文単位削除"
            case .deleteLine: "行単位削除"
            case .deleteWord: "空白単位削除"
            case .deleteCount: "指定文字数削除"
            case .undoDelete: "削除取り消し"
            case .undo: "取り消し"
            case .cursorLeft: "カーソル左移動"
            case .cursorRight: "カーソル右移動"
            case .switchMode: "入力モード切り替え"
            case .cycleMode: "入力モード巡回"
            case .nextProfile: "プロファイル切り替え"
            case .cycleAlignment: "キーボード位置切り替え"
            case .setAlignment: "キーボード位置指定"
            case .convert: "変換"
            case .confirm: "確定"
            case .space: "空白"
            case .fullWidthSpace: "全角空白"
            case .returnKey: "改行"
            case .modifierCycle: "゛゜小 切り替え"
            case .dakuten: "濁点"
            case .handakuten: "半濁点"
            case .smallKana: "小文字"
            case .toggleCase: "大文字/小文字"
            case .shift: "シフト（次を大文字）"
            case .globeOrEmoji: "絵文字/キーボード切替"
            case .nextKeyboard: "次のキーボード"
            case .dismissKeyboard: "キーボードを閉じる"
            case .phraseList: "定型文一覧"
            case .quickMenu: "クイックメニュー"
            }
        }
    }

    public var kind: Kind {
        switch self {
        case .none: .none
        case .input: .input
        case .deleteBackward: .deleteBackward
        case .deleteSentence: .deleteSentence
        case .deleteLine: .deleteLine
        case .deleteWord: .deleteWord
        case .deleteCount: .deleteCount
        case .undoDelete: .undoDelete
        case .undo: .undo
        case .cursorLeft: .cursorLeft
        case .cursorRight: .cursorRight
        case .switchMode: .switchMode
        case .cycleMode: .cycleMode
        case .nextProfile: .nextProfile
        case .cycleAlignment: .cycleAlignment
        case .setAlignment: .setAlignment
        case .convert: .convert
        case .confirm: .confirm
        case .space: .space
        case .fullWidthSpace: .fullWidthSpace
        case .returnKey: .returnKey
        case .modifierCycle: .modifierCycle
        case .dakuten: .dakuten
        case .handakuten: .handakuten
        case .smallKana: .smallKana
        case .toggleCase: .toggleCase
        case .shift: .shift
        case .globeOrEmoji: .globeOrEmoji
        case .nextKeyboard: .nextKeyboard
        case .dismissKeyboard: .dismissKeyboard
        case .phraseList: .phraseList
        case .quickMenu: .quickMenu
        }
    }

    /// 種類から既定パラメータ付きのアクションを作る
    public init(kind: Kind) {
        switch kind {
        case .none: self = .none
        case .input: self = .input("")
        case .deleteBackward: self = .deleteBackward
        case .deleteSentence: self = .deleteSentence
        case .deleteLine: self = .deleteLine
        case .deleteWord: self = .deleteWord
        case .deleteCount: self = .deleteCount(5)
        case .undoDelete: self = .undoDelete
        case .undo: self = .undo
        case .cursorLeft: self = .cursorLeft
        case .cursorRight: self = .cursorRight
        case .switchMode: self = .switchMode(.kana)
        case .cycleMode: self = .cycleMode
        case .nextProfile: self = .nextProfile
        case .cycleAlignment: self = .cycleAlignment
        case .setAlignment: self = .setAlignment(.right)
        case .convert: self = .convert
        case .confirm: self = .confirm
        case .space: self = .space
        case .fullWidthSpace: self = .fullWidthSpace
        case .returnKey: self = .returnKey
        case .modifierCycle: self = .modifierCycle
        case .dakuten: self = .dakuten
        case .handakuten: self = .handakuten
        case .smallKana: self = .smallKana
        case .toggleCase: self = .toggleCase
        case .shift: self = .shift
        case .globeOrEmoji: self = .globeOrEmoji
        case .nextKeyboard: self = .nextKeyboard
        case .dismissKeyboard: self = .dismissKeyboard
        case .phraseList: self = .phraseList
        case .quickMenu: self = .quickMenu
        }
    }

    public var isNone: Bool { self == .none }

    /// 削除系アクションかどうか（連続削除・効果音の判定に使用）
    public var isDeletion: Bool {
        switch self {
        case .deleteBackward, .deleteSentence, .deleteLine, .deleteWord, .deleteCount: true
        default: false
        }
    }

    /// フリックガイドや自動ラベルに表示する短い文字列
    public var shortLabel: String {
        switch self {
        case .none: ""
        case .input(let text): text == "\n" ? "⏎" : text
        case .deleteBackward: "⌫"
        case .deleteSentence: "文⌫"
        case .deleteLine: "行⌫"
        case .deleteWord: "語⌫"
        case .deleteCount(let count): "\(count)⌫"
        case .undoDelete: "戻す"
        case .undo: "↺"
        case .cursorLeft: "←"
        case .cursorRight: "→"
        case .switchMode(let mode):
            switch mode {
            case .kana: "あいう"
            case .alphabet: "ABC"
            case .number: "☆123"
            case .emoji: "😀"
            }
        case .cycleMode: "モード"
        case .nextProfile: "切替"
        case .cycleAlignment: "⇆"
        case .setAlignment(let alignment):
            switch alignment {
            case .left: "⇤"
            case .right: "⇥"
            case .center: "⇹"
            case .custom: "⇆"
            }
        case .convert: "変換"
        case .confirm: "確定"
        case .space: "空白"
        case .fullWidthSpace: "全角"
        case .returnKey: "改行"
        case .modifierCycle: "゛゜小"
        case .dakuten: "゛"
        case .handakuten: "゜"
        case .smallKana: "小"
        case .toggleCase: "a/A"
        case .shift: "⇧"
        case .globeOrEmoji: "😀"
        case .nextKeyboard: "🌐"
        case .dismissKeyboard: "⌄"
        case .phraseList: "定型"
        case .quickMenu: "⚙︎"
        }
    }

    /// 自動ラベル用の SF Symbol 名（文字ラベルより優先されるもの）
    public var defaultSymbolName: String? {
        switch self {
        case .deleteBackward: "delete.left"
        case .cursorLeft: "arrow.left"
        case .cursorRight: "arrow.right"
        case .undo: "arrow.uturn.backward"
        case .shift: "shift"
        case .nextKeyboard: "globe"
        case .dismissKeyboard: "keyboard.chevron.compact.down"
        case .globeOrEmoji: "face.smiling"
        case .quickMenu: "slider.horizontal.3"
        default: nil
        }
    }
}

// MARK: - Codable（読みやすいJSON形式で保存する）

extension KeyAction: Codable {
    private enum CodingKeys: String, CodingKey {
        case type
        case value
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let typeName = container.value(.type, default: "none")
        guard let kind = Kind(rawValue: typeName) else {
            self = .none
            return
        }
        switch kind {
        case .input:
            self = .input(container.value(.value, default: ""))
        case .deleteCount:
            self = .deleteCount(container.value(.value, default: 5))
        case .switchMode:
            let raw: String = container.value(.value, default: KeyboardMode.kana.rawValue)
            self = .switchMode(KeyboardMode(rawValue: raw) ?? .kana)
        case .setAlignment:
            let raw: String = container.value(.value, default: KeyboardAlignment.right.rawValue)
            self = .setAlignment(KeyboardAlignment(rawValue: raw) ?? .right)
        default:
            self = KeyAction(kind: kind)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind.rawValue, forKey: .type)
        switch self {
        case .input(let text): try container.encode(text, forKey: .value)
        case .deleteCount(let count): try container.encode(count, forKey: .value)
        case .switchMode(let mode): try container.encode(mode.rawValue, forKey: .value)
        case .setAlignment(let alignment): try container.encode(alignment.rawValue, forKey: .value)
        default: break
        }
    }
}

/// 1つのキーに割り当てる操作ごとの機能
public struct KeyActions: Codable, Hashable, Sendable {
    public var tap: KeyAction
    public var left: KeyAction
    public var up: KeyAction
    public var right: KeyAction
    public var down: KeyAction
    public var longPress: KeyAction

    public init(
        tap: KeyAction = .none,
        left: KeyAction = .none,
        up: KeyAction = .none,
        right: KeyAction = .none,
        down: KeyAction = .none,
        longPress: KeyAction = .none
    ) {
        self.tap = tap
        self.left = left
        self.up = up
        self.right = right
        self.down = down
        self.longPress = longPress
    }

    /// 「タップ・左・上・右・下」の順で文字を割り当てる（iPhone標準の並び）
    public static func flick(_ characters: [String]) -> KeyActions {
        func at(_ index: Int) -> KeyAction {
            index < characters.count && !characters[index].isEmpty ? .input(characters[index]) : .none
        }
        return KeyActions(tap: at(0), left: at(1), up: at(2), right: at(3), down: at(4))
    }

    public subscript(direction: FlickDirection) -> KeyAction {
        get {
            switch direction {
            case .center: tap
            case .left: left
            case .up: up
            case .right: right
            case .down: down
            }
        }
        set {
            switch direction {
            case .center: tap = newValue
            case .left: left = newValue
            case .up: up = newValue
            case .right: right = newValue
            case .down: down = newValue
            }
        }
    }

    public var hasFlickActions: Bool {
        !left.isNone || !up.isNone || !right.isNone || !down.isNone
    }

    public var allActions: [KeyAction] { [tap, left, up, right, down, longPress] }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        tap = c.value(.tap, default: .none)
        left = c.value(.left, default: .none)
        up = c.value(.up, default: .none)
        right = c.value(.right, default: .none)
        down = c.value(.down, default: .none)
        longPress = c.value(.longPress, default: .none)
    }
}
