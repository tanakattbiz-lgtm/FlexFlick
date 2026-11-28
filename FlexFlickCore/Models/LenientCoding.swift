import Foundation

/// 設定データの前方・後方互換性のためのデコード補助。
/// キーが存在しない・型が合わない場合は既定値を返すため、
/// 将来フィールドが増減しても既存の設定ファイルを読み込める。
extension KeyedDecodingContainer {
    func value<T: Decodable>(_ key: Key, default defaultValue: @autoclosure () -> T) -> T {
        (try? decodeIfPresent(T.self, forKey: key)) ?? defaultValue()
    }

    func optionalValue<T: Decodable>(_ key: Key) -> T? {
        (try? decodeIfPresent(T.self, forKey: key)) ?? nil
    }
}

/// 配列の要素ごとに寛容にデコードする。壊れた要素だけを捨てて残りを生かす。
struct LenientArray<Element: Decodable>: Decodable {
    var elements: [Element]

    init(elements: [Element]) {
        self.elements = elements
    }

    init(from decoder: Decoder) throws {
        var container = try decoder.unkeyedContainer()
        var result: [Element] = []
        while !container.isAtEnd {
            if let element = try? container.decode(Element.self) {
                result.append(element)
            } else {
                // 読み飛ばすために任意の値としてデコードする
                _ = try? container.decode(AnyDecodable.self)
            }
        }
        elements = result
    }
}

private struct AnyDecodable: Decodable {
    init(from decoder: Decoder) throws {}
}

extension Comparable {
    public func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}

extension Double {
    /// NaN や無限大を既定値に置き換えてから範囲に収める
    func sanitized(_ range: ClosedRange<Double>, fallback: Double) -> Double {
        guard isFinite else { return fallback }
        return clamped(to: range)
    }
}
