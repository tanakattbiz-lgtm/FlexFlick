import Foundation
import UIKit

/// 入力先の文書の抽象化。キーボード拡張では UITextDocumentProxy を、
/// 設定アプリの入力テストでは内部の文字列バッファを使う。
@MainActor
public protocol TextDocument: AnyObject {
    var contextBefore: String { get }
    var contextAfter: String { get }
    var selectedText: String? { get }
    var documentIdentifier: UUID? { get }
    var returnKeyType: UIReturnKeyType { get }
    var keyboardType: UIKeyboardType { get }
    var hasText: Bool { get }
    func insertText(_ text: String)
    func deleteBackward()
    func setMarkedText(_ text: String, selectedRange: NSRange)
    func unmarkText()
    /// UTF-16 単位でカーソルを移動する
    func adjustTextPosition(byCharacterOffset offset: Int)
}

/// UITextDocumentProxy を TextDocument として扱うアダプター
@MainActor
public final class ProxyTextDocument: TextDocument {
    private let proxyProvider: () -> UITextDocumentProxy

    public init(proxy: @escaping () -> UITextDocumentProxy) {
        proxyProvider = proxy
    }

    private var proxy: UITextDocumentProxy { proxyProvider() }

    public var contextBefore: String { proxy.documentContextBeforeInput ?? "" }
    public var contextAfter: String { proxy.documentContextAfterInput ?? "" }
    public var selectedText: String? { proxy.selectedText }
    public var documentIdentifier: UUID? { proxy.documentIdentifier }
    public var returnKeyType: UIReturnKeyType { proxy.returnKeyType ?? .default }
    public var keyboardType: UIKeyboardType { proxy.keyboardType ?? .default }
    public var hasText: Bool { proxy.hasText }

    public func insertText(_ text: String) { proxy.insertText(text) }
    public func deleteBackward() { proxy.deleteBackward() }
    public func setMarkedText(_ text: String, selectedRange: NSRange) { proxy.setMarkedText(text, selectedRange: selectedRange) }
    public func unmarkText() { proxy.unmarkText() }
    public func adjustTextPosition(byCharacterOffset offset: Int) { proxy.adjustTextPosition(byCharacterOffset: offset) }
}

/// メモリ上の文書（入力テスト・ユニットテスト用）。未確定文字列も再現する。
@MainActor
public final class BufferTextDocument: TextDocument {
    /// 確定済みの文字列（カーソル前）
    public private(set) var committedBefore: String
    public private(set) var committedAfter: String
    public private(set) var markedText: String = ""
    public var documentIdentifier: UUID? = UUID()
    public var returnKeyType: UIReturnKeyType = .default
    public var keyboardType: UIKeyboardType = .default
    public var onChange: (() -> Void)?

    public init(text: String = "", after: String = "") {
        committedBefore = text
        committedAfter = after
    }

    /// 表示用の全文
    public var fullText: String { committedBefore + markedText + committedAfter }

    public var contextBefore: String { committedBefore + markedText }
    public var contextAfter: String { committedAfter }
    public var selectedText: String? { nil }
    public var hasText: Bool { !fullText.isEmpty }

    public func insertText(_ text: String) {
        // 未確定文字列がある場合は置き換える（UITextView と同じ挙動）
        markedText = ""
        committedBefore += text
        onChange?()
    }

    public func deleteBackward() {
        if !markedText.isEmpty {
            markedText.removeLast()
        } else if !committedBefore.isEmpty {
            committedBefore.removeLast()
        }
        onChange?()
    }

    public func setMarkedText(_ text: String, selectedRange: NSRange) {
        markedText = text
        onChange?()
    }

    public func unmarkText() {
        committedBefore += markedText
        markedText = ""
        onChange?()
    }

    public func adjustTextPosition(byCharacterOffset offset: Int) {
        unmarkText()
        if offset < 0 {
            var remaining = -offset
            while remaining > 0, let last = committedBefore.last {
                remaining -= last.utf16.count
                committedBefore.removeLast()
                committedAfter = String(last) + committedAfter
            }
        } else {
            var remaining = offset
            while remaining > 0, let first = committedAfter.first {
                remaining -= first.utf16.count
                committedAfter.removeFirst()
                committedBefore.append(first)
            }
        }
        onChange?()
    }

    public func clear() {
        committedBefore = ""
        committedAfter = ""
        markedText = ""
        documentIdentifier = UUID()
        onChange?()
    }
}
