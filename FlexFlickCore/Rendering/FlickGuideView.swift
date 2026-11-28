import UIKit

/// フリックガイド。押したキーの周囲に各方向の文字を表示し、選択中の方向を強調する。
final class FlickGuideView: UIView {
    private var cells: [FlickDirection: UILabel] = [:]

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        for direction in FlickDirection.allCases {
            let label = UILabel()
            label.textAlignment = .center
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.4
            label.layer.masksToBounds = true
            label.isHidden = true
            addSubview(label)
            cells[direction] = label
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// - Parameters:
    ///   - keyRect: 押しているキーの矩形（このビューの座標系）
    ///   - labels: 方向ごとの表示文字（空なら非表示）
    ///   - active: 選択中の方向
    ///   - showAll: すべての方向を表示する（長押し時）。false なら選択中の方向だけを表示
    func show(keyRect: CGRect, labels: [FlickDirection: String], active: FlickDirection, showAll: Bool, scale: CGFloat, theme: KeyboardTheme, fontSize: CGFloat) {
        let size = CGSize(width: keyRect.width * scale, height: keyRect.height * scale)
        let center = CGPoint(x: keyRect.midX, y: keyRect.midY)
        let offsets: [FlickDirection: CGPoint] = [
            .center: .zero,
            .left: CGPoint(x: -keyRect.width, y: 0),
            .right: CGPoint(x: keyRect.width, y: 0),
            .up: CGPoint(x: 0, y: -keyRect.height),
            .down: CGPoint(x: 0, y: keyRect.height),
        ]
        for direction in FlickDirection.allCases {
            guard let label = cells[direction] else { continue }
            let text = labels[direction] ?? ""
            let visible = !text.isEmpty && (showAll || direction == active)
            label.isHidden = !visible
            guard visible else { continue }
            let offset = offsets[direction] ?? .zero
            var frame = CGRect(
                x: center.x + offset.x - size.width / 2,
                y: center.y + offset.y - size.height / 2,
                width: size.width,
                height: size.height
            )
            // 画面外にはみ出さないように内側へ寄せる
            frame.origin.x = min(max(frame.minX, 0), max(0, bounds.width - frame.width))
            frame.origin.y = min(max(frame.minY, 0), max(0, bounds.height - frame.height))
            label.frame = frame
            label.text = text
            label.font = theme.font(size: fontSize * (direction == active ? 1.15 : 1))
            label.layer.cornerRadius = min(theme.design.keyCornerRadius + 2, size.height / 2)
            let isActive = direction == active
            label.backgroundColor = isActive ? theme.guideActive : theme.guideBackground
            label.textColor = isActive ? .white : theme.text
        }
        isHidden = false
    }

    func hide() {
        isHidden = true
        cells.values.forEach { $0.isHidden = true }
    }
}
