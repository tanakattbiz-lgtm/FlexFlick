import Foundation

/// 初期プロファイル。開いた状態でも閉じた状態と同程度の固定サイズを保ち、勝手に拡大しない。
public enum DefaultProfiles {
    /// 状態ごとのサイズ・配置
    private struct Size {
        var width: Double
        var height: Double
        var alignment: KeyboardAlignment
        var marginBottom: Double = 0
    }

    private static func profile(name: String, sizes: (DeviceState) -> Size, tweak: (inout StateConfiguration) -> Void = { _ in }) -> KeyboardProfile {
        var states: [DeviceState: StateConfiguration] = [:]
        for state in DeviceState.allCases {
            let size = sizes(state)
            var configuration = StateConfiguration()
            configuration.frame.width = size.width
            configuration.frame.height = size.height
            configuration.frame.alignment = size.alignment
            configuration.frame.positionX = size.alignment == .left ? 0 : (size.alignment == .center ? 0.5 : 1)
            configuration.frame.marginBottom = size.marginBottom
            configuration.frame.aspectRatio = size.width / size.height
            if state.isLandscape {
                configuration.frame.candidateBarHeight = 36
                configuration.design.fontSize = 20
            }
            tweak(&configuration)
            states[state] = configuration
        }
        return KeyboardProfile(name: name, states: states)
    }

    /// 片手用キーボードに近いサイズで右寄せ
    private static func oneHanded(_ alignment: KeyboardAlignment) -> (DeviceState) -> Size {
        { state in
            switch state {
            case .closedPortrait, .openPortrait, .tiltLeft, .tiltRight, .flat: Size(width: 320, height: 262, alignment: alignment)
            case .closedLandscape: Size(width: 340, height: 190, alignment: alignment)
            case .openLandscape, .laptop: Size(width: 350, height: 230, alignment: alignment)
            case .halfOpen, .book: Size(width: 320, height: 240, alignment: alignment)
            }
        }
    }

    public static func standard() -> KeyboardProfile {
        profile(name: "標準", sizes: oneHanded(.right))
    }

    public static func all() -> [KeyboardProfile] {
        [
            standard(),
            profile(name: "右手入力", sizes: oneHanded(.right)) { configuration in
                configuration.frame.width -= 16
                configuration.frame.marginRight = 2
            },
            profile(name: "左手入力", sizes: oneHanded(.left)) { configuration in
                configuration.frame.width -= 16
                configuration.frame.marginLeft = 2
            },
            profile(name: "両手入力", sizes: { state in
                switch state {
                case .closedPortrait, .tiltLeft, .tiltRight, .flat: Size(width: 400, height: 270, alignment: .center)
                case .closedLandscape: Size(width: 520, height: 200, alignment: .center)
                case .openPortrait, .halfOpen, .book: Size(width: 520, height: 280, alignment: .center)
                case .openLandscape, .laptop: Size(width: 560, height: 250, alignment: .center)
                }
            }),
            profile(name: "コンパクト", sizes: { state in
                state.isLandscape
                    ? Size(width: 300, height: 170, alignment: .right)
                    : Size(width: 280, height: 220, alignment: .right)
            }) { configuration in
                configuration.frame.candidateBarHeight = 34
                configuration.design.fontSize = 19
                configuration.layouts.kana.horizontalSpacing = 5
                configuration.layouts.kana.verticalSpacing = 5
            },
            profile(name: "寝ながら入力", sizes: { state in
                state.isLandscape
                    ? Size(width: 380, height: 220, alignment: .center, marginBottom: 8)
                    : Size(width: 340, height: 290, alignment: .center, marginBottom: 12)
            }) { configuration in
                // 指がぶれやすい姿勢向けにフリック判定を少し鈍くする
                configuration.flick.threshold = 28
                configuration.flick.minimumInterval = 0.03
                configuration.design.fontSize = 24
            },
        ]
    }

    public static func phrases() -> [Phrase] {
        [
            Phrase(title: "よろしく", text: "よろしくお願いいたします。"),
            Phrase(title: "ありがとう", text: "ありがとうございます。"),
            Phrase(title: "了解", text: "承知しました。"),
        ]
    }
}
