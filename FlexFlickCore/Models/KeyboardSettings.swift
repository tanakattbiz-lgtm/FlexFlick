import Foundation

/// 保存用の色（sRGB, 0〜1）
public struct RGBAColor: Codable, Hashable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double
    public var alpha: Double

    public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red.sanitized(0...1, fallback: 0)
        self.green = green.sanitized(0...1, fallback: 0)
        self.blue = blue.sanitized(0...1, fallback: 0)
        self.alpha = alpha.sanitized(0...1, fallback: 1)
    }

    public init(white: Double, alpha: Double = 1) {
        self.init(red: white, green: white, blue: white, alpha: alpha)
    }

    /// 0〜255 の整数値から生成する
    public static func rgb(_ r: Int, _ g: Int, _ b: Int, _ a: Double = 1) -> RGBAColor {
        RGBAColor(red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255, alpha: a)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            red: c.value(.red, default: 0),
            green: c.value(.green, default: 0),
            blue: c.value(.blue, default: 0),
            alpha: c.value(.alpha, default: 1)
        )
    }
}

// MARK: - キーボードの大きさ・位置

/// サイズ指定方式
public enum SizeMode: String, Codable, CaseIterable, Sendable {
    /// ポイント単位の固定サイズ（画面が広がっても拡大しない）
    case fixed
    /// 利用可能な画面幅に対する割合
    case ratio

    public var displayName: String {
        switch self {
        case .fixed: "固定（pt）"
        case .ratio: "画面幅に対する割合"
        }
    }
}

/// キーボード全体の大きさと配置
public struct KeyboardFrame: Codable, Hashable, Sendable {
    public var sizeMode: SizeMode
    /// 横幅（pt, 固定モード）
    public var width: Double
    /// 横幅（割合モード, 0.2〜1.0）
    public var widthRatio: Double
    /// キーボード全体の高さ（変換候補欄を含む, pt）
    public var height: Double
    public var aspectLocked: Bool
    /// 縦横比（幅 ÷ 高さ）。aspectLocked 時に高さを決める
    public var aspectRatio: Double
    /// 変換候補欄の高さ
    public var candidateBarHeight: Double
    public var alignment: KeyboardAlignment
    /// 任意位置（0=左端〜1=右端）
    public var positionX: Double
    /// キーボード表示領域の外側の余白
    public var marginTop: Double
    public var marginBottom: Double
    public var marginLeft: Double
    public var marginRight: Double
    /// キーボード内側の余白（キー領域との間）
    public var paddingTop: Double
    public var paddingBottom: Double
    public var paddingLeft: Double
    public var paddingRight: Double
    /// 空いた側に片手モードの位置切替ボタンを表示する
    public var showSideSwitchButton: Bool

    public init(
        sizeMode: SizeMode = .fixed,
        width: Double = 320,
        widthRatio: Double = 1,
        height: Double = 262,
        aspectLocked: Bool = false,
        aspectRatio: Double = 1.22,
        candidateBarHeight: Double = 42,
        alignment: KeyboardAlignment = .right,
        positionX: Double = 1,
        marginTop: Double = 0,
        marginBottom: Double = 0,
        marginLeft: Double = 0,
        marginRight: Double = 0,
        paddingTop: Double = 4,
        paddingBottom: Double = 4,
        paddingLeft: Double = 3,
        paddingRight: Double = 3,
        showSideSwitchButton: Bool = true
    ) {
        self.sizeMode = sizeMode
        self.width = width
        self.widthRatio = widthRatio
        self.height = height
        self.aspectLocked = aspectLocked
        self.aspectRatio = aspectRatio
        self.candidateBarHeight = candidateBarHeight
        self.alignment = alignment
        self.positionX = positionX
        self.marginTop = marginTop
        self.marginBottom = marginBottom
        self.marginLeft = marginLeft
        self.marginRight = marginRight
        self.paddingTop = paddingTop
        self.paddingBottom = paddingBottom
        self.paddingLeft = paddingLeft
        self.paddingRight = paddingRight
        self.showSideSwitchButton = showSideSwitchButton
    }

    public init(from decoder: Decoder) throws {
        let d = KeyboardFrame()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sizeMode = c.value(.sizeMode, default: d.sizeMode)
        width = c.value(.width, default: d.width)
        widthRatio = c.value(.widthRatio, default: d.widthRatio)
        height = c.value(.height, default: d.height)
        aspectLocked = c.value(.aspectLocked, default: d.aspectLocked)
        aspectRatio = c.value(.aspectRatio, default: d.aspectRatio)
        candidateBarHeight = c.value(.candidateBarHeight, default: d.candidateBarHeight)
        alignment = c.value(.alignment, default: d.alignment)
        positionX = c.value(.positionX, default: d.positionX)
        marginTop = c.value(.marginTop, default: d.marginTop)
        marginBottom = c.value(.marginBottom, default: d.marginBottom)
        marginLeft = c.value(.marginLeft, default: d.marginLeft)
        marginRight = c.value(.marginRight, default: d.marginRight)
        paddingTop = c.value(.paddingTop, default: d.paddingTop)
        paddingBottom = c.value(.paddingBottom, default: d.paddingBottom)
        paddingLeft = c.value(.paddingLeft, default: d.paddingLeft)
        paddingRight = c.value(.paddingRight, default: d.paddingRight)
        showSideSwitchButton = c.value(.showSideSwitchButton, default: d.showSideSwitchButton)
    }

    public static let widthRange: ClosedRange<Double> = 160...1400
    public static let heightRange: ClosedRange<Double> = 120...520
    public static let marginRange: ClosedRange<Double> = 0...400

    /// キー領域の高さ（全体の高さ − 候補欄 − 上下の内側余白）
    public var keyAreaHeight: Double {
        get { max(40, effectiveHeight - candidateBarHeight - paddingTop - paddingBottom) }
        set {
            height = (newValue + candidateBarHeight + paddingTop + paddingBottom).clamped(to: Self.heightRange)
            if aspectLocked { aspectRatio = width / height }
        }
    }

    /// 縦横比固定を考慮した高さ
    public var effectiveHeight: Double {
        aspectLocked && aspectRatio > 0 && sizeMode == .fixed ? (width / aspectRatio).clamped(to: Self.heightRange) : height
    }

    public mutating func sanitize() {
        let d = KeyboardFrame()
        width = width.sanitized(Self.widthRange, fallback: d.width)
        widthRatio = widthRatio.sanitized(0.2...1, fallback: 1)
        height = height.sanitized(Self.heightRange, fallback: d.height)
        aspectRatio = aspectRatio.sanitized(0.3...6, fallback: d.aspectRatio)
        candidateBarHeight = candidateBarHeight.sanitized(0...80, fallback: d.candidateBarHeight)
        positionX = positionX.sanitized(0...1, fallback: 1)
        marginTop = marginTop.sanitized(Self.marginRange, fallback: 0)
        marginBottom = marginBottom.sanitized(Self.marginRange, fallback: 0)
        marginLeft = marginLeft.sanitized(Self.marginRange, fallback: 0)
        marginRight = marginRight.sanitized(Self.marginRange, fallback: 0)
        paddingTop = paddingTop.sanitized(0...60, fallback: d.paddingTop)
        paddingBottom = paddingBottom.sanitized(0...60, fallback: d.paddingBottom)
        paddingLeft = paddingLeft.sanitized(0...60, fallback: d.paddingLeft)
        paddingRight = paddingRight.sanitized(0...60, fallback: d.paddingRight)
    }
}

// MARK: - デザイン

public enum AppearanceMode: String, Codable, CaseIterable, Sendable {
    case system
    case light
    case dark

    public var displayName: String {
        switch self {
        case .system: "システムに従う"
        case .light: "ライト"
        case .dark: "ダーク"
        }
    }
}

public enum KeyFontDesign: String, Codable, CaseIterable, Sendable {
    case standard
    case rounded
    case serif
    case monospaced

    public var displayName: String {
        switch self {
        case .standard: "標準"
        case .rounded: "丸ゴシック"
        case .serif: "明朝・セリフ"
        case .monospaced: "等幅"
        }
    }
}

public enum KeyFontWeight: String, Codable, CaseIterable, Sendable {
    case light
    case regular
    case medium
    case semibold
    case bold

    public var displayName: String {
        switch self {
        case .light: "細い"
        case .regular: "標準"
        case .medium: "中"
        case .semibold: "やや太い"
        case .bold: "太い"
        }
    }
}

/// 見た目の設定。色が nil の項目は iPhone 標準キーボードに近い配色を使う。
public struct KeyboardDesign: Codable, Hashable, Sendable {
    public var appearance: AppearanceMode
    public var backgroundColor: RGBAColor?
    public var backgroundOpacity: Double
    public var keyboardCornerRadius: Double

    public var keyColor: RGBAColor?
    public var specialKeyColor: RGBAColor?
    public var accentKeyColor: RGBAColor?
    public var pressedKeyColor: RGBAColor?
    public var borderColor: RGBAColor?
    public var borderWidth: Double
    public var keyCornerRadius: Double
    public var shadowEnabled: Bool
    public var keyOpacity: Double

    public var fontSize: Double
    public var specialFontSize: Double
    public var fontDesign: KeyFontDesign
    public var fontWeight: KeyFontWeight
    public var textColor: RGBAColor?
    /// キー上にフリック先の文字を小さく表示する
    public var showSubLabels: Bool

    public var candidateFontSize: Double
    public var candidateBackgroundColor: RGBAColor?
    public var candidateMaxCount: Int
    public var candidateSpacing: Double

    public init() {
        appearance = .system
        backgroundColor = nil
        backgroundOpacity = 1
        keyboardCornerRadius = 0
        keyColor = nil
        specialKeyColor = nil
        accentKeyColor = nil
        pressedKeyColor = nil
        borderColor = nil
        borderWidth = 0
        keyCornerRadius = 8.5
        shadowEnabled = true
        keyOpacity = 1
        fontSize = 22
        specialFontSize = 15
        fontDesign = .standard
        fontWeight = .regular
        textColor = nil
        showSubLabels = false
        candidateFontSize = 18
        candidateBackgroundColor = nil
        candidateMaxCount = 40
        candidateSpacing = 18
    }

    public init(from decoder: Decoder) throws {
        let d = KeyboardDesign()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        appearance = c.value(.appearance, default: d.appearance)
        backgroundColor = c.optionalValue(.backgroundColor)
        backgroundOpacity = c.value(.backgroundOpacity, default: d.backgroundOpacity)
        keyboardCornerRadius = c.value(.keyboardCornerRadius, default: d.keyboardCornerRadius)
        keyColor = c.optionalValue(.keyColor)
        specialKeyColor = c.optionalValue(.specialKeyColor)
        accentKeyColor = c.optionalValue(.accentKeyColor)
        pressedKeyColor = c.optionalValue(.pressedKeyColor)
        borderColor = c.optionalValue(.borderColor)
        borderWidth = c.value(.borderWidth, default: d.borderWidth)
        keyCornerRadius = c.value(.keyCornerRadius, default: d.keyCornerRadius)
        shadowEnabled = c.value(.shadowEnabled, default: d.shadowEnabled)
        keyOpacity = c.value(.keyOpacity, default: d.keyOpacity)
        fontSize = c.value(.fontSize, default: d.fontSize)
        specialFontSize = c.value(.specialFontSize, default: d.specialFontSize)
        fontDesign = c.value(.fontDesign, default: d.fontDesign)
        fontWeight = c.value(.fontWeight, default: d.fontWeight)
        textColor = c.optionalValue(.textColor)
        showSubLabels = c.value(.showSubLabels, default: d.showSubLabels)
        candidateFontSize = c.value(.candidateFontSize, default: d.candidateFontSize)
        candidateBackgroundColor = c.optionalValue(.candidateBackgroundColor)
        candidateMaxCount = c.value(.candidateMaxCount, default: d.candidateMaxCount)
        candidateSpacing = c.value(.candidateSpacing, default: d.candidateSpacing)
    }

    public mutating func sanitize() {
        let d = KeyboardDesign()
        backgroundOpacity = backgroundOpacity.sanitized(0...1, fallback: 1)
        keyboardCornerRadius = keyboardCornerRadius.sanitized(0...40, fallback: 0)
        borderWidth = borderWidth.sanitized(0...6, fallback: 0)
        keyCornerRadius = keyCornerRadius.sanitized(0...40, fallback: d.keyCornerRadius)
        keyOpacity = keyOpacity.sanitized(0.1...1, fallback: 1)
        fontSize = fontSize.sanitized(8...48, fallback: d.fontSize)
        specialFontSize = specialFontSize.sanitized(8...40, fallback: d.specialFontSize)
        candidateFontSize = candidateFontSize.sanitized(10...32, fallback: d.candidateFontSize)
        candidateMaxCount = candidateMaxCount.clamped(to: 5...200)
        candidateSpacing = candidateSpacing.sanitized(4...60, fallback: d.candidateSpacing)
    }
}

// MARK: - フリック操作・フィードバック

public enum CommitTiming: String, Codable, CaseIterable, Sendable {
    /// 指を離したときに確定（標準）
    case onRelease
    /// フリック方向が決まった瞬間に確定
    case onDirection

    public var displayName: String {
        switch self {
        case .onRelease: "指を離したとき"
        case .onDirection: "方向が決まったとき"
        }
    }
}

public struct FlickSettings: Codable, Hashable, Sendable {
    /// フリックと判定する移動距離（pt）
    public var threshold: Double
    /// 感度（1.0 が標準。大きいほど短い距離でフリック判定）
    public var sensitivity: Double
    /// 各方向の許容角度（片側, 度）。45 で全方向を隙間なく判定
    public var angleTolerance: Double
    public var longPressDuration: Double
    public var commitTiming: CommitTiming
    /// 連続入力の最小間隔（秒）。誤連打防止
    public var minimumInterval: Double
    public var showGuide: Bool
    public var guideScale: Double
    /// フリックガイドを表示するまでの時間（秒）
    public var guideDelay: Double
    /// 物理方向 → 論理方向の割り当て（フリック方向の変更）
    public var directionMap: [String: String]
    public var hapticsEnabled: Bool
    public var hapticIntensity: Double
    public var soundEnabled: Bool
    public var soundVolume: Double
    /// システムのキークリック音を使用する（音量は端末設定に従う）
    public var useSystemClickSound: Bool

    public init() {
        threshold = 22
        sensitivity = 1
        angleTolerance = 45
        longPressDuration = 0.5
        commitTiming = .onRelease
        minimumInterval = 0
        showGuide = true
        guideScale = 1
        guideDelay = 0.18
        directionMap = [:]
        hapticsEnabled = true
        hapticIntensity = 0.5
        soundEnabled = true
        soundVolume = 0.5
        useSystemClickSound = true
    }

    public init(from decoder: Decoder) throws {
        let d = FlickSettings()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        threshold = c.value(.threshold, default: d.threshold)
        sensitivity = c.value(.sensitivity, default: d.sensitivity)
        angleTolerance = c.value(.angleTolerance, default: d.angleTolerance)
        longPressDuration = c.value(.longPressDuration, default: d.longPressDuration)
        commitTiming = c.value(.commitTiming, default: d.commitTiming)
        minimumInterval = c.value(.minimumInterval, default: d.minimumInterval)
        showGuide = c.value(.showGuide, default: d.showGuide)
        guideScale = c.value(.guideScale, default: d.guideScale)
        guideDelay = c.value(.guideDelay, default: d.guideDelay)
        directionMap = c.value(.directionMap, default: d.directionMap)
        hapticsEnabled = c.value(.hapticsEnabled, default: d.hapticsEnabled)
        hapticIntensity = c.value(.hapticIntensity, default: d.hapticIntensity)
        soundEnabled = c.value(.soundEnabled, default: d.soundEnabled)
        soundVolume = c.value(.soundVolume, default: d.soundVolume)
        useSystemClickSound = c.value(.useSystemClickSound, default: d.useSystemClickSound)
    }

    /// 感度を反映した実際の判定距離
    public var effectiveThreshold: Double {
        max(4, threshold / max(0.2, sensitivity))
    }

    public func logicalDirection(for physical: FlickDirection) -> FlickDirection {
        guard let mapped = directionMap[physical.rawValue], let direction = FlickDirection(rawValue: mapped) else {
            return physical
        }
        return direction
    }

    public mutating func sanitize() {
        let d = FlickSettings()
        threshold = threshold.sanitized(4...120, fallback: d.threshold)
        sensitivity = sensitivity.sanitized(0.2...4, fallback: 1)
        angleTolerance = angleTolerance.sanitized(10...45, fallback: 45)
        longPressDuration = longPressDuration.sanitized(0.15...2, fallback: d.longPressDuration)
        minimumInterval = minimumInterval.sanitized(0...0.5, fallback: 0)
        guideScale = guideScale.sanitized(0.5...2, fallback: 1)
        guideDelay = guideDelay.sanitized(0...1.5, fallback: d.guideDelay)
        hapticIntensity = hapticIntensity.sanitized(0...1, fallback: d.hapticIntensity)
        soundVolume = soundVolume.sanitized(0...1, fallback: d.soundVolume)
        directionMap = directionMap.filter {
            FlickDirection(rawValue: $0.key) != nil && FlickDirection(rawValue: $0.value) != nil
        }
    }
}

// MARK: - 削除

public struct DeleteSettings: Codable, Hashable, Sendable {
    /// 一括削除の区切り文字（"\n" は改行）
    public var delimiters: [String]
    /// 末尾の区切り文字も削除対象に含める
    public var includeDelimiter: Bool
    /// 指定文字数削除の既定文字数
    public var deleteCount: Int
    /// 長押し連続削除の開始までの時間（秒）
    public var repeatDelay: Double
    /// 連続削除の間隔（秒）
    public var repeatInterval: Double
    /// 連続削除を徐々に加速する
    public var repeatAcceleration: Bool
    public var undoEnabled: Bool
    /// 削除取り消しで保持する最大文字数
    public var undoLimit: Int

    public static let defaultDelimiters = ["。", "、", "！", "？", ".", ",", "!", "?", "\n"]

    public init() {
        delimiters = Self.defaultDelimiters
        includeDelimiter = true
        deleteCount = 5
        repeatDelay = 0.4
        repeatInterval = 0.08
        repeatAcceleration = true
        undoEnabled = true
        undoLimit = 2000
    }

    public init(from decoder: Decoder) throws {
        let d = DeleteSettings()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        delimiters = c.value(.delimiters, default: d.delimiters)
        includeDelimiter = c.value(.includeDelimiter, default: d.includeDelimiter)
        deleteCount = c.value(.deleteCount, default: d.deleteCount)
        repeatDelay = c.value(.repeatDelay, default: d.repeatDelay)
        repeatInterval = c.value(.repeatInterval, default: d.repeatInterval)
        repeatAcceleration = c.value(.repeatAcceleration, default: d.repeatAcceleration)
        undoEnabled = c.value(.undoEnabled, default: d.undoEnabled)
        undoLimit = c.value(.undoLimit, default: d.undoLimit)
    }

    public var delimiterSet: Set<Character> {
        Set(delimiters.compactMap { $0.count == 1 ? $0.first : nil })
    }

    public mutating func sanitize() {
        // 1文字（書記素）の区切りのみ有効
        var unique: [String] = []
        for delimiter in delimiters where delimiter.count == 1 && !unique.contains(delimiter) {
            unique.append(delimiter)
        }
        delimiters = unique
        deleteCount = deleteCount.clamped(to: 1...500)
        repeatDelay = repeatDelay.sanitized(0.1...1.5, fallback: 0.4)
        repeatInterval = repeatInterval.sanitized(0.02...0.5, fallback: 0.08)
        undoLimit = undoLimit.clamped(to: 10...20000)
    }
}

// MARK: - カーソル移動

/// カーソル移動領域の配置（キー領域のどの辺に置くか）
public enum CursorPadPosition: String, Codable, CaseIterable, Sendable {
    case top
    case bottom
    case left
    case right

    public var displayName: String {
        switch self {
        case .top: "キーの上"
        case .bottom: "キーの下"
        case .left: "キーの左"
        case .right: "キーの右"
        }
    }

    /// 左右に置く場合は縦長の領域になる
    public var isVertical: Bool { self == .left || self == .right }
}

/// スワイプでカーソルを移動する専用領域の設定
public struct CursorPadSettings: Codable, Hashable, Sendable {
    public var enabled: Bool
    public var position: CursorPadPosition
    /// 領域の太さ（上下配置なら高さ、左右配置なら幅, pt）
    public var size: Double
    /// スワイプ感度（大きいほど短い距離で動き始める）
    public var sensitivity: Double
    /// 移動速度（大きいほど同じ距離で多くの文字を移動する）
    public var speed: Double
    /// 指を速く動かしたときに移動量を増やす
    public var accelerationEnabled: Bool
    /// 加速の強さ
    public var acceleration: Double
    /// 上下方向のスワイプで行を移動する
    public var verticalEnabled: Bool
    /// 1文字移動するごとに振動する
    public var hapticsEnabled: Bool

    public static let sizeRange: ClosedRange<Double> = 16...80

    public init() {
        enabled = true
        position = .bottom
        size = 28
        sensitivity = 1
        speed = 1
        accelerationEnabled = true
        acceleration = 1
        verticalEnabled = true
        hapticsEnabled = true
    }

    public init(from decoder: Decoder) throws {
        let d = CursorPadSettings()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = c.value(.enabled, default: d.enabled)
        position = c.value(.position, default: d.position)
        size = c.value(.size, default: d.size)
        sensitivity = c.value(.sensitivity, default: d.sensitivity)
        speed = c.value(.speed, default: d.speed)
        accelerationEnabled = c.value(.accelerationEnabled, default: d.accelerationEnabled)
        acceleration = c.value(.acceleration, default: d.acceleration)
        verticalEnabled = c.value(.verticalEnabled, default: d.verticalEnabled)
        hapticsEnabled = c.value(.hapticsEnabled, default: d.hapticsEnabled)
    }

    /// 動き始めるまでの距離（pt）。誤操作を防ぐ遊び
    public var startThreshold: Double { 8 / max(0.2, sensitivity) }

    /// 1文字移動するのに必要な距離（pt, 加速なし）
    public var stepDistance: Double { 12 / max(0.2, speed) }

    /// 行を移動するのに必要な距離（pt）
    public var lineStepDistance: Double { 28 / max(0.2, speed) }

    /// 指の速さ（pt/秒）に応じた移動量の倍率。ゆっくり動かせば 1 倍で1文字ずつ動く
    public func accelerationFactor(forVelocity velocity: Double) -> Double {
        guard accelerationEnabled else { return 1 }
        let slow = 150.0
        let excess = max(0, abs(velocity) - slow) / slow
        return min(1 + excess * acceleration, 8)
    }

    public mutating func sanitize() {
        let d = CursorPadSettings()
        size = size.sanitized(Self.sizeRange, fallback: d.size)
        sensitivity = sensitivity.sanitized(0.2...3, fallback: d.sensitivity)
        speed = speed.sanitized(0.2...4, fallback: d.speed)
        acceleration = acceleration.sanitized(0...3, fallback: d.acceleration)
    }
}

// MARK: - 端末状態ごとの設定一式

/// 1つの端末状態に適用するすべての設定
public struct StateConfiguration: Codable, Hashable, Sendable {
    public var frame: KeyboardFrame
    public var layouts: KeyLayoutSet
    public var design: KeyboardDesign
    public var flick: FlickSettings
    public var delete: DeleteSettings
    public var cursorPad: CursorPadSettings

    public init(
        frame: KeyboardFrame = KeyboardFrame(),
        layouts: KeyLayoutSet = .standard(),
        design: KeyboardDesign = KeyboardDesign(),
        flick: FlickSettings = FlickSettings(),
        delete: DeleteSettings = DeleteSettings(),
        cursorPad: CursorPadSettings = CursorPadSettings()
    ) {
        self.frame = frame
        self.layouts = layouts
        self.design = design
        self.flick = flick
        self.delete = delete
        self.cursorPad = cursorPad
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        frame = c.value(.frame, default: KeyboardFrame())
        layouts = c.value(.layouts, default: .standard())
        design = c.value(.design, default: KeyboardDesign())
        flick = c.value(.flick, default: FlickSettings())
        delete = c.value(.delete, default: DeleteSettings())
        cursorPad = c.value(.cursorPad, default: CursorPadSettings())
    }

    public mutating func sanitize() {
        frame.sanitize()
        layouts.sanitize()
        design.sanitize()
        flick.sanitize()
        delete.sanitize()
        cursorPad.sanitize()
    }
}
