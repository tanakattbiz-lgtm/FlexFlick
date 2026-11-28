import CoreGraphics
import Foundation

/// キーボードの配置計算結果。設定アプリのプレビューと実際のキーボードで共通に使う。
public struct KeyboardGeometry: Equatable, Sendable {
    /// キーボード拡張のビュー全体の大きさ（iOS に要求する高さ）
    public var containerSize: CGSize
    /// キーボード本体の表示領域（候補欄＋キー領域）
    public var keyboardRect: CGRect
    public var candidateRect: CGRect
    /// キーを配置する領域
    public var keysRect: CGRect
    /// カーソル移動領域（無効なら nil）
    public var cursorPadRect: CGRect?
    /// 表示領域に収めるため OS の制約に合わせて縮小したか
    public var wasConstrained: Bool
}

public enum LayoutEngine {
    /// 拡張ビューの高さの上限（iOS が受け付ける現実的な範囲）
    public static let maximumContainerHeight: CGFloat = 560

    /// 利用可能な幅からキーボードの位置と大きさを決める。
    /// 固定サイズの場合、画面が広くなっても拡大しない。表示領域を超える場合のみ縮める。
    public static func geometry(
        for frame: KeyboardFrame,
        cursorPad: CursorPadSettings? = nil,
        containerWidth: CGFloat,
        maximumHeight: CGFloat = maximumContainerHeight
    ) -> KeyboardGeometry {
        let availableWidth = max(0, containerWidth - frame.marginLeft - frame.marginRight)
        var constrained = false

        var width: CGFloat
        switch frame.sizeMode {
        case .fixed:
            width = frame.width
        case .ratio:
            width = containerWidth * frame.widthRatio - frame.marginLeft - frame.marginRight
        }
        if width > availableWidth {
            width = availableWidth
            constrained = true
        }
        width = max(width, min(availableWidth, 100))

        var height = CGFloat(frame.effectiveHeight)
        if frame.sizeMode == .ratio, frame.aspectLocked, frame.aspectRatio > 0 {
            height = (width / frame.aspectRatio).clamped(to: CGFloat(KeyboardFrame.heightRange.lowerBound)...CGFloat(KeyboardFrame.heightRange.upperBound))
        }
        let maxKeyboardHeight = max(80, maximumHeight - frame.marginTop - frame.marginBottom)
        if height > maxKeyboardHeight {
            height = maxKeyboardHeight
            constrained = true
        }

        let x: CGFloat
        switch frame.alignment {
        case .left:
            x = frame.marginLeft
        case .right:
            x = containerWidth - frame.marginRight - width
        case .center:
            x = frame.marginLeft + (availableWidth - width) / 2
        case .custom:
            x = frame.marginLeft + (availableWidth - width) * CGFloat(frame.positionX.clamped(to: 0...1))
        }

        let keyboardRect = CGRect(x: max(0, x), y: frame.marginTop, width: width, height: height)
        let candidateHeight = min(CGFloat(frame.candidateBarHeight), height * 0.4)
        let candidateRect = CGRect(x: keyboardRect.minX, y: keyboardRect.minY, width: width, height: candidateHeight)
        var keysRect = CGRect(
            x: keyboardRect.minX + frame.paddingLeft,
            y: candidateRect.maxY + frame.paddingTop,
            width: max(10, width - frame.paddingLeft - frame.paddingRight),
            height: max(10, height - candidateHeight - frame.paddingTop - frame.paddingBottom)
        )
        var cursorPadRect: CGRect?
        // ツールバーに置く場合は候補欄の中に表示するので、キー領域は削らない
        if let cursorPad, cursorPad.enabled, cursorPad.position != .toolbar {
            let split = splitCursorPad(from: keysRect, settings: cursorPad)
            keysRect = split.keys
            cursorPadRect = split.pad
        }
        let containerHeight = (frame.marginTop + height + frame.marginBottom).rounded(.up)
        return KeyboardGeometry(
            containerSize: CGSize(width: containerWidth, height: containerHeight),
            keyboardRect: keyboardRect,
            candidateRect: candidateRect,
            keysRect: keysRect,
            cursorPadRect: cursorPadRect,
            wasConstrained: constrained
        )
    }

    /// キー領域の一辺をカーソル移動領域として切り出す。キーが潰れないよう太さは領域の4割までにする
    static func splitCursorPad(from rect: CGRect, settings: CursorPadSettings) -> (keys: CGRect, pad: CGRect) {
        let gap: CGFloat = 4
        let length = settings.position.isVertical ? rect.width : rect.height
        let size = min(CGFloat(settings.size), length * 0.4)
        let used = size + gap
        switch settings.position {
        case .toolbar, .top:
            return (
                CGRect(x: rect.minX, y: rect.minY + used, width: rect.width, height: rect.height - used),
                CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: size)
            )
        case .bottom:
            return (
                CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height - used),
                CGRect(x: rect.minX, y: rect.maxY - size, width: rect.width, height: size)
            )
        case .left:
            return (
                CGRect(x: rect.minX + used, y: rect.minY, width: rect.width - used, height: rect.height),
                CGRect(x: rect.minX, y: rect.minY, width: size, height: rect.height)
            )
        case .right:
            return (
                CGRect(x: rect.minX, y: rect.minY, width: rect.width - used, height: rect.height),
                CGRect(x: rect.maxX - size, y: rect.minY, width: size, height: rect.height)
            )
        }
    }

    /// グリッド座標のキーを実際の矩形に変換する（キー間隔を差し引いた描画矩形）
    public static func keyRect(for key: KeyDefinition, in layout: KeyLayout, keysRect: CGRect) -> CGRect {
        let cellWidth = keysRect.width / CGFloat(max(layout.columns, 0.1))
        let cellHeight = keysRect.height / CGFloat(max(layout.rows, 0.1))
        let hs = CGFloat(layout.horizontalSpacing) / 2
        let vs = CGFloat(layout.verticalSpacing) / 2
        let rect = CGRect(
            x: keysRect.minX + CGFloat(key.x) * cellWidth + hs,
            y: keysRect.minY + CGFloat(key.y) * cellHeight + vs,
            width: CGFloat(key.width) * cellWidth - hs * 2,
            height: CGFloat(key.height) * cellHeight - vs * 2
        )
        return CGRect(x: rect.minX, y: rect.minY, width: max(1, rect.width), height: max(1, rect.height))
    }

    /// キーのタッチ判定領域（間隔の半分まで広げる）
    public static func hitRect(for key: KeyDefinition, in layout: KeyLayout, keysRect: CGRect) -> CGRect {
        keyRect(for: key, in: layout, keysRect: keysRect)
            .insetBy(dx: -CGFloat(layout.horizontalSpacing) / 2, dy: -CGFloat(layout.verticalSpacing) / 2)
    }

    /// ビュー座標をグリッド座標へ変換する（レイアウトエディター用）
    public static func gridPoint(for point: CGPoint, in layout: KeyLayout, keysRect: CGRect) -> CGPoint {
        let cellWidth = keysRect.width / CGFloat(max(layout.columns, 0.1))
        let cellHeight = keysRect.height / CGFloat(max(layout.rows, 0.1))
        return CGPoint(x: (point.x - keysRect.minX) / cellWidth, y: (point.y - keysRect.minY) / cellHeight)
    }

    public static func cellSize(for layout: KeyLayout, keysRect: CGRect) -> CGSize {
        CGSize(width: keysRect.width / CGFloat(max(layout.columns, 0.1)), height: keysRect.height / CGFloat(max(layout.rows, 0.1)))
    }

    /// 指定座標にあるキー（非表示キーは除く、後ろに描かれたものを優先）
    public static func key(at point: CGPoint, in layout: KeyLayout, keysRect: CGRect) -> KeyDefinition? {
        let visible = layout.keys.filter { !$0.isHidden }
        if let exact = visible.last(where: { keyRect(for: $0, in: layout, keysRect: keysRect).contains(point) }) {
            return exact
        }
        return visible.last { hitRect(for: $0, in: layout, keysRect: keysRect).contains(point) }
    }
}
