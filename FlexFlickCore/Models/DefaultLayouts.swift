import Foundation

/// iPhone 標準の日本語12キーに近い既定レイアウト（5列 × 4行）
public enum DefaultLayouts {
    private static func character(_ x: Double, _ y: Double, _ chars: [String], label: String? = nil, subLabel: String? = nil) -> KeyDefinition {
        KeyDefinition(x: x, y: y, label: label, subLabel: subLabel, style: .normal, actions: .flick(chars))
    }

    private static func special(
        _ x: Double, _ y: Double,
        width: Double = 1, height: Double = 1,
        label: String? = nil, icon: String? = nil,
        style: KeyStyle = .special,
        _ actions: KeyActions
    ) -> KeyDefinition {
        KeyDefinition(x: x, y: y, width: width, height: height, label: label, icon: icon, style: style, actions: actions)
    }

    /// 左列の入力モード切り替え（上から 123・ABC・あいう・地球儀）
    static func modeColumn() -> [KeyDefinition] {
        [
            special(0, 0, label: "123", KeyActions(tap: .switchMode(.number))),
            special(0, 1, label: "ABC", KeyActions(tap: .switchMode(.alphabet))),
            special(0, 2, label: "あいう", KeyActions(tap: .switchMode(.kana))),
            special(0, 3, KeyActions(tap: .globeOrEmoji, up: .quickMenu, longPress: .nextKeyboard)),
        ]
    }

    /// 左列と右列の機能キー（全モード共通）
    private static func functionKeys() -> [KeyDefinition] {
        modeColumn() + [
            // 削除キー：タップ=1文字 / 左=句読点・改行単位 / 上=行単位 / 右=削除取り消し / 長押し=連続削除
            special(4, 0, icon: "delete.left", KeyActions(
                tap: .deleteBackward,
                left: .deleteSentence,
                up: .deleteLine,
                right: .undoDelete,
                down: .none,
                longPress: .deleteBackward
            )),
            // 空白キー：タップ=半角 / 左=全角 / 右=カーソル右移動
            special(4, 1, KeyActions(tap: .space, left: .fullWidthSpace, right: .cursorRight)),
            special(4, 2, height: 2, style: .accent, KeyActions(tap: .returnKey)),
        ]
    }

    public static func kana() -> KeyLayout {
        var keys = functionKeys()
        keys += [
            character(1, 0, ["あ", "い", "う", "え", "お"]),
            character(2, 0, ["か", "き", "く", "け", "こ"]),
            character(3, 0, ["さ", "し", "す", "せ", "そ"]),
            character(1, 1, ["た", "ち", "つ", "て", "と"]),
            character(2, 1, ["な", "に", "ぬ", "ね", "の"]),
            character(3, 1, ["は", "ひ", "ふ", "へ", "ほ"]),
            character(1, 2, ["ま", "み", "む", "め", "も"]),
            character(2, 2, ["や", "「", "ゆ", "」", "よ"]),
            character(3, 2, ["ら", "り", "る", "れ", "ろ"]),
            KeyDefinition(x: 1, y: 3, label: "゛゜小", style: .normal, actions: KeyActions(
                tap: .modifierCycle, left: .dakuten, up: .smallKana, right: .handakuten
            )),
            character(2, 3, ["わ", "を", "ん", "ー"]),
            character(3, 3, ["、", "。", "？", "！", "…"], label: "、。?!"),
        ]
        return KeyLayout(columns: 5, rows: 4, keys: keys)
    }

    public static func alphabet() -> KeyLayout {
        var keys = functionKeys()
        keys += [
            character(1, 0, ["@", "#", "/", "&", "_"], label: "@#/&_"),
            character(2, 0, ["a", "b", "c"], label: "ABC"),
            character(3, 0, ["d", "e", "f"], label: "DEF"),
            character(1, 1, ["g", "h", "i"], label: "GHI"),
            character(2, 1, ["j", "k", "l"], label: "JKL"),
            character(3, 1, ["m", "n", "o"], label: "MNO"),
            character(1, 2, ["p", "q", "r", "s"], label: "PQRS"),
            character(2, 2, ["t", "u", "v"], label: "TUV"),
            character(3, 2, ["w", "x", "y", "z"], label: "WXYZ"),
            KeyDefinition(x: 1, y: 3, label: "a/A", style: .normal, actions: KeyActions(tap: .toggleCase)),
            character(2, 3, ["'", "\"", "(", ")"], label: "'\"()"),
            character(3, 3, [".", ",", "?", "!"], label: ".,?!"),
        ]
        return KeyLayout(columns: 5, rows: 4, keys: keys)
    }

    /// PC 配列の上フリックで入力する文字（上段は数字、中段・下段は記号）
    static let qwertyUpFlicks: [Character: String] = {
        var map: [Character: String] = [:]
        for (letter, symbol) in zip("qwertyuiop", ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"]) { map[letter] = symbol }
        for (letter, symbol) in zip("asdfghjkl", ["@", "#", "$", "%", "&", "-", "+", "(", ")"]) { map[letter] = symbol }
        for (letter, symbol) in zip("zxcvbnm", ["*", "\"", "'", ":", ";", "!", "?"]) { map[letter] = symbol }
        return map
    }()

    /// PC 配列の文字キー。上フリックの文字を右上に小さく表示する
    static func qwertyLetter(_ letter: Character, x: Double, y: Double) -> KeyDefinition {
        let up = qwertyUpFlicks[letter]
        return KeyDefinition(
            x: x, y: y,
            subLabel: up,
            style: .normal,
            actions: KeyActions(tap: .input(String(letter)), up: up.map(KeyAction.input) ?? .none)
        )
    }

    /// PC と同じ QWERTY 配列（10列 × 4行）。シフトで大文字、2回続けて押すと大文字固定。
    /// 上フリックで、上段は数字（1〜0）、中段・下段は記号を入力する
    public static func qwerty() -> KeyLayout {
        func letters(_ row: String, y: Double, x: Double) -> [KeyDefinition] {
            row.enumerated().map { index, letter in qwertyLetter(letter, x: x + Double(index), y: y) }
        }
        var keys = letters("qwertyuiop", y: 0, x: 0)
        keys += letters("asdfghjkl", y: 1, x: 0.5)
        keys.append(special(0, 2, width: 1.5, KeyActions(tap: .shift)))
        keys += letters("zxcvbnm", y: 2, x: 1.5)
        keys.append(special(8.5, 2, width: 1.5, icon: "delete.left", KeyActions(
            tap: .deleteBackward,
            left: .deleteWord,
            right: .undoDelete,
            longPress: .deleteBackward
        )))
        keys += [
            special(0, 3, width: 1.25, label: "☆123", KeyActions(tap: .switchMode(.number), up: .switchMode(.kana))),
            special(1.25, 3, width: 1.25, label: "あいう", KeyActions(tap: .switchMode(.kana))),
            special(2.5, 3, width: 1.25, KeyActions(tap: .globeOrEmoji, up: .quickMenu, longPress: .nextKeyboard)),
            // PC 配列はタップ専用の半角スペース（指のずれで全角空白やカーソル移動を起こさない）
            special(3.75, 3, width: 3, style: .normal, KeyActions(tap: .space)),
            character(6.75, 3, [".", ",", "?", "!", "/"], label: ".", subLabel: "/"),
            special(7.75, 3, width: 2.25, style: .accent, KeyActions(tap: .returnKey)),
        ]
        return KeyLayout(columns: 10, rows: 4, horizontalSpacing: 4, verticalSpacing: 8, keys: keys)
    }

    public static func number() -> KeyLayout {
        var keys = functionKeys()
        keys += [
            character(1, 0, ["1", "☆", "♪", "→"], subLabel: "☆♪→"),
            character(2, 0, ["2", "¥", "$", "€"], subLabel: "¥$€"),
            character(3, 0, ["3", "%", "°", "#"], subLabel: "%°#"),
            character(1, 1, ["4", "○", "＊", "・"], subLabel: "○＊・"),
            character(2, 1, ["5", "+", "×", "÷"], subLabel: "+×÷"),
            character(3, 1, ["6", "<", "=", ">"], subLabel: "<=>"),
            character(1, 2, ["7", "「", "」", ":"], subLabel: "「」:"),
            character(2, 2, ["8", "〒", "々", "〆"], subLabel: "〒々〆"),
            character(3, 2, ["9", "^", "|", "\\"], subLabel: "^|\\"),
            character(1, 3, ["(", ")", "[", "]"], label: "()[]"),
            character(2, 3, ["0", "〜", "…"], subLabel: "〜…"),
            character(3, 3, [".", ",", "-", "/"], label: ".,-/"),
        ]
        return KeyLayout(columns: 5, rows: 4, keys: keys)
    }

    public static func layout(for mode: KeyboardMode) -> KeyLayout {
        switch mode {
        case .kana, .emoji: kana()
        case .alphabet: alphabet()
        case .number: number()
        }
    }
}
