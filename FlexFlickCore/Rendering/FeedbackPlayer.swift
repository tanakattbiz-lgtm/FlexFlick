import AudioToolbox
import AVFoundation
import UIKit

/// 入力時の振動と効果音。
/// キーボード拡張では、フルアクセスが許可されていない場合 iOS により無効化されることがある。
@MainActor
final class FeedbackPlayer {
    private var impact: UIImpactFeedbackGenerator?
    private let selection = UISelectionFeedbackGenerator()
    private var player: AVAudioPlayer?
    private var settings = FlickSettings()

    func apply(_ settings: FlickSettings) {
        self.settings = settings
        if settings.hapticsEnabled, impact == nil {
            impact = UIImpactFeedbackGenerator(style: .light)
        }
        if settings.soundEnabled, !settings.useSystemClickSound, player == nil {
            player = try? AVAudioPlayer(data: Self.clickSound())
            player?.prepareToPlay()
        }
    }

    func prepare() {
        impact?.prepare()
    }

    func prepareCursorTick() {
        selection.prepare()
    }

    /// カーソルが動いたときの軽い振動（標準キーボードのトラックパッド操作に近いもの）
    func cursorTick() {
        selection.selectionChanged()
        selection.prepare()
    }

    func play(_ kind: FeedbackKind) {
        if settings.hapticsEnabled {
            impact?.impactOccurred(intensity: CGFloat(settings.hapticIntensity.clamped(to: 0.05...1)))
        }
        guard settings.soundEnabled else { return }
        if settings.useSystemClickSound {
            // 標準キーボードと同じシステム音（音量は端末の設定に従う）
            let soundID: SystemSoundID
            switch kind {
            case .character: soundID = 1104
            case .delete: soundID = 1155
            case .modifier: soundID = 1156
            }
            AudioServicesPlaySystemSound(soundID)
        } else if let player {
            player.volume = Float(settings.soundVolume)
            player.currentTime = 0
            player.play()
        }
    }

    /// 音量調整用の短いクリック音（WAV）を生成する
    private static func clickSound() -> Data {
        let sampleRate = 44_100
        let count = sampleRate / 50
        var samples = [Int16](repeating: 0, count: count)
        for i in 0..<count {
            let t = Double(i) / Double(sampleRate)
            let envelope = exp(-t * 400)
            samples[i] = Int16(envelope * sin(2 * .pi * 2_400 * t) * Double(Int16.max) * 0.6)
        }
        var data = Data()
        func append<T>(_ value: T) {
            withUnsafeBytes(of: value) { data.append(contentsOf: $0) }
        }
        let byteCount = count * 2
        data.append(contentsOf: Array("RIFF".utf8))
        append(UInt32(36 + byteCount).littleEndian)
        data.append(contentsOf: Array("WAVEfmt ".utf8))
        append(UInt32(16).littleEndian)
        append(UInt16(1).littleEndian)
        append(UInt16(1).littleEndian)
        append(UInt32(sampleRate).littleEndian)
        append(UInt32(sampleRate * 2).littleEndian)
        append(UInt16(2).littleEndian)
        append(UInt16(16).littleEndian)
        data.append(contentsOf: Array("data".utf8))
        append(UInt32(byteCount).littleEndian)
        samples.forEach { append($0.littleEndian) }
        return data
    }
}
