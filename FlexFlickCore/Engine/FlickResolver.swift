import CoreGraphics
import Foundation

/// タッチの移動量からフリック方向を判定する
public enum FlickResolver {
    /// - Parameters:
    ///   - translation: タッチ開始点からの移動量（画面座標系、上が負）
    ///   - settings: フリック設定（判定距離・感度・角度・方向の割り当て）
    /// - Returns: 論理的なフリック方向。判定距離未満や許容角度外は `.center`
    public static func direction(for translation: CGVector, settings: FlickSettings) -> FlickDirection {
        settings.logicalDirection(for: physicalDirection(for: translation, settings: settings))
    }

    /// 方向の割り当て変更を適用する前の、指の動いた方向
    public static func physicalDirection(for translation: CGVector, settings: FlickSettings) -> FlickDirection {
        let distance = hypot(translation.dx, translation.dy)
        guard distance >= settings.effectiveThreshold else { return .center }

        // 右を0度、上を90度とする角度
        let angle = atan2(-translation.dy, translation.dx) * 180 / .pi
        let tolerance = settings.angleTolerance.clamped(to: 10...45)
        let candidates: [(FlickDirection, Double)] = [(.right, 0), (.up, 90), (.left, 180), (.down, -90)]
        for (direction, center) in candidates {
            var delta = abs(angle - center)
            if delta > 180 { delta = 360 - delta }
            if delta <= tolerance {
                return direction
            }
        }
        return .center
    }

    /// 方向が決まった後、指を戻した場合にタップへ戻すかを判定する距離
    public static func cancelDistance(settings: FlickSettings) -> Double {
        settings.effectiveThreshold * 0.5
    }
}

/// 濁点・半濁点・小文字の変換
public enum KanaTransform {
    private static let dakutenPairs: [Character: Character] = {
        let base = Array("かきくけこさしすせそたちつてとはひふへほうカキクケコサシスセソタチツテトハヒフヘホウ")
        let voiced = Array("がぎぐげござじずぜぞだぢづでどばびぶべぼゔガギグゲゴザジズゼゾダヂヅデドバビブベボヴ")
        return Dictionary(uniqueKeysWithValues: zip(base, voiced))
    }()

    private static let handakutenPairs: [Character: Character] = {
        let base = Array("はひふへほハヒフヘホ")
        let semi = Array("ぱぴぷぺぽパピプペポ")
        return Dictionary(uniqueKeysWithValues: zip(base, semi))
    }()

    private static let smallPairs: [Character: Character] = {
        // 標準キーボードと同様に、ゕ・ゖ などの稀な小書き文字は巡回に含めない
        let base = Array("あいうえおつやゆよわアイウエオツヤユヨワ")
        let small = Array("ぁぃぅぇぉっゃゅょゎァィゥェォッャュョヮ")
        return Dictionary(uniqueKeysWithValues: zip(base, small))
    }()

    private static func inverted(_ map: [Character: Character]) -> [Character: Character] {
        Dictionary(map.map { ($0.value, $0.key) }, uniquingKeysWith: { first, _ in first })
    }

    private static let undakuten = inverted(dakutenPairs)
    private static let unhandakuten = inverted(handakutenPairs)
    private static let unsmall = inverted(smallPairs)

    /// 基本形（清音・大文字）に戻す
    public static func base(of character: Character) -> Character {
        if let c = undakuten[character] { return c }
        if let c = unhandakuten[character] { return c }
        if let c = unsmall[character] { return c }
        return character
    }

    /// ゛゜小 キーのタップ：標準キーボードと同様に巡回する
    /// 例）か→が→か、は→ば→ぱ→は、つ→っ→づ→つ、や→ゃ→や
    public static func cycle(_ character: Character) -> Character? {
        let b = base(of: character)
        var sequence: [Character] = [b]
        if let small = smallPairs[b] { sequence.append(small) }
        if let voiced = dakutenPairs[b] { sequence.append(voiced) }
        if let semi = handakutenPairs[b] { sequence.append(semi) }
        guard sequence.count > 1, let index = sequence.firstIndex(of: character) else { return nil }
        return sequence[(index + 1) % sequence.count]
    }

    /// 濁点を付ける（既に付いていれば外す）
    public static func toggleDakuten(_ character: Character) -> Character? {
        if let c = undakuten[character] { return c }
        return dakutenPairs[base(of: character)]
    }

    public static func toggleHandakuten(_ character: Character) -> Character? {
        if let c = unhandakuten[character] { return c }
        return handakutenPairs[base(of: character)]
    }

    public static func toggleSmall(_ character: Character) -> Character? {
        if let c = unsmall[character] { return c }
        return smallPairs[base(of: character)]
    }

    public static func toggleCase(_ character: Character) -> Character? {
        let text: String
        if character.isLowercase {
            text = String(character).uppercased()
        } else if character.isUppercase {
            text = String(character).lowercased()
        } else {
            return nil
        }
        // ß → SS のように複数文字になる変換は1文字置換では扱えない。
        guard text.count == 1 else { return nil }
        return text.first
    }

    // MARK: ひらがな・カタカナ

    public static func katakana(_ text: String) -> String {
        text.applyingTransform(.hiraganaToKatakana, reverse: false) ?? text
    }

    public static func halfWidthKatakana(_ text: String) -> String {
        let full = katakana(text)
        return full.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? full
    }

    public static func hiragana(_ text: String) -> String {
        text.applyingTransform(.hiraganaToKatakana, reverse: true) ?? text
    }

    public static func isKana(_ character: Character) -> Bool {
        character.unicodeScalars.allSatisfy { (0x3041...0x30FF).contains($0.value) }
    }
}
