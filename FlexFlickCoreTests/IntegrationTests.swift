import Foundation
import Testing
import UIKit
@testable import FlexFlickCore

@MainActor
struct KeyboardControllerTests {
    @Test func missingRequiredKeysFallBackToStandardLayout() {
        var settings = AppSettings()
        var profile = settings.activeProfile
        for state in DeviceState.allCases {
            var configuration = profile.configuration(for: state)
            configuration.layouts.kana.keys.removeAll { $0.actions.tap == .returnKey }
            profile.setConfiguration(configuration, for: state)
        }
        settings.updateProfile(profile)
        let controller = KeyboardController(document: BufferTextDocument(), converter: nil, settings: settings)
        controller.view.frame = CGRect(x: 0, y: 0, width: 402, height: 300)
        controller.view.layoutIfNeeded()
        #expect(controller.view.isUsingFallbackLayout)
        #expect(controller.view.currentLayout.containsRequiredActions(for: .kana))
    }

    @Test func stateChangeKeepsComposition() {
        let document = BufferTextDocument()
        let controller = KeyboardController(document: document, converter: nil, settings: AppSettings())
        controller.forcedState = .closedPortrait
        controller.engine.perform(.input("あ"))
        controller.forcedState = .openLandscape
        #expect(controller.currentState == .openLandscape)
        #expect(controller.engine.state.composingText == "あ")
    }

    @Test func sideSwitchFlipsAlignmentAndReportsSettings() {
        var changed: AppSettings?
        let controller = KeyboardController(document: BufferTextDocument(), converter: nil, settings: AppSettings())
        controller.forcedState = .closedPortrait
        controller.onSettingsChanged = { changed = $0 }
        #expect(controller.currentConfiguration.frame.alignment == .right)
        controller.engine.perform(.cycleAlignment)
        #expect(controller.currentConfiguration.frame.alignment == .left)
        #expect(changed?.activeProfile.configuration(for: .closedPortrait).frame.alignment == .left)
    }

    @Test func nextProfileLocksSelection() {
        let controller = KeyboardController(document: BufferTextDocument(), converter: nil, settings: AppSettings())
        let first = controller.currentProfile.id
        controller.engine.perform(.nextProfile)
        #expect(controller.currentProfile.id != first)
        #expect(controller.settings.profileLocked)
    }

    @Test func preferredHeightFollowsFrame() {
        var settings = AppSettings()
        var profile = settings.activeProfile
        var configuration = profile.configuration(for: .closedPortrait)
        configuration.frame.height = 300
        configuration.frame.marginBottom = 10
        profile.setConfiguration(configuration, for: .closedPortrait)
        settings.updateProfile(profile)
        let controller = KeyboardController(document: BufferTextDocument(), converter: nil, settings: settings)
        controller.forcedState = .closedPortrait
        #expect(controller.preferredHeight(forWidth: 402) == 310)
    }
}

/// azooKey による実際のかな漢字変換（端末内・オフライン）
@MainActor
struct AzooKeyConverterTests {
    @Test func convertsKanaToKanji() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("azooKeyTest-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let converter = AzooKeyConverter(memoryDirectory: directory)
        converter.apply(settings: ConversionSettings(), userDictionary: [UserDictionaryEntry(reading: "ふれっくすふりっく", word: "FlexFlick")])
        let candidates = converter.candidates(for: "かんじ", limit: 20)
        #expect(candidates.contains { $0.text == "漢字" })
        let user = converter.candidates(for: "ふれっくすふりっく", limit: 20)
        #expect(user.contains { $0.text == "FlexFlick" })
    }

    @Test func emojiIsSuggestedWhileComposing() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("azooKeyTest-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let converter = AzooKeyConverter(memoryDirectory: directory)
        converter.apply(settings: ConversionSettings(), userDictionary: [])
        let candidates = converter.candidates(for: "ごめん", limit: 20)
        // 辞書に「ごめん」はなく「ごめんなさい」だけがあるので、前方一致で見つかる
        #expect(candidates.contains { $0.text.unicodeScalars.first == "🙇" })
        // 先頭は通常の変換候補のまま
        #expect(candidates.first?.text.unicodeScalars.first?.properties.isEmojiPresentation == false)

        var off = ConversionSettings()
        off.emojiCandidates = false
        converter.apply(settings: off, userDictionary: [])
        #expect(!converter.candidates(for: "ごめん", limit: 20).contains { $0.text.unicodeScalars.first == "🙇" })
    }
}

struct EmojiDictionaryTests {
    private let dictionary = EmojiDictionary(text: """
    🙏\u{FE0F}\tありがとう,おねがい,ごめんなさい,合掌\t🙏🏻,🙏🏼
    🙇\u{FE0F}\tおじぎ,ごめんなさい,謝罪\t🙇🏻
    🙇‍♂️\u{FE0F}\tおじぎ,ごめんなさい\t
    😀\u{FE0F}\tえがお,にっこり\t
    """)

    @Test func prefixMatchFindsLongerReading() {
        #expect(dictionary.emojis(reading: "ごめん", limit: 4) == ["🙏\u{FE0F}", "🙇\u{FE0F}", "🙇‍♂️"])
    }

    @Test func exactMatchOfWordIsIncluded() {
        #expect(dictionary.emojis(reading: "しゃざい", words: ["謝罪"], limit: 4) == ["🙇\u{FE0F}"])
    }

    @Test func singleCharacterReadingDoesNotUsePrefix() {
        #expect(dictionary.emojis(reading: "え", limit: 4).isEmpty)
        #expect(dictionary.emojis(reading: "えが", limit: 4) == ["😀\u{FE0F}"])
    }

    @Test func limitIsRespected() {
        #expect(dictionary.emojis(reading: "ごめん", limit: 1).count == 1)
    }

    @Test func duplicatedVariationSelectorIsCollapsed() {
        #expect(EmojiDictionary.normalize("🙇‍♂️\u{FE0F}") == "🙇‍♂️")
        #expect(EmojiDictionary.normalize("❤\u{FE0F}") == "❤\u{FE0F}")
    }
}
