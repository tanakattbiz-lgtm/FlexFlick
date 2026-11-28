import Foundation
import Testing
@testable import FlexFlickCore

struct DeleteCalculatorTests {
    let settings = DeleteSettings()

    private func apply(_ text: String, _ unit: DeleteUnit, settings: DeleteSettings? = nil) -> String {
        let plan = DeleteCalculator.plan(before: text, unit: unit, settings: settings ?? self.settings)
        let removed = plan.deletedText.count + plan.preservedSuffix.count
        return String(text.dropLast(removed)) + plan.preservedSuffix
    }

    @Test func sentenceDeletionMatchesSpecificationExample() {
        let first = apply("今日は仕事です。明日は休みです。", .sentence)
        #expect(first == "今日は仕事です。")
        let second = apply(first, .sentence)
        #expect(second == "")
    }

    @Test func sentenceDeletionWithoutTrailingDelimiter() {
        #expect(apply("こんにちは、世界", .sentence) == "こんにちは、")
    }

    @Test func consecutiveTrailingDelimitersAreRemovedTogether() {
        #expect(apply("本当？！それは！？", .sentence) == "本当？！")
    }

    @Test func newlineIsDelimiterByDefault() {
        #expect(apply("一行目\n二行目", .sentence) == "一行目\n")
        #expect(apply("一行目\n", .sentence) == "")
    }

    @Test func customDelimiters() {
        var custom = settings
        custom.delimiters = ["/"]
        #expect(apply("a/b。c", .sentence, settings: custom) == "a/")
    }

    @Test func excludingDelimiterKeepsTrailingPunctuation() {
        var custom = settings
        custom.includeDelimiter = false
        let plan = DeleteCalculator.plan(before: "今日は仕事です。明日は休みです。", unit: .sentence, settings: custom)
        #expect(plan.deletedText == "明日は休みです")
        #expect(plan.preservedSuffix == "。")
        #expect(apply("今日は仕事です。明日は休みです。", .sentence, settings: custom) == "今日は仕事です。。")
    }

    @Test func excludingDelimiterStillProgressesWhenOnlyDelimiters() {
        var custom = settings
        custom.includeDelimiter = false
        #expect(apply("。。", .sentence, settings: custom) == "")
    }

    @Test func lineDeletion() {
        #expect(apply("abc。def\nghi。jkl", .line) == "abc。def\n")
        #expect(apply("only", .line) == "")
    }

    @Test func wordDeletion() {
        #expect(apply("hello big world", .word) == "hello big ")
        #expect(apply("全角　スペース", .word) == "全角　")
    }

    @Test func countDeletionNeverExceedsAvailableContext() {
        #expect(DeleteCalculator.charactersToDelete(before: "abc", unit: .count(10), settings: settings) == 3)
        #expect(DeleteCalculator.charactersToDelete(before: "abcdef", unit: .count(2), settings: settings) == 2)
    }

    @Test func emptyContextDeletesNothing() {
        #expect(DeleteCalculator.charactersToDelete(before: "", unit: .sentence, settings: settings) == 0)
        #expect(DeleteCalculator.plan(before: "", unit: .character, settings: settings).isEmpty)
    }

    @Test func emojiAndCombinedCharactersAreNotSplit() {
        let family = "👨‍👩‍👧‍👦"
        #expect(DeleteCalculator.charactersToDelete(before: "a" + family, unit: .character, settings: settings) == 1)
        #expect(DeleteCalculator.plan(before: "a" + family, unit: .character, settings: settings).deletedText == family)
        #expect(apply("文です。🇯🇵🎌", .sentence) == "文です。")
    }
}

struct DeleteUndoBufferTests {
    @Test func undoRestoresOnlyWhenContextMatches() {
        var buffer = DeleteUndoBuffer()
        let id = UUID()
        let plan = DeletePlan(preservedSuffix: "", deletedText: "明日は休みです。")
        buffer.record(plan: plan, contextBeforeDeletion: "今日は仕事です。明日は休みです。", contextAfter: "", documentID: id, coalesce: false)
        #expect(buffer.popIfMatching(contextBefore: "今日は仕事です。", contextAfter: "", documentID: id)?.deletedText == "明日は休みです。")
        #expect(!buffer.canUndo)
    }

    @Test func undoIsDiscardedWhenCursorMoved() {
        var buffer = DeleteUndoBuffer()
        let id = UUID()
        buffer.record(plan: DeletePlan(preservedSuffix: "", deletedText: "abc"), contextBeforeDeletion: "xyzabc", contextAfter: "", documentID: id, coalesce: false)
        // カーソル位置が変わった（前の文脈が違う）
        #expect(buffer.popIfMatching(contextBefore: "xy", contextAfter: "z", documentID: id) == nil)
        #expect(!buffer.canUndo)
    }

    @Test func undoIsDiscardedInAnotherTextField() {
        var buffer = DeleteUndoBuffer()
        buffer.record(plan: DeletePlan(preservedSuffix: "", deletedText: "abc"), contextBeforeDeletion: "abc", contextAfter: "", documentID: UUID(), coalesce: false)
        #expect(buffer.popIfMatching(contextBefore: "", contextAfter: "", documentID: UUID()) == nil)
    }

    @Test func consecutiveSingleDeletesAreCoalesced() {
        var buffer = DeleteUndoBuffer()
        let id = UUID()
        buffer.record(plan: DeletePlan(preservedSuffix: "", deletedText: "c"), contextBeforeDeletion: "abc", contextAfter: "", documentID: id, coalesce: false)
        buffer.record(plan: DeletePlan(preservedSuffix: "", deletedText: "b"), contextBeforeDeletion: "ab", contextAfter: "", documentID: id, coalesce: true)
        #expect(buffer.entries.count == 1)
        #expect(buffer.popIfMatching(contextBefore: "a", contextAfter: "", documentID: id)?.deletedText == "bc")
    }
}
