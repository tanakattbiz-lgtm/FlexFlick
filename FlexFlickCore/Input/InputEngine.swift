import Foundation
import UIKit

/// キーボード本体（ホスト）に依頼する操作
public enum HostRequest: Equatable, Sendable {
    case nextKeyboard
    case dismissKeyboard
    case nextProfile
    case cycleAlignment
    case setAlignment(KeyboardAlignment)
    case showPhrases
    case showQuickMenu
}

/// 効果音の種類（標準キーボードの音に対応）
public enum FeedbackKind: Sendable {
    case character
    case delete
    case modifier
}

/// 画面表示に必要な入力状態
public struct EngineState: Equatable, Sendable {
    public var mode: KeyboardMode = .kana
    public var isComposing = false
    public var composingText = ""
    public var candidates: [ConversionCandidate] = []
    public var selectedCandidateIndex: Int?
    /// 候補が確定後の予測（未確定文字列なし）かどうか
    public var candidatesArePredictions = false
    public var returnLabel = "改行"
    public var spaceLabel = "空白"
    public var isUppercaseNext = false
    /// 英字の大文字固定（シフトを2回続けて押したとき）
    public var isCapsLock = false
}

/// フリック入力・日本語変換・削除の処理本体。
/// UI から独立しているため、キーボード拡張と設定アプリの入力テストで共通に使う。
@MainActor
public final class InputEngine {
    public private(set) var state = EngineState()
    public var onStateChange: ((EngineState) -> Void)?
    public var onHostRequest: ((HostRequest) -> Void)?

    public var document: TextDocument
    public let converter: JapaneseConverting?
    public var deleteSettings = DeleteSettings() {
        didSet { deleteUndo.limit = deleteSettings.undoLimit }
    }
    public var conversionSettings = ConversionSettings()
    public var candidateLimit = 40
    public var phrases: [Phrase] = []

    /// 未確定文字列（書記素単位）
    private var composition: [Character] = []
    private var cursor = 0
    private var deleteUndo = DeleteUndoBuffer()
    private var lastDeleteWasSingle = false
    private var lastShiftTime: TimeInterval = 0
    /// 変換の取り消し用：直前に確定した文字列とその読み
    private var lastCommit: (text: String, reading: String, documentID: UUID?)?

    public init(document: TextDocument, converter: JapaneseConverting?) {
        self.document = document
        self.converter = converter
        refreshLabels()
    }

    // MARK: - 公開操作

    public func setMode(_ mode: KeyboardMode) {
        if mode != state.mode, state.isComposing {
            commitComposition()
        }
        state.mode = mode
        // モードを切り替えたらシフトは解除する
        state.isUppercaseNext = false
        state.isCapsLock = false
        refreshLabels()
        publish()
    }

    /// 入力先が変わった（別のテキスト欄に移った）ときに内部状態だけを初期化する
    public func documentDidChange() {
        composition = []
        cursor = 0
        lastCommit = nil
        deleteUndo.clear()
        converter?.reset()
        state.candidates = []
        state.selectedCandidateIndex = nil
        state.candidatesArePredictions = false
        syncComposingState()
        refreshLabels()
        publish()
    }

    /// キーボードを閉じる前に未確定文字列を確定する
    public func finishComposition() {
        if state.isComposing { commitComposition() }
        converter?.close()
    }

    public func perform(_ action: KeyAction) {
        if !action.isDeletion { lastDeleteWasSingle = false }
        switch action {
        case .none:
            break
        case .input(let text):
            input(text)
        case .deleteBackward:
            deleteBackward()
        case .deleteSentence:
            bulkDelete(.sentence)
        case .deleteLine:
            bulkDelete(.line)
        case .deleteWord:
            bulkDelete(.word)
        case .deleteCount(let count):
            bulkDelete(.count(count))
        case .undoDelete:
            undoDelete()
        case .undo:
            undo()
        case .cursorLeft:
            moveCursor(-1)
        case .cursorRight:
            moveCursor(1)
        case .switchMode(let mode):
            setMode(mode)
        case .cycleMode:
            switch state.mode {
            case .kana: setMode(.alphabet)
            case .alphabet: setMode(.number)
            case .number, .emoji: setMode(.kana)
            }
        case .nextProfile:
            onHostRequest?(.nextProfile)
        case .cycleAlignment:
            onHostRequest?(.cycleAlignment)
        case .setAlignment(let alignment):
            onHostRequest?(.setAlignment(alignment))
        case .convert:
            if state.isComposing { selectNextCandidate() }
        case .confirm:
            if state.isComposing { commitComposition() }
        case .space:
            space()
        case .fullWidthSpace:
            fullWidthSpace()
        case .returnKey:
            returnKey()
        case .modifierCycle:
            transformLastCharacter(KanaTransform.cycle)
        case .dakuten:
            transformLastCharacter(KanaTransform.toggleDakuten)
        case .handakuten:
            transformLastCharacter(KanaTransform.toggleHandakuten)
        case .smallKana:
            transformLastCharacter(KanaTransform.toggleSmall)
        case .toggleCase:
            transformLastCharacter(KanaTransform.toggleCase)
        case .shift:
            shift()
        case .globeOrEmoji:
            setMode(.emoji)
        case .nextKeyboard:
            finishComposition()
            onHostRequest?(.nextKeyboard)
        case .dismissKeyboard:
            finishComposition()
            onHostRequest?(.dismissKeyboard)
        case .phraseList:
            onHostRequest?(.showPhrases)
        case .quickMenu:
            onHostRequest?(.showQuickMenu)
        }
    }

    /// 変換候補欄の候補を選んだとき
    public func selectCandidate(at index: Int) {
        guard state.candidates.indices.contains(index) else { return }
        let candidate = state.candidates[index]
        if state.candidatesArePredictions {
            document.insertText(candidate.text)
            converter?.didCommit(candidate)
            lastCommit = nil
            showPostPredictions()
            publish()
            return
        }
        commit(candidate)
    }

    /// 絵文字・定型文など、変換を通さずに挿入する
    public func insertDirect(_ text: String) {
        if state.isComposing { commitComposition() }
        document.insertText(text)
        lastCommit = nil
        clearCandidates()
        publish()
    }

    // MARK: - 文字入力

    private func input(_ text: String) {
        guard !text.isEmpty else { return }
        var text = text
        if state.mode == .alphabet, state.isUppercaseNext || state.isCapsLock, Self.isLowercaseLetter(text) {
            text = text.uppercased()
            // 大文字固定でなければ1文字で解除する（標準キーボードと同じ）
            if !state.isCapsLock { state.isUppercaseNext = false }
        }
        if state.mode != .emoji, text != "\n" {
            if state.selectedCandidateIndex != nil {
                // 候補を選択中に次の文字を入力した場合は、選択中の候補を確定してから続ける
                commitSelectedCandidate()
            }
            composition.insert(contentsOf: Array(text), at: cursor)
            cursor += text.count
            lastCommit = nil
            updateComposition()
            return
        }
        if state.isComposing { commitComposition() }
        document.insertText(text)
        lastCommit = nil
        clearCandidates()
        publish()
    }

    private static func isLowercaseLetter(_ text: String) -> Bool {
        text.count == 1 && text.lowercased() == text && text.uppercased() != text
    }

    /// シフト：1回で次の1文字だけ大文字、素早く2回で大文字固定、固定中に押すと解除
    private func shift() {
        let now = ProcessInfo.processInfo.systemUptime
        if state.isCapsLock {
            state.isCapsLock = false
            state.isUppercaseNext = false
        } else if state.isUppercaseNext, now - lastShiftTime < 0.4 {
            state.isCapsLock = true
        } else {
            state.isUppercaseNext.toggle()
        }
        lastShiftTime = now
        publish()
    }

    private func space() {
        if state.isComposing {
            if state.mode == .kana {
                selectNextCandidate()
                return
            }
        }
        insertSpace(" ")
    }

    /// 全角空白は変換中でも候補送りにせず、確定してから入れる
    private func fullWidthSpace() {
        insertSpace("\u{3000}")
    }

    private func insertSpace(_ text: String) {
        if state.isComposing {
            commitComposition(appending: text)
        } else {
            document.insertText(text)
        }
        lastCommit = nil
        clearCandidates()
        publish()
    }

    private func returnKey() {
        if state.isComposing {
            commitComposition()
            return
        }
        document.insertText("\n")
        lastCommit = nil
        clearCandidates()
        publish()
    }

    // MARK: - 未確定文字列と変換

    private func updateComposition() {
        state.selectedCandidateIndex = nil
        if composition.isEmpty {
            document.setMarkedText("", selectedRange: NSRange(location: 0, length: 0))
            document.unmarkText()
            converter?.reset()
            clearCandidates()
        } else {
            refreshCandidates()
            updateMarkedText()
        }
        syncComposingState()
        refreshLabels()
        publish()
    }

    private func refreshCandidates() {
        let reading = String(composition)
        var list = converter?.candidates(for: reading, limit: candidateLimit) ?? []
        // ひらがな・カタカナ・半角カナを補助候補として追加する
        let literals = [reading, KanaTransform.katakana(reading), KanaTransform.halfWidthKatakana(reading)]
        for literal in literals where !list.contains(where: { $0.text == literal && $0.consumedCount == composition.count }) {
            list.append(ConversionCandidate(text: literal, consumedCount: composition.count, source: .literal))
        }
        // 英数字モードでは原文と全角を先頭に置き、横スクロールせず選べるようにする。
        let fullWidth = reading.applyingTransform(.fullwidthToHalfwidth, reverse: true) ?? reading
        if state.mode == .alphabet || state.mode == .number {
            let preferred = [reading, fullWidth]
            list.removeAll { preferred.contains($0.text) && $0.consumedCount == composition.count }
            var leading: [ConversionCandidate] = []
            for text in preferred where !leading.contains(where: { $0.text == text }) {
                leading.append(ConversionCandidate(text: text, consumedCount: composition.count, source: .literal))
            }
            list.insert(contentsOf: leading, at: 0)
        } else if fullWidth != reading, !list.contains(where: { $0.text == fullWidth && $0.consumedCount == composition.count }) {
            list.append(ConversionCandidate(text: fullWidth, consumedCount: composition.count, source: .literal))
        }
        state.candidates = list
        state.candidatesArePredictions = false
    }

    private func updateMarkedText() {
        if let index = state.selectedCandidateIndex, state.candidates.indices.contains(index) {
            let candidate = state.candidates[index]
            let rest = String(composition.dropFirst(candidate.consumedCount))
            let text = candidate.text + rest
            document.setMarkedText(text, selectedRange: NSRange(location: (text as NSString).length, length: 0))
        } else {
            let text = String(composition)
            let location = String(composition.prefix(cursor)).utf16.count
            document.setMarkedText(text, selectedRange: NSRange(location: location, length: 0))
        }
    }

    private func selectNextCandidate() {
        guard !state.candidates.isEmpty else { return }
        if let index = state.selectedCandidateIndex {
            state.selectedCandidateIndex = (index + 1) % state.candidates.count
        } else {
            state.selectedCandidateIndex = 0
        }
        updateMarkedText()
        refreshLabels()
        publish()
    }

    private func commitSelectedCandidate() {
        guard let index = state.selectedCandidateIndex, state.candidates.indices.contains(index) else { return }
        commit(state.candidates[index], continueComposition: false)
    }

    /// 未確定文字列を確定する（選択中の候補があればそれを、なければ読みのまま）
    public func commitComposition(appending suffix: String = "") {
        guard !composition.isEmpty else { return }
        if let index = state.selectedCandidateIndex, state.candidates.indices.contains(index) {
            let candidate = state.candidates[index]
            let completesComposition = candidate.consumedCount >= composition.count
            commit(candidate, appending: completesComposition ? suffix : "")
            // 文節変換の残りを確定し、空白は最後の文節の後ろにだけ付ける。
            if !composition.isEmpty { commitComposition(appending: suffix) }
            return
        }
        let reading = String(composition)
        commit(ConversionCandidate(text: reading, consumedCount: composition.count, source: .literal), appending: suffix)
    }

    /// 候補を確定する。文節変換の場合は残りの読みを未確定のまま残す。
    private func commit(_ candidate: ConversionCandidate, continueComposition: Bool = true, appending suffix: String = "") {
        let consumed = min(max(1, candidate.consumedCount), composition.count)
        let reading = String(composition.prefix(consumed))
        // 確定と空白を別々のホスト操作にすると、未確定範囲の先頭へ空白が入ることがある。
        // 空白を含めて未確定範囲を置き換え、一度に確定する。
        let committedText = candidate.text + suffix
        document.setMarkedText(committedText, selectedRange: NSRange(location: committedText.utf16.count, length: 0))
        document.unmarkText()
        converter?.didCommit(candidate)
        composition.removeFirst(consumed)
        cursor = max(0, cursor - consumed)
        if cursor > composition.count || cursor == 0 { cursor = composition.count }
        lastCommit = suffix.isEmpty ? (candidate.text, reading, document.documentIdentifier) : nil
        state.selectedCandidateIndex = nil
        if composition.isEmpty {
            syncComposingState()
            showPostPredictions()
        } else {
            refreshCandidates()
            updateMarkedText()
            syncComposingState()
        }
        refreshLabels()
        publish()
    }

    private func showPostPredictions() {
        let predictions = converter?.postCompositionPredictions(limit: min(candidateLimit, 20)) ?? []
        state.candidates = predictions
        state.candidatesArePredictions = !predictions.isEmpty
        state.selectedCandidateIndex = nil
    }

    private func clearCandidates() {
        state.candidates = []
        state.candidatesArePredictions = false
        state.selectedCandidateIndex = nil
    }

    private func syncComposingState() {
        state.isComposing = !composition.isEmpty
        state.composingText = String(composition)
    }

    // MARK: - 削除

    private func deleteBackward() {
        if state.isComposing {
            if state.selectedCandidateIndex != nil {
                // 変換中の削除は変換を取り消して読みに戻す
                state.selectedCandidateIndex = nil
                updateMarkedText()
                refreshLabels()
                publish()
                return
            }
            if cursor > 0 {
                composition.remove(at: cursor - 1)
                cursor -= 1
                updateComposition()
            }
            return
        }
        lastCommit = nil
        clearCandidates()
        let before = document.contextBefore
        let after = document.contextAfter
        if let selected = document.selectedText, !selected.isEmpty {
            document.deleteBackward()
            lastDeleteWasSingle = false
            publish()
            return
        }
        guard !before.isEmpty else {
            // 取得できる文脈がない場合も1文字削除だけは行う（過剰削除はしない）
            document.deleteBackward()
            publish()
            return
        }
        let plan = DeleteCalculator.plan(before: before, unit: .character, settings: deleteSettings)
        document.deleteBackward()
        if deleteSettings.undoEnabled {
            deleteUndo.record(plan: plan, contextBeforeDeletion: before, contextAfter: after, documentID: document.documentIdentifier, coalesce: lastDeleteWasSingle)
        }
        lastDeleteWasSingle = true
        publish()
    }

    private func bulkDelete(_ unit: DeleteUnit) {
        lastDeleteWasSingle = false
        if state.isComposing {
            // 未確定文字列がある場合はまず未確定文字列を消す
            composition = []
            cursor = 0
            updateComposition()
            return
        }
        lastCommit = nil
        clearCandidates()
        let before = document.contextBefore
        let after = document.contextAfter
        let plan = DeleteCalculator.plan(before: before, unit: unit, settings: deleteSettings)
        guard !plan.isEmpty else {
            publish()
            return
        }
        let suffixLength = plan.preservedSuffix.utf16.count
        if suffixLength > 0 { document.adjustTextPosition(byCharacterOffset: -suffixLength) }
        for _ in 0..<plan.deletedText.count {
            document.deleteBackward()
        }
        if suffixLength > 0 { document.adjustTextPosition(byCharacterOffset: suffixLength) }
        if deleteSettings.undoEnabled {
            deleteUndo.record(plan: plan, contextBeforeDeletion: before, contextAfter: after, documentID: document.documentIdentifier, coalesce: false)
        }
        publish()
    }

    private func undoDelete() {
        guard deleteSettings.undoEnabled else { return }
        if state.isComposing { return }
        guard let entry = deleteUndo.popIfMatching(
            contextBefore: document.contextBefore,
            contextAfter: document.contextAfter,
            documentID: document.documentIdentifier
        ) else { return }
        let suffixLength = entry.preservedSuffix.utf16.count
        if suffixLength > 0 { document.adjustTextPosition(byCharacterOffset: -suffixLength) }
        document.insertText(entry.deletedText)
        if suffixLength > 0 { document.adjustTextPosition(byCharacterOffset: suffixLength) }
        lastDeleteWasSingle = false
        publish()
    }

    /// ↺ キー：変換中なら変換を取り消し、確定直後なら確定を取り消して読みに戻し、それ以外は削除を取り消す
    private func undo() {
        if state.isComposing {
            if state.selectedCandidateIndex != nil {
                state.selectedCandidateIndex = nil
                updateMarkedText()
                refreshLabels()
                publish()
            }
            return
        }
        if let last = lastCommit, last.documentID == document.documentIdentifier,
           document.contextBefore.hasSuffix(last.text) {
            for _ in 0..<last.text.count { document.deleteBackward() }
            composition = Array(last.reading)
            cursor = composition.count
            lastCommit = nil
            converter?.reset()
            updateComposition()
            return
        }
        undoDelete()
    }

    // MARK: - カーソル

    private func moveCursor(_ delta: Int) {
        moveCursor(by: delta)
    }

    /// 指定した文字数（書記素単位）だけカーソルを動かす。変換中は未確定文字列の中で動かす
    public func moveCursor(by count: Int) {
        guard count != 0 else { return }
        if state.isComposing {
            if state.selectedCandidateIndex != nil {
                state.selectedCandidateIndex = nil
            }
            cursor = (cursor + count).clamped(to: 0...composition.count)
            updateMarkedText()
            refreshLabels()
            publish()
            return
        }
        lastCommit = nil
        clearCandidates()
        // 絵文字などの結合文字を分割しないよう、書記素ごとの UTF-16 長で移動する。
        // 取得できる文脈の外は1単位ずつ動かす（端を越えた分は iOS 側で止まる）
        let characters = count < 0 ? Array(document.contextBefore.suffix(-count)) : Array(document.contextAfter.prefix(count))
        let known = characters.reduce(0) { $0 + $1.utf16.count }
        let length = known + abs(count) - characters.count
        document.adjustTextPosition(byCharacterOffset: count < 0 ? -length : length)
        publish()
    }

    /// 行単位でカーソルを動かす（負なら上）。
    /// iOS から取得できるのは文字列だけなので、改行で区切られた行の範囲で同じ列へ移動する。
    /// 折り返しによる見た目上の行は判別できない。
    public func moveCursor(byLines lines: Int) {
        guard lines != 0 else { return }
        if state.isComposing { commitComposition() }
        lastCommit = nil
        clearCandidates()
        let before = Array(document.contextBefore)
        let after = Array(document.contextAfter)
        let currentLineStart = (before.lastIndex { $0.isNewline }).map { $0 + 1 } ?? 0
        let column = before.count - currentLineStart
        if lines < 0 {
            var lineStart = currentLineStart
            var lineEnd = before.count
            for _ in 0..<(-lines) where lineStart > 0 {
                lineEnd = lineStart - 1
                lineStart = (before[..<lineEnd].lastIndex { $0.isNewline }).map { $0 + 1 } ?? 0
            }
            // 前の行がなければ、今の行の先頭へ動かす
            let target = lineStart == currentLineStart ? currentLineStart : min(lineStart + column, lineEnd)
            let length = before[target...].reduce(0) { $0 + $1.utf16.count }
            if length > 0 { document.adjustTextPosition(byCharacterOffset: -length) }
        } else {
            var lineEnd = after.firstIndex { $0.isNewline } ?? after.count
            var lineStart: Int?
            for _ in 0..<lines where lineEnd < after.count {
                lineStart = lineEnd + 1
                lineEnd = after[(lineEnd + 1)...].firstIndex { $0.isNewline } ?? after.count
            }
            // 次の行がなければ、今の行の末尾へ動かす
            let target = lineStart.map { min($0 + column, lineEnd) } ?? lineEnd
            let length = after[..<target].reduce(0) { $0 + $1.utf16.count }
            if length > 0 { document.adjustTextPosition(byCharacterOffset: length) }
        }
        publish()
    }

    // MARK: - 濁点・小文字・大文字

    private func transformLastCharacter(_ transform: (Character) -> Character?) {
        if state.isComposing {
            if state.selectedCandidateIndex != nil {
                state.selectedCandidateIndex = nil
            }
            guard cursor > 0, let replaced = transform(composition[cursor - 1]) else {
                updateMarkedText()
                publish()
                return
            }
            composition[cursor - 1] = replaced
            updateComposition()
            return
        }
        guard let last = document.contextBefore.last, let replaced = transform(last) else { return }
        document.deleteBackward()
        document.insertText(String(replaced))
        lastCommit = nil
        publish()
    }

    // MARK: - 表示

    private func refreshLabels() {
        if state.isComposing {
            state.spaceLabel = state.mode == .kana ? (state.selectedCandidateIndex == nil ? "変換" : "次候補") : (state.mode == .alphabet ? "space" : "空白")
            state.returnLabel = "確定"
        } else {
            state.spaceLabel = state.mode == .alphabet ? "space" : "空白"
            state.returnLabel = Self.returnTitle(for: document.returnKeyType)
        }
    }

    public static func returnTitle(for type: UIReturnKeyType) -> String {
        switch type {
        case .go: "開く"
        case .google, .yahoo, .search: "検索"
        case .join: "接続"
        case .next: "次へ"
        case .route: "経路"
        case .send: "送信"
        case .done: "完了"
        case .emergencyCall: "緊急電話"
        case .continue: "続ける"
        default: "改行"
        }
    }

    /// 入力欄の種類に合う初期モード
    public static func preferredMode(for type: UIKeyboardType) -> KeyboardMode? {
        switch type {
        case .numberPad, .decimalPad, .asciiCapableNumberPad, .numbersAndPunctuation, .phonePad: .number
        case .URL, .emailAddress, .asciiCapable, .twitter, .webSearch: .alphabet
        default: nil
        }
    }

    private func publish() {
        onStateChange?(state)
    }

    /// 返り値のラベル更新を外部から要求する（returnKeyType が変わったときなど）
    public func refreshDisplay() {
        refreshLabels()
        publish()
    }
}
