import Foundation

/// 一括削除の単位
public enum DeleteUnit: Equatable, Sendable {
    case character
    /// 区切り文字（句読点・改行など）単位
    case sentence
    /// 改行単位
    case line
    /// 空白単位
    case word
    case count(Int)
}

/// 一括削除の計画
public struct DeletePlan: Equatable, Sendable {
    /// カーソルの直前で残す（削除しない）末尾の文字列。区切り文字を削除対象に含めない場合に使う
    public var preservedSuffix: String
    /// 実際に削除する文字列（preservedSuffix の手前）
    public var deletedText: String

    public var isEmpty: Bool { deletedText.isEmpty }
}

/// カーソル前の文字列から削除範囲を求める。
/// iOS から取得できた文字列の範囲を超えて削除することはない。
public enum DeleteCalculator {
    static let lineBreaks: Set<Character> = ["\n", "\r", "\r\n", "\u{2028}", "\u{2029}"]
    static let spaces: Set<Character> = [" ", "\u{3000}", "\t", "\n", "\r\n"]

    public static func plan(before context: String, unit: DeleteUnit, settings: DeleteSettings) -> DeletePlan {
        let characters = Array(context)
        guard !characters.isEmpty else { return DeletePlan(preservedSuffix: "", deletedText: "") }
        switch unit {
        case .character:
            return DeletePlan(preservedSuffix: "", deletedText: String(characters.last!))
        case .count(let count):
            let n = min(max(1, count), characters.count)
            return DeletePlan(preservedSuffix: "", deletedText: String(characters.suffix(n)))
        case .sentence:
            return chunk(characters, delimiters: settings.delimiterSet, includeDelimiter: settings.includeDelimiter)
        case .line:
            return chunk(characters, delimiters: lineBreaks, includeDelimiter: settings.includeDelimiter)
        case .word:
            return chunk(characters, delimiters: spaces, includeDelimiter: true)
        }
    }

    /// 削除する文字数（書記素クラスタ数）
    public static func charactersToDelete(before context: String, unit: DeleteUnit, settings: DeleteSettings) -> Int {
        plan(before: context, unit: unit, settings: settings).deletedText.count
    }

    /// 末尾から、直前の区切り文字の手前（または先頭）までを対象にする。
    /// 末尾が区切り文字の場合は、その区切り文字だけでなく直前の文章もまとめて対象にする。
    /// 例）「今日は仕事です。明日は休みです。」→「明日は休みです。」
    static func chunk(_ characters: [Character], delimiters: Set<Character>, includeDelimiter: Bool) -> DeletePlan {
        var index = characters.count
        while index > 0, delimiters.contains(characters[index - 1]) {
            index -= 1
        }
        let trailingStart = index
        while index > 0, !delimiters.contains(characters[index - 1]) {
            index -= 1
        }
        let trailing = String(characters[trailingStart...])
        let body = String(characters[index..<trailingStart])
        if includeDelimiter || body.isEmpty {
            // 区切り文字しか無い場合はそれを削除する（削除が進まなくなるのを防ぐ）
            return DeletePlan(preservedSuffix: "", deletedText: body + trailing)
        }
        return DeletePlan(preservedSuffix: trailing, deletedText: body)
    }
}

/// 削除の取り消しバッファ。
/// 削除直後の文脈を記録し、入力欄やカーソル位置が変わっていたら取り消しを行わない（誤挿入防止）。
public struct DeleteUndoBuffer: Sendable {
    public struct Entry: Equatable, Sendable {
        public var deletedText: String
        /// カーソル直前に残した文字列（この手前に戻す）
        public var preservedSuffix: String
        /// 削除直後のカーソル前の末尾（照合用）
        public var contextBefore: String
        /// 削除直後のカーソル後の先頭（照合用）
        public var contextAfter: String
        public var documentID: UUID?
    }

    public private(set) var entries: [Entry] = []
    public var limit: Int
    /// 照合に使う文脈の長さ
    static let matchLength = 24

    public init(limit: Int = 2000) {
        self.limit = limit
    }

    public var canUndo: Bool { !entries.isEmpty }

    /// 削除を記録する。
    /// - Parameters:
    ///   - contextBeforeDeletion: 削除前のカーソル前の文字列
    ///   - coalesce: 直前の記録と連続していれば1つにまとめる（1文字削除の連続など）
    public mutating func record(plan: DeletePlan, contextBeforeDeletion: String, contextAfter: String, documentID: UUID?, coalesce: Bool) {
        guard !plan.isEmpty else { return }
        let removedCount = plan.deletedText.count + plan.preservedSuffix.count
        let remaining = String(contextBeforeDeletion.dropLast(removedCount)) + plan.preservedSuffix
        let before = String(remaining.suffix(Self.matchLength))
        let after = String(contextAfter.prefix(Self.matchLength))
        let previousBefore = String(contextBeforeDeletion.suffix(Self.matchLength))
        if coalesce, plan.preservedSuffix.isEmpty, var last = entries.last, last.preservedSuffix.isEmpty,
           last.documentID == documentID, last.contextAfter == after, last.contextBefore == previousBefore {
            last.deletedText = plan.deletedText + last.deletedText
            last.contextBefore = before
            entries[entries.count - 1] = last
        } else {
            entries.append(Entry(
                deletedText: plan.deletedText,
                preservedSuffix: plan.preservedSuffix,
                contextBefore: before,
                contextAfter: after,
                documentID: documentID
            ))
        }
        trim()
    }

    private mutating func trim() {
        var total = entries.reduce(0) { $0 + $1.deletedText.count }
        while total > limit, entries.count > 1 {
            total -= entries.removeFirst().deletedText.count
        }
        if entries.count > 50 { entries.removeFirst(entries.count - 50) }
    }

    /// 現在の文脈が削除直後と一致する場合のみ、戻すべき内容を返す
    public mutating func popIfMatching(contextBefore: String, contextAfter: String, documentID: UUID?) -> Entry? {
        guard let last = entries.last else { return nil }
        let before = String(contextBefore.suffix(Self.matchLength))
        let after = String(contextAfter.prefix(Self.matchLength))
        guard last.documentID == documentID, last.contextBefore == before, last.contextAfter == after else {
            // 文脈が変わった場合は誤挿入を避けるため履歴を破棄する
            entries.removeAll()
            return nil
        }
        entries.removeLast()
        return last
    }

    public mutating func clear() {
        entries.removeAll()
    }
}
