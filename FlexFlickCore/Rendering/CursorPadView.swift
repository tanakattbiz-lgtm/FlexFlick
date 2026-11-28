import UIKit

/// カーソル移動領域の描画。標準キーボードの機能キーと同じ色の、控えめな帯として表示する。
final class CursorPadView: UIView {
    private let iconView = UIImageView()
    private var theme: KeyboardTheme?

    var isActive = false {
        didSet {
            if oldValue != isActive { applyColors() }
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        iconView.contentMode = .center
        addSubview(iconView)
        layer.cornerCurve = .continuous
        isAccessibilityElement = true
        accessibilityLabel = "カーソル移動"
        accessibilityHint = "左右にスワイプするとカーソルが移動します"
        accessibilityTraits = .adjustable
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(theme: KeyboardTheme, settings: CursorPadSettings) {
        self.theme = theme
        let symbol = settings.verticalEnabled ? "arrow.up.and.down.and.arrow.left.and.right" : "arrow.left.and.right"
        let pointSize = min(15, max(9, min(bounds.width, bounds.height) * 0.5))
        iconView.image = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: pointSize, weight: .medium))
        applyColors()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        iconView.frame = bounds
        layer.cornerRadius = min(theme?.design.keyCornerRadius ?? 8, bounds.height / 2, bounds.width / 2)
    }

    private func applyColors() {
        guard let theme else { return }
        backgroundColor = (isActive ? theme.pressedSpecialKey : theme.specialKey).withAlphaComponent(isActive ? 1 : 0.7)
        iconView.tintColor = isActive ? theme.text : theme.subText
    }
}
