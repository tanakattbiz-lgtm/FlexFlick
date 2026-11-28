import Foundation
import KanaKanjiConverterModuleWithDefaultDictionary

/// 変換候補
public struct ConversionCandidate: Equatable, Sendable {
    public enum Source: Equatable, Sendable {
        /// 変換エンジンの候補（キャッシュ内の番号）
        case engine(Int)
        /// 確定後の予測候補
        case postPrediction(Int)
        /// ひらがな・カタカナなどの補助候補
        case literal
    }

    public var text: String
    /// 未確定文字列のうち、この候補で確定する文字数（文節変換）
    public var consumedCount: Int
    public var source: Source

    public init(text: String, consumedCount: Int, source: Source) {
        self.text = text
        self.consumedCount = consumedCount
        self.source = source
    }
}

/// かな漢字変換の抽象化（テストではモックに差し替える）
@MainActor
public protocol JapaneseConverting: AnyObject {
    func candidates(for reading: String, limit: Int) -> [ConversionCandidate]
    /// 候補の確定を通知する（学習）
    func didCommit(_ candidate: ConversionCandidate)
    /// 直前に確定した語に続く予測候補
    func postCompositionPredictions(limit: Int) -> [ConversionCandidate]
    func reset()
    func apply(settings: ConversionSettings, userDictionary: [UserDictionaryEntry])
    /// キーボードが閉じられるとき（学習データを保存する）
    func close()
}

/// azooKey（AzooKeyKanaKanjiConverter, MIT License）による端末内変換
@MainActor
public final class AzooKeyConverter: JapaneseConverting {
    private lazy var converter = KanaKanjiConverter()
    private var settings = ConversionSettings()
    private var lastCandidates: [Candidate] = []
    private var lastPostPredictions: [PostCompositionPredictionCandidate] = []
    private var lastCommitted: Candidate?
    private var appliedResetToken: Int?
    /// 変換中の候補に混ぜる絵文字（初回に必要になったときに読み込む）
    private lazy var emojiDictionary = EmojiDictionary.bundled()
    private let memoryDirectory: URL
    private let sharedDirectory: URL

    public init(memoryDirectory: URL = SharedContainer.learningDirectory()) {
        self.memoryDirectory = memoryDirectory
        self.sharedDirectory = memoryDirectory
    }

    private func options(resetMemory: Bool = false) -> ConvertRequestOptions {
        .withDefaultDictionary(
            N_best: 10,
            needTypoCorrection: settings.typoCorrection,
            requireJapanesePrediction: settings.predictionEnabled,
            requireEnglishPrediction: settings.predictionEnabled,
            keyboardLanguage: .ja_JP,
            learningType: settings.learningEnabled ? .inputAndOutput : .nothing,
            shouldResetMemory: resetMemory,
            memoryDirectoryURL: memoryDirectory,
            sharedContainerURL: sharedDirectory,
            textReplacer: settings.emojiCandidates ? .withDefaultEmojiDictionary() : .empty,
            metadata: .init(versionString: "FlexFlick")
        )
    }

    public func apply(settings: ConversionSettings, userDictionary: [UserDictionaryEntry]) {
        self.settings = settings
        // ユーザー辞書は動的辞書として登録する（読みはカタカナで指定する）
        let entries = userDictionary.filter(\.isValid).map { entry in
            DicdataElement(
                word: entry.word,
                ruby: KanaTransform.katakana(entry.reading),
                cid: CIDData.固有名詞.cid,
                mid: MIDData.一般.mid,
                value: -5
            )
        }
        converter.sendToDicdataStore(.importDynamicUserDict(entries))
        if appliedResetToken != settings.learningResetToken {
            if appliedResetToken != nil {
                // 学習データのリセット要求
                converter.sendToDicdataStore(.setRequestOptions(options(resetMemory: true)))
            }
            appliedResetToken = settings.learningResetToken
        }
    }

    public func candidates(for reading: String, limit: Int) -> [ConversionCandidate] {
        guard !reading.isEmpty else {
            lastCandidates = []
            return []
        }
        var composing = ComposingText()
        composing.insertAtCursorPosition(reading, inputStyle: .direct)
        let result = converter.requestCandidates(composing, options: options())
        // 文全体の候補の後に、最初の文節の候補を並べる
        var merged: [Candidate] = []
        var seen = Set<String>()
        for candidate in result.mainResults + result.firstClauseResults where !seen.contains(candidate.text) {
            seen.insert(candidate.text)
            merged.append(candidate)
            if merged.count >= limit { break }
        }
        lastCandidates = merged
        let total = reading.count
        var results = merged.enumerated().map { index, candidate in
            ConversionCandidate(
                text: candidate.text,
                consumedCount: Self.consumedCount(of: candidate, reading: reading, total: total),
                source: .engine(index)
            )
        }
        if settings.emojiCandidates {
            // 上位の変換候補を押し下げすぎないよう、2番目の候補の後ろに読み全体を置き換える絵文字を入れる
            let words = merged.prefix(3).map(\.text)
            let emojis = emojiDictionary.emojis(reading: reading, words: words, limit: 4)
                .filter { emoji in !results.contains { $0.text == emoji } }
                .map { ConversionCandidate(text: $0, consumedCount: total, source: .literal) }
            results.insert(contentsOf: emojis, at: min(2, results.count))
        }
        return results
    }

    private static func consumedCount(of candidate: Candidate, reading: String, total: Int) -> Int {
        var composing = ComposingText()
        composing.insertAtCursorPosition(reading, inputStyle: .direct)
        composing.prefixComplete(composingCount: candidate.composingCount)
        let consumed = total - composing.convertTarget.count
        return min(max(1, consumed), total)
    }

    public func didCommit(_ candidate: ConversionCandidate) {
        switch candidate.source {
        case .engine(let index):
            guard lastCandidates.indices.contains(index) else { return }
            let selected = lastCandidates[index]
            if settings.learningEnabled {
                converter.updateLearningData(selected)
            }
            converter.setCompletedData(selected)
            lastCommitted = selected
        case .postPrediction(let index):
            guard let left = lastCommitted, lastPostPredictions.indices.contains(index) else { return }
            if settings.learningEnabled {
                converter.updateLearningData(left, with: lastPostPredictions[index])
            }
            lastCommitted = nil
        case .literal:
            lastCommitted = nil
        }
        converter.stopComposition()
    }

    public func postCompositionPredictions(limit: Int) -> [ConversionCandidate] {
        guard settings.postCompositionPrediction, let left = lastCommitted else { return [] }
        let predictions = converter.requestPostCompositionPredictionCandidates(leftSideCandidate: left, options: options())
        lastPostPredictions = Array(predictions.prefix(limit))
        return lastPostPredictions.enumerated().map { index, prediction in
            ConversionCandidate(text: prediction.text, consumedCount: 0, source: .postPrediction(index))
        }
    }

    public func reset() {
        lastCandidates = []
        converter.stopComposition()
    }

    public func close() {
        reset()
        lastCommitted = nil
        converter.sendToDicdataStore(.closeKeyboard)
    }
}
