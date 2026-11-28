import UIKit

extension RGBAColor {
    public var uiColor: UIColor {
        UIColor(red: red, green: green, blue: blue, alpha: alpha)
    }

    public init(_ color: UIColor) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        self.init(red: r, green: g, blue: b, alpha: a)
    }
}

/// デザイン設定と外観（ライト/ダーク）から実際の色・フォントを決める
public struct KeyboardTheme {
    public var isDark: Bool
    public var background: UIColor
    public var key: UIColor
    public var specialKey: UIColor
    public var accentKey: UIColor
    public var pressedKey: UIColor
    public var pressedSpecialKey: UIColor
    public var text: UIColor
    public var accentText: UIColor
    public var subText: UIColor
    public var border: UIColor
    public var shadow: UIColor
    public var candidateBackground: UIColor
    public var candidateText: UIColor
    public var candidateSelected: UIColor
    public var guideBackground: UIColor
    public var guideActive: UIColor
    public var design: KeyboardDesign

    /// iPhone 標準キーボードに近い配色
    public init(design: KeyboardDesign, systemIsDark: Bool) {
        self.design = design
        let dark: Bool
        switch design.appearance {
        case .system: dark = systemIsDark
        case .light: dark = false
        case .dark: dark = true
        }
        isDark = dark

        let baseBackground = dark ? RGBAColor.rgb(43, 43, 45) : RGBAColor.rgb(210, 213, 219)
        let baseKey = dark ? RGBAColor.rgb(108, 108, 110) : RGBAColor.rgb(255, 255, 255)
        let baseSpecial = dark ? RGBAColor.rgb(70, 70, 72) : RGBAColor.rgb(171, 177, 187)
        let baseText = dark ? RGBAColor(white: 1) : RGBAColor(white: 0)

        var bg = design.backgroundColor ?? baseBackground
        bg.alpha *= design.backgroundOpacity
        background = bg.uiColor

        func keyColor(_ color: RGBAColor) -> UIColor {
            var c = color
            c.alpha *= design.keyOpacity
            return c.uiColor
        }
        key = keyColor(design.keyColor ?? baseKey)
        specialKey = keyColor(design.specialKeyColor ?? baseSpecial)
        accentKey = keyColor(design.accentKeyColor ?? RGBAColor.rgb(0, 122, 255))
        pressedKey = keyColor(design.pressedKeyColor ?? baseSpecial)
        pressedSpecialKey = keyColor(design.pressedKeyColor ?? baseKey)
        text = (design.textColor ?? baseText).uiColor
        accentText = .white
        subText = text.withAlphaComponent(0.55)
        border = (design.borderColor ?? RGBAColor(white: dark ? 1 : 0, alpha: 0.25)).uiColor
        shadow = dark ? UIColor(white: 0, alpha: 0.55) : UIColor(white: 0, alpha: 0.32)
        candidateBackground = (design.candidateBackgroundColor ?? RGBAColor(white: 0, alpha: 0)).uiColor
        candidateText = text
        candidateSelected = dark ? UIColor(white: 1, alpha: 0.22) : UIColor(white: 1, alpha: 0.9)
        guideBackground = dark ? UIColor(white: 0.35, alpha: 0.97) : UIColor(white: 1, alpha: 0.98)
        guideActive = UIColor(red: 0, green: 122 / 255, blue: 1, alpha: 1)
    }

    public func font(size: CGFloat, weight overrideWeight: UIFont.Weight? = nil) -> UIFont {
        let weight: UIFont.Weight
        switch design.fontWeight {
        case .light: weight = .light
        case .regular: weight = .regular
        case .medium: weight = .medium
        case .semibold: weight = .semibold
        case .bold: weight = .bold
        }
        let base = UIFont.systemFont(ofSize: size, weight: overrideWeight ?? weight)
        let descriptorDesign: UIFontDescriptor.SystemDesign
        switch design.fontDesign {
        case .standard: return base
        case .rounded: descriptorDesign = .rounded
        case .serif: descriptorDesign = .serif
        case .monospaced: descriptorDesign = .monospaced
        }
        guard let descriptor = base.fontDescriptor.withDesign(descriptorDesign) else { return base }
        return UIFont(descriptor: descriptor, size: size)
    }

    public func backgroundColor(for style: KeyStyle, pressed: Bool, highlighted: Bool) -> UIColor {
        switch style {
        case .normal:
            return pressed ? pressedKey : key
        case .special:
            return pressed ? pressedSpecialKey : specialKey
        case .accent:
            if highlighted { return pressed ? accentKey.withAlphaComponent(0.7) : accentKey }
            return pressed ? pressedSpecialKey : specialKey
        }
    }
}
