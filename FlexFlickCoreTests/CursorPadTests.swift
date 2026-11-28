import CoreGraphics
import Foundation
import Testing
@testable import FlexFlickCore

struct CursorPadTrackerTests {
    /// 一定の速さで横に動かし、合計の移動文字数を返す
    private func swipe(_ settings: CursorPadSettings, dx: CGFloat, steps: Int, duration: TimeInterval) -> CursorPadTracker.Movement {
        var tracker = CursorPadTracker(settings: settings, start: .zero, time: 0)
        var total = CursorPadTracker.Movement.zero
        // 遊びの距離を超えて動き始める
        _ = tracker.move(to: CGPoint(x: settings.startThreshold * (dx < 0 ? -1 : 1), y: 0), time: 0.01)
        let origin = CGFloat(settings.startThreshold) * (dx < 0 ? -1 : 1)
        for i in 1...steps {
            let point = CGPoint(x: origin + dx * CGFloat(i) / CGFloat(steps), y: 0)
            let movement = tracker.move(to: point, time: 0.01 + duration * Double(i) / Double(steps))
            total.characters += movement.characters
            total.lines += movement.lines
        }
        return total
    }

    @Test func smallMovementWithinThresholdDoesNotMove() {
        var tracker = CursorPadTracker(settings: CursorPadSettings(), start: .zero, time: 0)
        #expect(tracker.move(to: CGPoint(x: 5, y: 0), time: 0.1).isZero)
        #expect(!tracker.isActive)
    }

    @Test func slowSwipeMovesOneCharacterPerStep() {
        let settings = CursorPadSettings()
        // 60pt をゆっくり（約 60pt/秒）動かすと加速せず 60 / 12 = 5 文字
        let movement = swipe(settings, dx: 60, steps: 30, duration: 1)
        #expect(movement.characters == 5)
        #expect(movement.lines == 0)
    }

    @Test func fastSwipeAcceleratesAndLeftIsNegative() {
        let settings = CursorPadSettings()
        let slow = swipe(settings, dx: -60, steps: 30, duration: 1)
        let fast = swipe(settings, dx: -60, steps: 6, duration: 0.06)
        #expect(slow.characters == -5)
        #expect(fast.characters < slow.characters)
    }

    @Test func accelerationCanBeDisabled() {
        var settings = CursorPadSettings()
        settings.accelerationEnabled = false
        #expect(swipe(settings, dx: 60, steps: 6, duration: 0.06).characters == 5)
    }

    @Test func speedChangesCharactersPerDistance() {
        var settings = CursorPadSettings()
        settings.speed = 2
        #expect(swipe(settings, dx: 60, steps: 30, duration: 1).characters == 10)
    }

    @Test func verticalSwipeMovesLinesOnlyWhenEnabled() {
        var settings = CursorPadSettings()
        var tracker = CursorPadTracker(settings: settings, start: .zero, time: 0)
        _ = tracker.move(to: CGPoint(x: 0, y: 10), time: 0.05)
        let down = tracker.move(to: CGPoint(x: 0, y: 10 + settings.lineStepDistance), time: 0.3)
        #expect(down == CursorPadTracker.Movement(characters: 0, lines: 1))

        settings.verticalEnabled = false
        tracker = CursorPadTracker(settings: settings, start: .zero, time: 0)
        _ = tracker.move(to: CGPoint(x: 0, y: 10), time: 0.05)
        #expect(tracker.move(to: CGPoint(x: 0, y: 80), time: 0.3).lines == 0)
    }
}

struct CursorPadGeometryTests {
    @Test func padIsCutFromKeyArea() throws {
        let frame = KeyboardFrame()
        let without = LayoutEngine.geometry(for: frame, containerWidth: 400)
        var pad = CursorPadSettings()
        pad.position = .bottom
        let bottom = LayoutEngine.geometry(for: frame, cursorPad: pad, containerWidth: 400)
        let padRect = try #require(bottom.cursorPadRect)
        #expect(padRect.height == 28)
        #expect(padRect.maxY == without.keysRect.maxY)
        #expect(bottom.keysRect.maxY <= padRect.minY)
        #expect(bottom.containerSize == without.containerSize)

        pad.position = .left
        let left = LayoutEngine.geometry(for: frame, cursorPad: pad, containerWidth: 400)
        let leftRect = try #require(left.cursorPadRect)
        #expect(leftRect.minX == without.keysRect.minX)
        #expect(left.keysRect.minX >= leftRect.maxX)
    }

    @Test func disabledPadKeepsKeyArea() {
        var pad = CursorPadSettings()
        pad.enabled = false
        let geometry = LayoutEngine.geometry(for: KeyboardFrame(), cursorPad: pad, containerWidth: 400)
        #expect(geometry.cursorPadRect == nil)
        #expect(geometry.keysRect == LayoutEngine.geometry(for: KeyboardFrame(), containerWidth: 400).keysRect)
    }

    @Test func padSizeIsLimitedToKeepKeysUsable() throws {
        var frame = KeyboardFrame()
        frame.height = 140
        var pad = CursorPadSettings()
        pad.position = .bottom
        pad.size = 80
        let geometry = LayoutEngine.geometry(for: frame, cursorPad: pad, containerWidth: 400)
        let padRect = try #require(geometry.cursorPadRect)
        #expect(padRect.height < geometry.keysRect.height)
    }

    @Test func toolbarPadIsDefaultAndKeepsKeyArea() {
        let pad = CursorPadSettings()
        #expect(pad.enabled && pad.position == .toolbar)
        let geometry = LayoutEngine.geometry(for: KeyboardFrame(), cursorPad: pad, containerWidth: 400)
        #expect(geometry.cursorPadRect == nil)
        #expect(geometry.keysRect == LayoutEngine.geometry(for: KeyboardFrame(), containerWidth: 400).keysRect)
    }

    @Test func migrationMovesUntouchedBottomPadToToolbar() throws {
        var settings = AppSettings()
        var profile = settings.profiles[0]
        var untouched = profile.configuration(for: .closedPortrait)
        untouched.cursorPad.position = .bottom
        profile.setConfiguration(untouched, for: .closedPortrait)
        var customized = profile.configuration(for: .openPortrait)
        customized.cursorPad.position = .bottom
        customized.cursorPad.size = 40
        profile.setConfiguration(customized, for: .openPortrait)
        settings.updateProfile(profile)
        settings.schemaVersion = 2

        let decoded = try #require(SettingsCodec.decode(try SettingsCodec.encode(settings)))
        #expect(decoded.profiles[0].configuration(for: .closedPortrait).cursorPad.position == .toolbar)
        #expect(decoded.profiles[0].configuration(for: .openPortrait).cursorPad.position == .bottom)
    }

    @Test func settingsAreIndependentPerState() throws {
        var settings = AppSettings()
        var profile = settings.profiles[0]
        var configuration = profile.configuration(for: .openLandscape)
        configuration.cursorPad.position = .left
        configuration.cursorPad.enabled = false
        profile.setConfiguration(configuration, for: .openLandscape)
        settings.updateProfile(profile)

        let decoded = try #require(SettingsCodec.decode(try SettingsCodec.encode(settings)))
        #expect(decoded.profiles[0].configuration(for: .openLandscape).cursorPad.position == .left)
        #expect(!decoded.profiles[0].configuration(for: .openLandscape).cursorPad.enabled)
        #expect(decoded.profiles[0].configuration(for: .closedPortrait).cursorPad.enabled)
    }
}

@MainActor
struct CursorMovementTests {
    @Test func movesByMultipleCharactersWithoutSplittingEmoji() {
        let document = BufferTextDocument(text: "ab👍🏽cd")
        let engine = InputEngine(document: document, converter: nil)
        engine.moveCursor(by: -3)
        #expect(document.contextBefore == "ab")
        #expect(document.contextAfter == "👍🏽cd")
        engine.moveCursor(by: 2)
        #expect(document.contextBefore == "ab👍🏽c")
    }

    @Test func movingPastTheStartStops() {
        let document = BufferTextDocument(text: "abc")
        let engine = InputEngine(document: document, converter: nil)
        engine.moveCursor(by: -10)
        #expect(document.contextBefore == "")
        #expect(document.contextAfter == "abc")
    }

    @Test func movesWithinCompositionWhileComposing() {
        let document = BufferTextDocument()
        let engine = InputEngine(document: document, converter: nil)
        engine.perform(.input("あ"))
        engine.perform(.input("い"))
        engine.perform(.input("う"))
        engine.moveCursor(by: -2)
        #expect(engine.state.isComposing)
        engine.perform(.input("か"))
        #expect(engine.state.composingText == "あかいう")
    }

    @Test func movesUpAndDownKeepingColumn() {
        let document = BufferTextDocument(text: "abcd\nef\nghij", after: "")
        let engine = InputEngine(document: document, converter: nil)
        // 3行目の末尾（4列目）から上へ：2行目は短いので末尾へ
        engine.moveCursor(byLines: -1)
        #expect(document.contextBefore == "abcd\nef")
        // さらに上へ：1行目の2列目
        engine.moveCursor(byLines: -1)
        #expect(document.contextBefore == "ab")
        // 下へ2行：3行目の2列目
        engine.moveCursor(byLines: 2)
        #expect(document.contextBefore == "abcd\nef\ngh")
    }

    @Test func movingUpOnFirstLineGoesToLineStart() {
        let document = BufferTextDocument(text: "abc", after: "def")
        let engine = InputEngine(document: document, converter: nil)
        engine.moveCursor(byLines: -1)
        #expect(document.contextBefore == "")
        engine.moveCursor(byLines: 1)
        #expect(document.contextBefore == "abcdef")
    }
}
