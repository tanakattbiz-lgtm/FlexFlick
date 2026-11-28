import Foundation
import Testing
@testable import FlexFlickCore

struct AlphabetLayoutTests {
    @Test func qwertyHasAllLettersAndRequiredKeys() {
        let layout = DefaultLayouts.qwerty()
        #expect(layout.containsRequiredActions(for: .alphabet))
        let letters = Set(layout.keys.compactMap { key -> String? in
            if case .input(let text) = key.actions.tap { return text }
            return nil
        })
        #expect(letters == Set("abcdefghijklmnopqrstuvwxyz".map(String.init)))
        // どのキーもグリッドからはみ出さない
        for key in layout.keys {
            #expect(key.x + key.width <= layout.columns)
            #expect(key.y + key.height <= layout.rows)
        }
    }

    @Test func styleSwitchesAlphabetLayoutAndKeepsBoth() {
        var set = KeyLayoutSet.standard()
        #expect(set.alphabetStyle == .flick)
        #expect(set[.alphabet].columns == 5)
        set.alphabetStyle = .qwerty
        #expect(set[.alphabet].columns == 10)
        // PC配列を編集してもフリック配列はそのまま
        var qwerty = set[.alphabet]
        qwerty.horizontalSpacing = 2
        set[.alphabet] = qwerty
        #expect(set.qwerty.horizontalSpacing == 2)
        #expect(set.alphabet == DefaultLayouts.alphabet().withSameIDs(as: set.alphabet))
        set.alphabetStyle = .flick
        #expect(set[.alphabet].columns == 5)
        #expect(set.defaultLayout(for: .alphabet).columns == 5)
        set.alphabetStyle = .qwerty
        #expect(set.defaultLayout(for: .alphabet).columns == 10)
    }

    @Test func styleIsSavedPerStateAndOldSettingsDefaultToFlick() throws {
        var settings = AppSettings()
        var profile = settings.profiles[0]
        var configuration = profile.configuration(for: .openLandscape)
        configuration.layouts.alphabetStyle = .qwerty
        profile.setConfiguration(configuration, for: .openLandscape)
        settings.updateProfile(profile)

        let decoded = try #require(SettingsCodec.decode(try SettingsCodec.encode(settings)))
        #expect(decoded.profiles[0].configuration(for: .openLandscape).layouts.alphabetStyle == .qwerty)
        #expect(decoded.profiles[0].configuration(for: .closedPortrait).layouts.alphabetStyle == .flick)

        let old = try JSONDecoder().decode(KeyLayoutSet.self, from: Data("{}".utf8))
        #expect(old.alphabetStyle == .flick)
        #expect(old.qwerty.columns == 10)
    }
}

@MainActor
struct ShiftKeyTests {
    private func makeEngine() -> (BufferTextDocument, InputEngine) {
        let document = BufferTextDocument()
        let engine = InputEngine(document: document, converter: nil)
        engine.setMode(.alphabet)
        return (document, engine)
    }

    @Test func shiftUppercasesOnlyNextLetter() {
        let (document, engine) = makeEngine()
        engine.perform(.shift)
        #expect(engine.state.isUppercaseNext)
        engine.perform(.input("h"))
        engine.perform(.input("i"))
        #expect(document.fullText == "Hi")
        #expect(!engine.state.isUppercaseNext)
    }

    @Test func doubleShiftLocksCapsUntilPressedAgain() {
        let (document, engine) = makeEngine()
        engine.perform(.shift)
        engine.perform(.shift)
        #expect(engine.state.isCapsLock)
        engine.perform(.input("o"))
        engine.perform(.input("k"))
        engine.perform(.shift)
        engine.perform(.input("y"))
        #expect(document.fullText == "OKy")
        #expect(!engine.state.isCapsLock)
    }

    @Test func shiftDoesNotChangeSymbolsAndIsResetByModeChange() {
        let (document, engine) = makeEngine()
        engine.perform(.shift)
        engine.perform(.input("1"))
        #expect(engine.state.isUppercaseNext)
        engine.setMode(.number)
        engine.setMode(.alphabet)
        #expect(!engine.state.isUppercaseNext)
        engine.perform(.input("a"))
        #expect(document.fullText == "1a")
    }
}

private extension KeyLayout {
    /// 比較のためにキーの ID だけ揃える（標準レイアウトは呼ぶたびに新しい ID になる）
    func withSameIDs(as other: KeyLayout) -> KeyLayout {
        var copy = self
        for index in copy.keys.indices where other.keys.indices.contains(index) {
            copy.keys[index].id = other.keys[index].id
        }
        return copy
    }
}

struct ModeColumnTests {
    private func leftColumn(_ layout: KeyLayout) -> [KeyAction] {
        layout.keys.filter { $0.x == 0 }.sorted { $0.y < $1.y }.map(\.actions.tap)
    }

    @Test func leftColumnIsNumberAlphabetKanaGlobeInEveryFlickLayout() {
        let expected: [KeyAction] = [.switchMode(.number), .switchMode(.alphabet), .switchMode(.kana), .globeOrEmoji]
        #expect(leftColumn(DefaultLayouts.kana()) == expected)
        #expect(leftColumn(DefaultLayouts.alphabet()) == expected)
        #expect(leftColumn(DefaultLayouts.number()) == expected)
        let labels = DefaultLayouts.kana().keys.filter { $0.x == 0 }.sorted { $0.y < $1.y }.map(\.label)
        #expect(labels == ["123", "ABC", "あいう", nil])
    }

    @Test func legacyLeftColumnIsMigratedButCustomizedIsKept() throws {
        func legacy(_ layout: KeyLayout) -> KeyLayout {
            var layout = layout
            let old: [KeyActions] = [
                KeyActions(tap: .cursorRight, left: .cursorLeft, right: .cursorRight),
                KeyActions(tap: .undo, left: .undoDelete),
                KeyActions(tap: .switchMode(.alphabet), up: .switchMode(.number)),
                KeyActions(tap: .globeOrEmoji, up: .quickMenu, longPress: .nextKeyboard),
            ]
            for index in layout.keys.indices where layout.keys[index].x == 0 {
                layout.keys[index].actions = old[Int(layout.keys[index].y)]
                layout.keys[index].label = nil
            }
            return layout
        }
        var settings = AppSettings()
        var profile = settings.profiles[0]
        var untouched = profile.configuration(for: .closedPortrait)
        untouched.layouts.kana = legacy(untouched.layouts.kana)
        profile.setConfiguration(untouched, for: .closedPortrait)
        var customized = profile.configuration(for: .openPortrait)
        customized.layouts.kana = legacy(customized.layouts.kana)
        // ユーザーが ↺ キーを別の機能に変えていた
        let undoIndex = try #require(customized.layouts.kana.keys.firstIndex { $0.actions.tap == .undo })
        customized.layouts.kana.keys[undoIndex].actions.tap = .deleteWord
        profile.setConfiguration(customized, for: .openPortrait)
        settings.updateProfile(profile)
        settings.schemaVersion = 3

        let decoded = try #require(SettingsCodec.decode(try SettingsCodec.encode(settings)))
        let migrated = decoded.profiles[0].configuration(for: .closedPortrait).layouts.kana
        #expect(leftColumn(migrated) == [.switchMode(.number), .switchMode(.alphabet), .switchMode(.kana), .globeOrEmoji])
        let kept = decoded.profiles[0].configuration(for: .openPortrait).layouts.kana
        #expect(leftColumn(kept).first == .cursorRight)
    }
}
