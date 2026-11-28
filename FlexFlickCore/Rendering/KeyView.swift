import UIKit

/// キーの表示内容（ラベル解決後）
public struct KeyAppearance: Equatable {
    public var title: String?
    public var symbolName: String?
    public var subTitle: String?
    public var style: KeyStyle
    public var highlighted: Bool
    public var fontSize: CGFloat
    public var cornerRadius: CGFloat
    public var labelOffset: CGPoint
    public var color: RGBAColor?
    public var textColor: RGBAColor?
}

/// 1つのキーの描画。標準キーボードと同じく角丸・下方向の細い影を持つ。
final class KeyView: UIView {
    private let backgroundLayer = CALayer()
    private let titleLabel = UILabel()
    private let subLabel = UILabel()
    private let iconView = UIImageView()
    private var appearance: KeyAppearance?
    private var theme: KeyboardTheme?
    var isPressed = false {
        didSet {
            if oldValue != isPressed { applyColors() }
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        layer.addSublayer(backgroundLayer)
        titleLabel.textAlignment = .center
        titleLabel.adjustsFontSizeToFitWidth = true
        titleLabel.minimumScaleFactor = 0.4
        titleLabel.baselineAdjustment = .alignCenters
        subLabel.textAlignment = .center
        subLabel.adjustsFontSizeToFitWidth = true
        subLabel.minimumScaleFactor = 0.5
        iconView.contentMode = .center
        addSubview(titleLabel)
        addSubview(subLabel)
        addSubview(iconView)
        isAccessibilityElement = true
        accessibilityTraits = .keyboardKey
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(_ appearance: KeyAppearance, theme: KeyboardTheme) {
        let changed = appearance != self.appearance || theme.isDark != self.theme?.isDark || theme.design != self.theme?.design
        self.appearance = appearance
        self.theme = theme
        guard changed else { return }

        let font = theme.font(size: appearance.fontSize)
        titleLabel.font = font
        titleLabel.text = appearance.symbolName == nil ? appearance.title : nil
        subLabel.text = appearance.subTitle
        subLabel.font = theme.font(size: max(8, appearance.fontSize * 0.42))
        subLabel.isHidden = appearance.subTitle == nil
        if let symbol = appearance.symbolName {
            let configuration = UIImage.SymbolConfiguration(pointSize: appearance.fontSize * 0.95, weight: .regular)
            iconView.image = UIImage(systemName: symbol, withConfiguration: configuration) ?? UIImage(systemName: "questionmark", withConfiguration: configuration)
            iconView.isHidden = false
        } else {
            iconView.image = nil
            iconView.isHidden = true
        }
        accessibilityLabel = appearance.title ?? appearance.symbolName
        applyColors()
        setNeedsLayout()
    }

    private func applyColors() {
        guard let appearance, let theme else { return }
        let base: UIColor
        if let custom = appearance.color {
            base = isPressed ? custom.uiColor.withAlphaComponent(custom.alpha * 0.6) : custom.uiColor
        } else {
            base = theme.backgroundColor(for: appearance.style, pressed: isPressed, highlighted: appearance.highlighted)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        backgroundLayer.backgroundColor = base.cgColor
        backgroundLayer.borderWidth = theme.design.borderWidth
        backgroundLayer.borderColor = theme.border.cgColor
        if theme.design.shadowEnabled {
            backgroundLayer.shadowColor = theme.shadow.cgColor
            backgroundLayer.shadowOpacity = 1
            backgroundLayer.shadowOffset = CGSize(width: 0, height: 1)
            backgroundLayer.shadowRadius = 0
        } else {
            backgroundLayer.shadowOpacity = 0
        }
        CATransaction.commit()
        let foreground: UIColor
        if let custom = appearance.textColor {
            foreground = custom.uiColor
        } else if appearance.style == .accent && appearance.highlighted {
            foreground = theme.accentText
        } else {
            foreground = theme.text
        }
        titleLabel.textColor = foreground
        iconView.tintColor = foreground
        subLabel.textColor = foreground.withAlphaComponent(0.6)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let appearance else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        backgroundLayer.frame = bounds
        let radius = min(appearance.cornerRadius, min(bounds.width, bounds.height) / 2)
        backgroundLayer.cornerRadius = radius
        backgroundLayer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: radius).cgPath
        CATransaction.commit()

        let content = bounds.insetBy(dx: 3, dy: 2).offsetBy(dx: appearance.labelOffset.x, dy: appearance.labelOffset.y)
        if appearance.subTitle != nil {
            let titleHeight = content.height * 0.62
            titleLabel.frame = CGRect(x: content.minX, y: content.minY + content.height * 0.06, width: content.width, height: titleHeight)
            subLabel.frame = CGRect(x: content.minX, y: content.minY + titleHeight, width: content.width, height: content.height - titleHeight)
        } else {
            titleLabel.frame = content
        }
        iconView.frame = content
    }
}
