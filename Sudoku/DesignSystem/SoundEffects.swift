import Foundation

#if canImport(AVFoundation) && canImport(UIKit)
import AVFoundation

/// Synthesizes whisper-soft procedural Apple-style tactile tones in memory
/// using `.ambient` audio session so the hardware Mute switch is always respected.
@MainActor
public enum SoundEffects {
    public static var isEnabled: Bool = true

    private static var players: [String: AVAudioPlayer] = [:]
    private static var sessionConfigured = false
    private static var isPreparing = false

    private static let presets: [(key: String, notes: [(Double, Double, Double, Double)])] = [
        ("tap", [(880, 0.0, 0.024, 0.10)]),
        ("toggle", [(660, 0.0, 0.018, 0.08)]),
        ("mistake", [(210, 0.0, 0.07, 0.14), (165, 0.055, 0.09, 0.14)]),
        ("clearSingle", [(783.99, 0.0, 0.14, 0.14), (1046.50, 0.065, 0.22, 0.16)]),
        ("clearMulti", [(783.99, 0.0, 0.14, 0.14), (987.77, 0.06, 0.16, 0.15), (1318.51, 0.12, 0.28, 0.17)]),
        ("win", [
            (523.25, 0.00, 0.22, 0.14),
            (659.25, 0.07, 0.24, 0.15),
            (783.99, 0.14, 0.26, 0.15),
            (1046.50, 0.21, 0.42, 0.18)
        ])
    ]

    /// Synthesizes all WAV buffers and configures the audio session off the main thread
    /// so cold launch is never blocked by `mediaserverd` IPC or PCM math.
    public static func prepare() {
        guard !isPreparing, players.isEmpty else { return }
        isPreparing = true
        let specs = presets

        Task.detached(priority: .utility) {
            try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [.mixWithOthers])

            var built: [(String, Data)] = []
            built.reserveCapacity(specs.count)
            for spec in specs {
                built.append((spec.key, synthesizeWAV(notes: spec.notes)))
            }

            await MainActor.run {
                sessionConfigured = true
                for (key, wav) in built where players[key] == nil {
                    if let created = try? AVAudioPlayer(data: wav) {
                        created.prepareToPlay()
                        players[key] = created
                    }
                }
                isPreparing = false
            }
        }
    }

    public static func tapKey() {
        play("tap", notes: [(880, 0.0, 0.024, 0.10)])
    }

    public static func toggleAction() {
        play("toggle", notes: [(660, 0.0, 0.018, 0.08)])
    }

    public static func mistake() {
        play("mistake", notes: [(210, 0.0, 0.07, 0.14), (165, 0.055, 0.09, 0.14)])
    }

    public static func unitCleared(comboCount: Int, clearedAllOfDigit: Bool) {
        if comboCount >= 2 || clearedAllOfDigit {
            play("clearMulti", notes: [(783.99, 0.0, 0.14, 0.14), (987.77, 0.06, 0.16, 0.15), (1318.51, 0.12, 0.28, 0.17)])
        } else {
            play("clearSingle", notes: [(783.99, 0.0, 0.14, 0.14), (1046.50, 0.065, 0.22, 0.16)])
        }
    }

    public static func puzzleComplete() {
        play("win", notes: [
            (523.25, 0.00, 0.22, 0.14),
            (659.25, 0.07, 0.24, 0.15),
            (783.99, 0.14, 0.26, 0.15),
            (1046.50, 0.21, 0.42, 0.18)
        ])
    }

    private static func configureSessionIfNeeded() {
        guard !sessionConfigured else { return }
        sessionConfigured = true
        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [.mixWithOthers])
    }

    private static func play(_ key: String, notes: [(Double, Double, Double, Double)]) {
        guard isEnabled else { return }
        if let audioPlayer = players[key] {
            audioPlayer.currentTime = 0
            audioPlayer.play()
            return
        }
        configureSessionIfNeeded()
        let wav = synthesizeWAV(notes: notes)
        guard let created = try? AVAudioPlayer(data: wav) else { return }
        created.prepareToPlay()
        players[key] = created
        created.play()
    }

    /// Generates a 16-bit mono PCM WAV buffer for soft sine-bell notes with smooth exponential decay.
    private nonisolated static func synthesizeWAV(notes: [(freq: Double, start: Double, duration: Double, amp: Double)]) -> Data {
        let sampleRate = 22_050
        let totalDuration = notes.map { $0.start + $0.duration }.max() ?? 0.1
        let sampleCount = max(1, Int(totalDuration * Double(sampleRate)))
        var buffer = [Float](repeating: 0, count: sampleCount)

        for note in notes {
            let startIdx = Int(note.start * Double(sampleRate))
            let noteSamples = Int(note.duration * Double(sampleRate))
            let attackSamples = max(1, Int(0.004 * Double(sampleRate)))

            for i in 0..<noteSamples {
                let idx = startIdx + i
                guard idx < sampleCount else { break }
                let t = Double(i) / Double(sampleRate)
                let progress = Double(i) / Double(max(1, noteSamples))
                let attack = i < attackSamples ? Double(i) / Double(attackSamples) : 1.0
                let decay = exp(-progress * 5.2)
                let fundamental = sin(2.0 * .pi * note.freq * t)
                let overtone = 0.18 * sin(2.0 * .pi * (note.freq * 2.0) * t)
                buffer[idx] += Float(note.amp * attack * decay * (fundamental + overtone))
            }
        }

        // Convert to 16-bit PCM WAV
        var pcm = Data(capacity: 44 + sampleCount * 2)
        let dataSize = UInt32(sampleCount * 2)
        let chunkSize = UInt32(36 + dataSize)

        pcm.append("RIFF".data(using: .ascii)!)
        pcm.append(withUnsafeBytes(of: chunkSize.littleEndian) { Data($0) })
        pcm.append("WAVE".data(using: .ascii)!)
        pcm.append("fmt ".data(using: .ascii)!)
        pcm.append(withUnsafeBytes(of: UInt32(16).littleEndian) { Data($0) })
        pcm.append(withUnsafeBytes(of: UInt16(1).littleEndian) { Data($0) })      // PCM
        pcm.append(withUnsafeBytes(of: UInt16(1).littleEndian) { Data($0) })      // Mono
        pcm.append(withUnsafeBytes(of: UInt32(sampleRate).littleEndian) { Data($0) })
        pcm.append(withUnsafeBytes(of: UInt32(sampleRate * 2).littleEndian) { Data($0) })
        pcm.append(withUnsafeBytes(of: UInt16(2).littleEndian) { Data($0) })
        pcm.append(withUnsafeBytes(of: UInt16(16).littleEndian) { Data($0) })
        pcm.append("data".data(using: .ascii)!)
        pcm.append(withUnsafeBytes(of: dataSize.littleEndian) { Data($0) })

        var int16Samples = [Int16](repeating: 0, count: sampleCount)
        for i in 0..<sampleCount {
            let clamped = max(-1.0, min(1.0, buffer[i]))
            int16Samples[i] = Int16(clamped * Float(Int16.max)).littleEndian
        }
        int16Samples.withUnsafeBytes { pcm.append(contentsOf: $0) }
        return pcm
    }
}
#else
@MainActor
public enum SoundEffects {
    public static var isEnabled: Bool = true
    public static func prepare() {}
    public static func tapKey() {}
    public static func toggleAction() {}
    public static func mistake() {}
    public static func unitCleared(comboCount: Int, clearedAllOfDigit: Bool) {}
    public static func puzzleComplete() {}
}
#endif
