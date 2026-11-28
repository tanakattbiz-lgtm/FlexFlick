import Foundation
import Testing
@testable import FlexFlickCore

/// 変換エンジンのモック（辞書に登録した読みだけを変換する）
@MainActor
final class MockConverter: JapaneseConverting {
    var dictionary: [String: [(text: String, consumed: Int?)]] = [:]
    private(set) var committed: [String] = []
    var postPredictions: [String] = []

    func candidates(for reading: String, limit: Int) -> [ConversionCandidate] {
        (dictionary[reading] ?? []).enumerated().map { index, entry in
            ConversionCandidate(text: entry.text, consumedCount: entry.consumed ?? reading.count, source: .engine(index))
        }
    }

    func didCommit(_ candidate: ConversionCandidate) { committed.append(candidate.text) }

    func postCompositionPredictions(limit: Int) -> [ConversionCandidate] {
        postPredictions.enumerated().map { ConversionCandidate(text: $1, consumedCount: 0, source: .postPrediction($0)) }
    }

    func reset() {}
    func apply(settings: ConversionSettings, userDictionary: [UserDictionaryEntry]) {}
    func close() {}
}

@MainActor
struct InputEngineTests {
    let document: BufferTextDocument
    let converter: MockConverter
    let engine: InputEngine

    init() {
        document = BufferTextDocument()
        converter = MockConverter()
        engine = InputEngine(document: document, converter: converter)
    }

    /// 既定のかなレイアウトの「あ」キーのタップ動作
    private var aKeyTap: KeyAction {
        DefaultLayouts.kana().keys.first { $0.actions.tap == .input("あ") }!.actions.tap
    }

    @Test func tappingAKeyThreeTimesInputsThreeAs() {
        // トグル入力は無効：「あ」を3回タップすると「う」ではなく「あああ」になる
        for _ in 0..<3 { engine.perform(aKeyTap) }
        #expect(engine.state.composingText == "あああ")
        engine.perform(.returnKey)
        #expect(document.fullText == "あああ")
        #expect(!engine.state.isComposing)
    }

    @Test func flickInputsDirectionalCharacter() {
        let ka = DefaultLayouts.kana().keys.first { $0.actions.tap == .input("か") }!
        engine.perform(ka.actions[.left])
        engine.perform(ka.actions[.up])
        engine.perform(ka.actions[.right])
        engine.perform(ka.actions[.down])
        #expect(engine.state.composingText == "きくけこ")
    }

    @Test func spaceConvertsAndReturnCommitsCandidate() {
        converter.dictionary["かんじ"] = [("漢字", nil), ("感じ", nil)]
        "かんじ".forEach { engine.perform(.input(String($0))) }
        engine.perform(.space)
        #expect(engine.state.selectedCandidateIndex == 0)
        #expect(document.markedText == "漢字")
        engine.perform(.space)
        #expect(document.markedText == "感じ")
        engine.perform(.returnKey)
        #expect(document.fullText == "感じ")
        #expect(converter.committed == ["感じ"])
    }

    @Test func partialClauseCommitKeepsRemainingReading() {
        converter.dictionary["きょうは"] = [("今日", 3)]
        "きょうは".forEach { engine.perform(.input(String($0))) }
        engine.selectCandidate(at: 0)
        #expect(document.committedBefore == "今日")
        #expect(engine.state.composingText == "は")
        #expect(document.markedText == "は")
    }

    @Test func literalKatakanaCandidateIsOffered() {
        "てすと".forEach { engine.perform(.input(String($0))) }
        #expect(engine.state.candidates.contains { $0.text == "テスト" })
        #expect(engine.state.candidates.contains { $0.text == "ﾃｽﾄ" })
    }

    @Test func dakutenCycleOnComposition() {
        engine.perform(.input("は"))
        engine.perform(.modifierCycle)
        #expect(engine.state.composingText == "ば")
        engine.perform(.modifierCycle)
        #expect(engine.state.composingText == "ぱ")
        engine.perform(.modifierCycle)
        #expect(engine.state.composingText == "は")
        engine.perform(.input("つ"))
        engine.perform(.smallKana)
        #expect(engine.state.composingText == "はっ")
    }

    @Test func deleteKeyEditsComposition() {
        "あいう".forEach { engine.perform(.input(String($0))) }
        engine.perform(.deleteBackward)
        #expect(engine.state.composingText == "あい")
        engine.perform(.deleteSentence)
        #expect(!engine.state.isComposing)
        #expect(document.fullText == "")
    }

    @Test func sentenceFlickDeleteAndUndo() {
        let document = BufferTextDocument(text: "今日は仕事です。明日は休みです。")
        let engine = InputEngine(document: document, converter: nil)
        engine.perform(.deleteSentence)
        #expect(document.fullText == "今日は仕事です。")
        engine.perform(.deleteSentence)
        #expect(document.fullText == "")
        engine.perform(.undoDelete)
        #expect(document.fullText == "今日は仕事です。")
        engine.perform(.undoDelete)
        #expect(document.fullText == "今日は仕事です。明日は休みです。")
    }

    @Test func undoDeleteDoesNotInsertAfterCursorMoved() {
        let document = BufferTextDocument(text: "abc。def。")
        let engine = InputEngine(document: document, converter: nil)
        engine.perform(.deleteSentence)
        #expect(document.fullText == "abc。")
        engine.perform(.cursorLeft)
        engine.perform(.undoDelete)
        #expect(document.fullText == "abc。")
    }

    @Test func excludingDelimiterKeepsPunctuationAtCursor() {
        let document = BufferTextDocument(text: "一文目。二文目。")
        let engine = InputEngine(document: document, converter: nil)
        var settings = DeleteSettings()
        settings.includeDelimiter = false
        engine.deleteSettings = settings
        engine.perform(.deleteSentence)
        #expect(document.fullText == "一文目。。")
        #expect(document.contextAfter == "")
        engine.perform(.undoDelete)
        #expect(document.fullText == "一文目。二文目。")
    }

    @Test func singleDeletesAreUndoneTogether() {
        let document = BufferTextDocument(text: "abcdef")
        let engine = InputEngine(document: document, converter: nil)
        engine.perform(.deleteBackward)
        engine.perform(.deleteBackward)
        engine.perform(.deleteBackward)
        #expect(document.fullText == "abc")
        engine.perform(.undoDelete)
        #expect(document.fullText == "abcdef")
    }

    @Test func undoConversionRestoresReading() {
        converter.dictionary["かんじ"] = [("漢字", nil)]
        "かんじ".forEach { engine.perform(.input(String($0))) }
        engine.perform(.space)
        engine.perform(.returnKey)
        #expect(document.fullText == "漢字")
        engine.perform(.undo)
        #expect(engine.state.composingText == "かんじ")
        #expect(document.fullText == "かんじ")
    }

    @Test func alphabetModeComposesAndTogglesCase() {
        engine.setMode(.alphabet)
        engine.perform(.input("a"))
        engine.perform(.toggleCase)
        #expect(document.fullText == "A")
        #expect(engine.state.isComposing)
        engine.perform(.returnKey)
        #expect(document.fullText == "A")
        #expect(!engine.state.isComposing)
    }

    @Test(arguments: [KeyboardMode.alphabet, .number])
    func alphanumericCandidatesIncludeFullWidthAndReplaceReading(mode: KeyboardMode) throws {
        engine.setMode(mode)
        let reading = mode == .alphabet ? "Abc123" : "123.45"
        let expected = mode == .alphabet ? "Ａｂｃ１２３" : "１２３．４５"
        converter.dictionary[reading] = [("予測候補", nil)]
        reading.forEach { engine.perform(.input(String($0))) }
        #expect(engine.state.composingText == reading)
        #expect(document.committedBefore.isEmpty)
        #expect(engine.state.candidates.prefix(2).map(\.text) == [reading, expected])
        #expect(engine.state.candidates.contains { $0.text == "予測候補" })
        let index = try #require(engine.state.candidates.firstIndex { $0.text == expected })
        engine.selectCandidate(at: index)
        #expect(document.fullText == expected)
        #expect(!engine.state.isComposing)
        engine.perform(.undo)
        #expect(engine.state.composingText == reading)
        engine.perform(.deleteBackward)
        #expect(engine.state.composingText == String(reading.dropLast()))
    }

    @Test(arguments: [KeyboardMode.alphabet, .number])
    func spaceIsCommittedWithReadingInOneHostUpdate(mode: KeyboardMode) {
        engine.setMode(mode)
        engine.perform(.input("abc123"))
        engine.perform(.cursorLeft)
        var updates: [String] = []
        document.onChange = { updates.append(document.fullText) }
        engine.perform(.space)
        #expect(!updates.isEmpty)
        #expect(updates.allSatisfy { $0 == "abc123 " })
        #expect(document.committedBefore == "abc123 ")
        engine.perform(.input("next"))
        #expect(document.fullText == "abc123 next")
    }

    @Test func fullWidthSpaceIsCommittedTogetherWithReading() {
        engine.perform(.input("あいう"))
        var updates: [String] = []
        document.onChange = { updates.append(document.fullText) }
        engine.perform(.fullWidthSpace)
        #expect(!updates.isEmpty)
        #expect(updates.allSatisfy { $0 == "あいう\u{3000}" })
        #expect(!engine.state.isComposing)
    }

    @Test func selectedPartialCandidateGetsSpaceAfterRemainingReading() {
        engine.setMode(.alphabet)
        converter.dictionary["abc"] = [("Ａ", 1)]
        engine.perform(.input("abc"))
        engine.perform(.convert)
        // 原文・全角候補に続く、文節候補まで送る。
        engine.perform(.convert)
        engine.perform(.convert)
        engine.perform(.space)
        #expect(document.fullText == "Ａbc ")
        #expect(!engine.state.isComposing)
    }

    @Test func alphabetSpaceLabelRemainsEnglish() {
        engine.setMode(.alphabet)
        #expect(engine.state.spaceLabel == "space")
        engine.perform(.input("hello"))
        #expect(engine.state.spaceLabel == "space")
        engine.perform(.space)
        #expect(engine.state.spaceLabel == "space")
    }

    @Test func spaceAfterEditingCompositionIsAppendedAtEnd() {
        engine.setMode(.alphabet)
        engine.perform(.input("hello"))
        engine.perform(.cursorLeft)
        engine.perform(.cursorLeft)
        engine.perform(.space)
        #expect(document.fullText == "hello ")
        #expect(!document.fullText.contains("\u{3000}"))
    }

    @Test func switchingKeyboardFinishesCompositionBeforeHostRequest() {
        engine.setMode(.alphabet)
        engine.perform(.input("hello"))
        var composingAtRequest: Bool?
        engine.onHostRequest = { _ in composingAtRequest = engine.state.isComposing }
        engine.perform(.nextKeyboard)
        #expect(composingAtRequest == false)
        #expect(document.committedBefore == "hello")
    }

    @Test func caseToggleDoesNotCrashForExpandingCharacter() {
        #expect(KanaTransform.toggleCase("ß") == nil)
        #expect(KanaTransform.toggleCase("a") == "A")
    }

    @Test func alphabetSpaceCommitsWordAndInsertsSpace() {
        engine.setMode(.alphabet)
        engine.perform(.input("hello"))
        engine.perform(.space)
        #expect(document.fullText == "hello ")
        #expect(!engine.state.isComposing)
        engine.perform(.input("world"))
        engine.setMode(.kana)
        #expect(document.committedBefore == "hello world")
        #expect(!engine.state.isComposing)
    }

    @Test func fullWidthCandidateWorksWithoutConverter() {
        let engine = InputEngine(document: document, converter: nil)
        engine.setMode(.number)
        engine.perform(.input("123"))
        #expect(engine.state.candidates.map(\.text) == ["123", "１２３"])
        engine.selectCandidate(at: 1)
        #expect(document.fullText == "１２３")
    }

    @Test func switchingModeCommitsComposition() {
        engine.perform(.input("あ"))
        engine.setMode(.number)
        engine.perform(.input("1"))
        #expect(document.fullText == "あ1")
    }

    @Test func spaceIsHalfWidthAndFullWidthSpaceIsFullWidth() {
        engine.perform(.space)
        engine.perform(.fullWidthSpace)
        engine.setMode(.alphabet)
        engine.perform(.space)
        engine.perform(.fullWidthSpace)
        #expect(document.fullText == " \u{3000} \u{3000}")
    }

    @Test func fullWidthSpaceCommitsComposition() {
        engine.perform(.input("あ"))
        engine.perform(.fullWidthSpace)
        #expect(document.fullText == "あ\u{3000}")
        #expect(!engine.state.isComposing)
    }

    @Test func spaceKeyLeftFlickIsFullWidthSpace() {
        let spaceKey = DefaultLayouts.kana().keys.first { $0.actions.tap == .space }
        #expect(spaceKey?.actions.left == .fullWidthSpace)
    }

    @Test func cursorMovementDoesNotSplitEmoji() {
        let document = BufferTextDocument(text: "a👍🏽")
        let engine = InputEngine(document: document, converter: nil)
        engine.perform(.cursorLeft)
        #expect(document.contextBefore == "a")
        #expect(document.contextAfter == "👍🏽")
    }

    @Test func postCompositionPredictionsAreShownAndInserted() {
        converter.dictionary["あり"] = [("蟻", nil)]
        converter.postPredictions = ["がとう"]
        engine.perform(.input("あ"))
        engine.perform(.input("り"))
        engine.selectCandidate(at: 0)
        #expect(engine.state.candidatesArePredictions)
        engine.selectCandidate(at: 0)
        #expect(document.fullText == "蟻がとう")
    }

    @Test func labelsReflectComposingState() {
        #expect(engine.state.spaceLabel == "空白")
        #expect(engine.state.returnLabel == "改行")
        engine.perform(.input("あ"))
        #expect(engine.state.returnLabel == "確定")
        document.returnKeyType = .search
        engine.perform(.returnKey)
        #expect(engine.state.returnLabel == "検索")
    }

    @Test func hostRequestsAreForwarded() {
        var requests: [HostRequest] = []
        engine.onHostRequest = { requests.append($0) }
        engine.perform(.nextProfile)
        engine.perform(.setAlignment(.left))
        engine.perform(.nextKeyboard)
        #expect(requests == [.nextProfile, .setAlignment(.left), .nextKeyboard])
    }
}
