import Foundation

/// 読みから絵文字を探す辞書。
/// azooKey の絵文字辞書（emoji_all_*.txt）を読み込み、読みの前方一致でも引けるようにする。
/// （azooKey 本体は確定後の完全一致でしか絵文字を出さないため、「ごめん」で 🙇 を出すにはこちらで補う）
public struct EmojiDictionary: Sendable {
    /// 読み・語（ひらがな・漢字）と、それに対応する絵文字（辞書の並び順）
    private var entries: [(query: String, emojis: [String])] = []

    public var isEmpty: Bool { entries.isEmpty }

    /// 1行 = 「絵文字 \t 読み,読み,… \t 肌の色違い,…」の形式を読み込む
    public init(text: String) {
        var index: [String: [String]] = [:]
        for line in text.split(whereSeparator: \.isNewline) {
            let columns = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard columns.count >= 2 else { continue }
            let emoji = Self.normalize(String(columns[0]))
            guard !emoji.isEmpty else { continue }
            for query in columns[1].split(separator: ",") where !query.isEmpty {
                index[String(query), default: []].append(emoji)
            }
        }
        // 前方一致を二分探索で引けるよう、読みの順に並べておく
        entries = index.map { ($0.key, $0.value) }.sorted { $0.query < $1.query }
    }

    public init(contentsOf url: URL) {
        self.init(text: (try? String(contentsOf: url, encoding: .utf8)) ?? "")
    }

    /// azooKey に同梱の辞書を読み込む（iOS のバージョンで使える絵文字の範囲が変わる）
    public static func bundled() -> EmojiDictionary {
        guard let url = bundledURL() else { return EmojiDictionary(text: "") }
        return EmojiDictionary(contentsOf: url)
    }

    static func bundledURL() -> URL? {
        let bundleName = "AzooKeyKanakanjiConverter_KanaKanjiConverterModuleWithDefaultDictionary.bundle"
        let fileName: String
        if #available(iOS 18.4, *) {
            fileName = "emoji_all_E16.0.txt"
        } else {
            fileName = "emoji_all_E15.1.txt"
        }
        // アプリ本体・キーボード拡張・テストのどこから呼ばれても見つかるよう、候補を順に探す
        let roots = [Bundle.main.bundleURL, Bundle(for: BundleMarker.self).bundleURL, Bundle.main.bundleURL.deletingLastPathComponent()]
        for root in roots {
            let url = root.appendingPathComponent(bundleName).appendingPathComponent("EmojiDictionary").appendingPathComponent(fileName)
            if FileManager.default.fileExists(atPath: url.path) { return url }
        }
        return nil
    }

    private final class BundleMarker {}

    /// 読み・候補の語に合う絵文字を返す。
    /// 完全一致を優先し、読みが2文字以上なら「ごめん」→「ごめんなさい」のような前方一致も含める。
    public func emojis(reading: String, words: [String] = [], limit: Int) -> [String] {
        guard limit > 0, !entries.isEmpty, !reading.isEmpty else { return [] }
        var results: [String] = []
        func add(_ emojis: [String]) {
            for emoji in emojis where !results.contains(emoji) {
                results.append(emoji)
            }
        }
        if let exact = lookup(reading) { add(exact) }
        for word in words where word != reading {
            if let exact = lookup(word) { add(exact) }
        }
        if reading.count >= 2 {
            var index = lowerBound(reading)
            while index < entries.count, entries[index].query.hasPrefix(reading), results.count < limit {
                add(entries[index].emojis)
                index += 1
            }
        }
        return Array(results.prefix(limit))
    }

    private func lookup(_ query: String) -> [String]? {
        let index = lowerBound(query)
        guard index < entries.count, entries[index].query == query else { return nil }
        return entries[index].emojis
    }

    private func lowerBound(_ query: String) -> Int {
        var low = 0
        var high = entries.count
        while low < high {
            let mid = (low + high) / 2
            if entries[mid].query < query { low = mid + 1 } else { high = mid }
        }
        return low
    }

    /// 辞書の絵文字は末尾に異体字セレクタ（U+FE0F）が重複して付いていることがあるので1つにまとめる
    static func normalize(_ emoji: String) -> String {
        var scalars = Array(emoji.unicodeScalars)
        while scalars.count >= 2, scalars[scalars.count - 1] == "\u{FE0F}", scalars[scalars.count - 2] == "\u{FE0F}" {
            scalars.removeLast()
        }
        return String(String.UnicodeScalarView(scalars))
    }
}
