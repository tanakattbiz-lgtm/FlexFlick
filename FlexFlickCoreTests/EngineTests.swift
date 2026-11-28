import CoreGraphics
import Foundation
import Testing
@testable import FlexFlickCore

struct FlickResolverTests {
    let settings = FlickSettings()

    @Test func shortMovementIsTap() {
        #expect(FlickResolver.direction(for: CGVector(dx: 5, dy: 3), settings: settings) == .center)
    }

    @Test func fourDirections() {
        #expect(FlickResolver.direction(for: CGVector(dx: -40, dy: 2), settings: settings) == .left)
        #expect(FlickResolver.direction(for: CGVector(dx: 40, dy: -2), settings: settings) == .right)
        #expect(FlickResolver.direction(for: CGVector(dx: 3, dy: -40), settings: settings) == .up)
        #expect(FlickResolver.direction(for: CGVector(dx: -3, dy: 40), settings: settings) == .down)
    }

    @Test func sensitivityChangesThreshold() {
        var sensitive = settings
        sensitive.sensitivity = 2
        let vector = CGVector(dx: 14, dy: 0)
        #expect(FlickResolver.direction(for: vector, settings: settings) == .center)
        #expect(FlickResolver.direction(for: vector, settings: sensitive) == .right)
    }

    @Test func narrowAngleIgnoresDiagonal() {
        var narrow = settings
        narrow.angleTolerance = 25
        let diagonal = CGVector(dx: 30, dy: -30)
        #expect(FlickResolver.direction(for: diagonal, settings: narrow) == .center)
        #expect(FlickResolver.direction(for: diagonal, settings: settings) != .center)
    }

    @Test func directionMapSwapsUpAndDown() {
        var mapped = settings
        mapped.directionMap = ["up": "down", "down": "up"]
        #expect(FlickResolver.direction(for: CGVector(dx: 0, dy: -40), settings: mapped) == .down)
        #expect(FlickResolver.physicalDirection(for: CGVector(dx: 0, dy: -40), settings: mapped) == .up)
    }
}

struct KanaTransformTests {
    @Test func cycleFollowsStandardOrder() {
        #expect(KanaTransform.cycle("か") == "が")
        #expect(KanaTransform.cycle("が") == "か")
        #expect(KanaTransform.cycle("つ") == "っ")
        #expect(KanaTransform.cycle("っ") == "づ")
        #expect(KanaTransform.cycle("づ") == "つ")
        #expect(KanaTransform.cycle("あ") == "ぁ")
        #expect(KanaTransform.cycle("ん") == nil)
    }

    @Test func explicitModifiers() {
        #expect(KanaTransform.toggleDakuten("さ") == "ざ")
        #expect(KanaTransform.toggleDakuten("ざ") == "さ")
        #expect(KanaTransform.toggleHandakuten("ひ") == "ぴ")
        #expect(KanaTransform.toggleHandakuten("び") == "ぴ")
        #expect(KanaTransform.toggleSmall("よ") == "ょ")
        #expect(KanaTransform.toggleCase("a") == "A")
    }

    @Test func katakanaConversion() {
        #expect(KanaTransform.katakana("ふりっく") == "フリック")
        #expect(KanaTransform.halfWidthKatakana("ふりっく") == "ﾌﾘｯｸ")
        #expect(KanaTransform.hiragana("カナ") == "かな")
    }
}

struct LayoutEngineTests {
    @Test func fixedSizeDoesNotGrowOnWideScreens() {
        let frame = KeyboardFrame(width: 320, height: 240, alignment: .right)
        let closed = LayoutEngine.geometry(for: frame, containerWidth: 402)
        let open = LayoutEngine.geometry(for: frame, containerWidth: 960)
        #expect(closed.keyboardRect.width == 320)
        #expect(open.keyboardRect.width == 320)
        #expect(open.keyboardRect.height == 240)
        #expect(!open.wasConstrained)
    }

    @Test func rightAlignmentRespectsMargin() {
        let frame = KeyboardFrame(width: 300, height: 200, alignment: .right, marginRight: 10)
        let geometry = LayoutEngine.geometry(for: frame, containerWidth: 800)
        #expect(geometry.keyboardRect.maxX == 790)
    }

    @Test func leftAndCenterAndCustom() {
        var frame = KeyboardFrame(width: 300, height: 200, alignment: .left, marginLeft: 8)
        #expect(LayoutEngine.geometry(for: frame, containerWidth: 900).keyboardRect.minX == 8)
        frame = KeyboardFrame(width: 300, height: 200, alignment: .center)
        #expect(LayoutEngine.geometry(for: frame, containerWidth: 900).keyboardRect.midX == 450)
        frame = KeyboardFrame(width: 300, height: 200, alignment: .custom, positionX: 0.25)
        #expect(LayoutEngine.geometry(for: frame, containerWidth: 900).keyboardRect.minX == 150)
    }

    @Test func shrinksOnlyWhenExceedingAvailableArea() {
        let frame = KeyboardFrame(width: 500, height: 240)
        let geometry = LayoutEngine.geometry(for: frame, containerWidth: 400)
        #expect(geometry.keyboardRect.width == 400)
        #expect(geometry.wasConstrained)
    }

    @Test func ratioModeFollowsContainerWidth() {
        let frame = KeyboardFrame(sizeMode: .ratio, widthRatio: 0.5, height: 240)
        #expect(LayoutEngine.geometry(for: frame, containerWidth: 800).keyboardRect.width == 400)
        #expect(LayoutEngine.geometry(for: frame, containerWidth: 400).keyboardRect.width == 200)
    }

    @Test func containerHeightIncludesVerticalMargins() {
        let frame = KeyboardFrame(height: 240, marginTop: 10, marginBottom: 20)
        let geometry = LayoutEngine.geometry(for: frame, containerWidth: 400)
        #expect(geometry.containerSize.height == 270)
        #expect(geometry.keyboardRect.minY == 10)
    }

    @Test func widthAndHeightAreIndependent() {
        var frame = KeyboardFrame(width: 300, height: 200)
        frame.width = 350
        let geometry = LayoutEngine.geometry(for: frame, containerWidth: 600)
        #expect(geometry.keyboardRect.width == 350)
        #expect(geometry.keyboardRect.height == 200)
    }

    @Test func keyHitTestingFindsKeys() {
        let layout = DefaultLayouts.kana()
        let keysRect = CGRect(x: 0, y: 0, width: 500, height: 400)
        let key = LayoutEngine.key(at: CGPoint(x: 150, y: 50), in: layout, keysRect: keysRect)
        #expect(key?.actions.tap == .input("あ"))
        let returnKey = LayoutEngine.key(at: CGPoint(x: 450, y: 390), in: layout, keysRect: keysRect)
        #expect(returnKey?.actions.tap == .returnKey)
    }

    @Test func hiddenKeysAreNotHit() {
        var layout = DefaultLayouts.kana()
        let index = layout.keys.firstIndex { $0.actions.tap == .input("あ") }!
        layout.keys[index].isHidden = true
        let keysRect = CGRect(x: 0, y: 0, width: 500, height: 400)
        #expect(LayoutEngine.key(at: CGPoint(x: 150, y: 50), in: layout, keysRect: keysRect) == nil)
    }
}

struct DeviceStateDetectorTests {
    let settings = DetectionSettings()

    @Test func hingeDrivesOpenState() {
        let closed = DeviceStateDetector.detect(DeviceSignals(containerWidth: 402, isLandscape: false, hingeStatus: .closed), settings: settings)
        #expect(closed.state == .closedPortrait)
        let open = DeviceStateDetector.detect(DeviceSignals(containerWidth: 960, isLandscape: true, hingeStatus: .fullyOpen), settings: settings)
        #expect(open.state == .openLandscape)
        let half = DeviceStateDetector.detect(DeviceSignals(containerWidth: 720, isLandscape: false, hingeStatus: .partiallyOpen, hingeAngle: 100), settings: settings)
        #expect(half.state == .halfOpen)
    }

    @Test func bookAndLaptopWhenSplitAndEnabled() {
        var split = settings
        split.splitHalfOpen = true
        split.enabledStates.formUnion([.book, .laptop])
        let book = DeviceStateDetector.detect(DeviceSignals(screenSize: CGSize(width: 900, height: 700), containerWidth: 900, isLandscape: true, hingeStatus: .partiallyOpen, hingeAngle: 90), settings: split)
        #expect(book.state == .book)
        let laptop = DeviceStateDetector.detect(DeviceSignals(screenSize: CGSize(width: 700, height: 900), containerWidth: 700, isLandscape: false, hingeStatus: .partiallyOpen, hingeAngle: 90), settings: split)
        #expect(laptop.state == .laptop)
    }

    @Test func aspectRatioFallbackWithoutHinge() {
        let phone = DeviceStateDetector.detect(DeviceSignals(screenSize: CGSize(width: 402, height: 874), containerWidth: 402), settings: settings)
        #expect(phone.state == .closedPortrait)
        let landscapePhone = DeviceStateDetector.detect(DeviceSignals(screenSize: CGSize(width: 874, height: 402), containerWidth: 874), settings: settings)
        #expect(landscapePhone.state == .closedLandscape)
        let inner = DeviceStateDetector.detect(DeviceSignals(screenSize: CGSize(width: 720, height: 900), containerWidth: 720), settings: settings)
        #expect(inner.state == .openPortrait)
    }

    @Test func disabledStatesFallBack() {
        var limited = settings
        limited.enabledStates = [.closedPortrait, .openPortrait]
        let result = DeviceStateDetector.detect(DeviceSignals(containerWidth: 960, isLandscape: true, hingeStatus: .fullyOpen), settings: limited)
        #expect(result.state == .openPortrait)
        let half = DeviceStateDetector.detect(DeviceSignals(containerWidth: 720, isLandscape: false, hingeStatus: .partiallyOpen), settings: limited)
        #expect(half.state == .openPortrait)
    }

    @Test func tiltAndFlatRequireEnabling() {
        let tilted = DeviceSignals(containerWidth: 402, isLandscape: false, hingeStatus: .closed, gravity: SIMD3(-0.8, -0.6, 0))
        #expect(DeviceStateDetector.detect(tilted, settings: settings).state == .closedPortrait)
        var motion = settings
        motion.enabledStates.formUnion([.tiltLeft, .tiltRight, .flat])
        #expect(DeviceStateDetector.detect(tilted, settings: motion).state == .tiltLeft)
        let right = DeviceSignals(containerWidth: 402, isLandscape: false, hingeStatus: .closed, gravity: SIMD3(0.8, -0.6, 0))
        #expect(DeviceStateDetector.detect(right, settings: motion).state == .tiltRight)
        let flat = DeviceSignals(containerWidth: 402, isLandscape: false, hingeStatus: .closed, gravity: SIMD3(0, 0, -1))
        #expect(DeviceStateDetector.detect(flat, settings: motion).state == .flat)
    }

    @Test func manualStateOverridesDetection() {
        var manual = settings
        manual.autoDetect = false
        manual.manualState = .openLandscape
        #expect(DeviceStateDetector.detect(DeviceSignals(containerWidth: 402, hingeStatus: .closed), settings: manual).state == .openLandscape)
    }

    @Test func stabilizerSuppressesFlapping() {
        var stabilizer = DeviceStateStabilizer()
        let start = Date()
        #expect(stabilizer.update(.closedPortrait, at: start, delay: 0.5, immediate: false) == .closedPortrait)
        #expect(stabilizer.update(.tiltLeft, at: start.addingTimeInterval(0.1), delay: 0.5, immediate: false) == .closedPortrait)
        #expect(stabilizer.update(.closedPortrait, at: start.addingTimeInterval(0.2), delay: 0.5, immediate: false) == .closedPortrait)
        #expect(stabilizer.update(.tiltLeft, at: start.addingTimeInterval(0.3), delay: 0.5, immediate: false) == .closedPortrait)
        #expect(stabilizer.update(.tiltLeft, at: start.addingTimeInterval(0.9), delay: 0.5, immediate: false) == .tiltLeft)
        #expect(stabilizer.update(.openPortrait, at: start.addingTimeInterval(1.0), delay: 0.5, immediate: true) == .openPortrait)
    }
}
