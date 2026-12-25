import Foundation

/// Describes a completed row, column, 3×3 box, or all-9 digit clear for tiered visual celebrations.
public struct ClearCelebrationEvent: Equatable, Sendable {
    public let id: UUID
    public let originIndex: Int
    public let indices: Set<Int>
    public let unitCount: Int
    public let clearedDigit: Bool

    public var isMajor: Bool {
        unitCount >= 2 || clearedDigit
    }

    public init(
        id: UUID = UUID(),
        originIndex: Int,
        indices: Set<Int>,
        unitCount: Int,
        clearedDigit: Bool
    ) {
        self.id = id
        self.originIndex = originIndex
        self.indices = indices
        self.unitCount = unitCount
        self.clearedDigit = clearedDigit
    }
}

#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

/// Refined Apple-system celebration palette that looks crisp on both light and OLED dark canvases.
private enum CelebrationPalette {
    static let colors: [Color] = [
        Color(red: 0.00, green: 0.48, blue: 1.00), // System Blue
        Color(red: 0.20, green: 0.78, blue: 0.96), // System Cyan
        Color(red: 0.35, green: 0.34, blue: 0.84), // System Indigo
        Color(red: 0.00, green: 0.78, blue: 0.65), // System Mint
        Color(red: 1.00, green: 0.62, blue: 0.04), // System Amber
        Color(red: 1.00, green: 0.22, blue: 0.37)  // System Coral/Pink
    ]
}

// MARK: - Tier 1 & Tier 2: Board Clear Sparkles & Mini-Confetti

private struct MiniParticle: Sendable {
    let startX: Double   // normalized 0...1 on board
    let startY: Double
    let vx: Double       // points/sec
    let vy: Double
    let size: Double
    let spin: Double
    let colorIndex: Int
    let isRibbon: Bool
    let delay: Double
    let lifetime: Double
}

/// Lightweight single-Canvas overlay for row/column/box (Tier 1) and combo/all-9-digit (Tier 2) clears.
/// Automatically stops ticking after ~0.85s so idle GPU/CPU cost is strictly zero.
struct BoardCelebrationBurstView: View {
    let event: ClearCelebrationEvent?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var activeEventID: UUID?
    @State private var startDate: Date = .distantPast
    @State private var particles: [MiniParticle] = []
    @State private var originNormalized: CGPoint = CGPoint(x: 0.5, y: 0.5)
    @State private var isMajorBurst = false
    @State private var stopTask: Task<Void, Never>?

    private let duration: TimeInterval = 0.85

    var body: some View {
        Group {
            if activeEventID != nil, !reduceMotion {
                TimelineView(.animation) { timeline in
                    let elapsed = timeline.date.timeIntervalSince(startDate)
                    Canvas { context, size in
                        guard elapsed >= 0, elapsed <= duration else { return }
                        drawBurst(in: &context, size: size, elapsed: elapsed)
                    }
                }
                .allowsHitTesting(false)
            }
        }
        .onChange(of: event?.id) { _, _ in
            guard let event, !reduceMotion else { return }
            trigger(event)
        }
    }

    private func trigger(_ event: ClearCelebrationEvent) {
        stopTask?.cancel()
        let oRow = event.originIndex / 9
        let oCol = event.originIndex % 9
        originNormalized = CGPoint(
            x: (Double(oCol) + 0.5) / 9.0,
            y: (Double(oRow) + 0.5) / 9.0
        )
        isMajorBurst = event.isMajor
        particles = buildParticles(for: event)
        startDate = Date()
        activeEventID = event.id

        stopTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(880))
            guard !Task.isCancelled else { return }
            if activeEventID == event.id {
                activeEventID = nil
                particles = []
            }
        }
    }

    private func buildParticles(for event: ClearCelebrationEvent) -> [MiniParticle] {
        var result: [MiniParticle] = []
        let sortedIndices = event.indices.sorted()
        let oRow = event.originIndex / 9
        let oCol = event.originIndex % 9

        // Subtle luminous sparks along every cleared cell, staggered outward from origin
        let sparksPerCell = event.isMajor ? 2 : 1
        for idx in sortedIndices {
            let r = idx / 9
            let c = idx % 9
            let dist = Double(abs(r - oRow) + abs(c - oCol))
            let baseDelay = min(0.18, dist * 0.022)
            let nx = (Double(c) + 0.5) / 9.0
            let ny = (Double(r) + 0.5) / 9.0

            for _ in 0..<sparksPerCell {
                let angle = Double.random(in: 0..<(2 * .pi))
                let speed = Double.random(in: event.isMajor ? 45...115 : 28...72)
                result.append(MiniParticle(
                    startX: nx,
                    startY: ny,
                    vx: cos(angle) * speed,
                    vy: sin(angle) * speed - 18,
                    size: Double.random(in: event.isMajor ? 3.5...6.0 : 2.5...4.2),
                    spin: Double.random(in: -8...8),
                    colorIndex: event.isMajor ? Int.random(in: 0..<CelebrationPalette.colors.count) : 0,
                    isRibbon: event.isMajor && Bool.random(),
                    delay: baseDelay,
                    lifetime: Double.random(in: 0.42...0.64)
                ))
            }
        }

        // Extra radial pop from the exact completed cell on Tier 2 combos / all-9 digit clears
        if event.isMajor {
            let nx = (Double(oCol) + 0.5) / 9.0
            let ny = (Double(oRow) + 0.5) / 9.0
            for i in 0..<18 {
                let angle = (Double(i) / 18.0) * 2.0 * .pi + Double.random(in: -0.15...0.15)
                let speed = Double.random(in: 85...165)
                result.append(MiniParticle(
                    startX: nx,
                    startY: ny,
                    vx: cos(angle) * speed,
                    vy: sin(angle) * speed - 35,
                    size: Double.random(in: 4.0...7.0),
                    spin: Double.random(in: -10...10),
                    colorIndex: i % CelebrationPalette.colors.count,
                    isRibbon: true,
                    delay: 0.0,
                    lifetime: Double.random(in: 0.52...0.78)
                ))
            }
        }

        return result
    }

    private func drawBurst(in context: inout GraphicsContext, size: CGSize, elapsed: TimeInterval) {
        // Expanding accent halo ring from the completed cell
        let ringProgress = min(1.0, elapsed / (isMajorBurst ? 0.46 : 0.34))
        if ringProgress < 1.0 {
            let eased = 1.0 - pow(1.0 - ringProgress, 3.0)
            let radius = (isMajorBurst ? 110.0 : 56.0) * eased
            let center = CGPoint(x: originNormalized.x * size.width, y: originNormalized.y * size.height)
            let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
            let alpha = (1.0 - ringProgress) * (isMajorBurst ? 0.55 : 0.35)
            context.stroke(
                Path(ellipseIn: rect),
                with: .color(Color.accentColor.opacity(alpha)),
                lineWidth: isMajorBurst ? 2.5 : 1.5
            )
        }

        // Particles
        let gravity = 220.0
        for p in particles {
            let t = elapsed - p.delay
            guard t >= 0, t <= p.lifetime else { continue }
            let progress = t / p.lifetime
            let alpha = progress < 0.7 ? 1.0 : (1.0 - (progress - 0.7) / 0.3)
            let drag = 1.0 - 0.32 * progress
            let x = p.startX * size.width + p.vx * t * drag
            let y = p.startY * size.height + p.vy * t * drag + 0.5 * gravity * t * t
            let color = CelebrationPalette.colors[p.colorIndex].opacity(alpha * 0.92)

            if p.isRibbon {
                var copy = context
                copy.translateBy(x: x, y: y)
                copy.rotate(by: .radians(p.spin * t))
                let scaleY = max(0.25, abs(cos(p.spin * t * 1.4)))
                let rect = CGRect(x: -p.size * 0.65, y: -p.size * 0.32 * scaleY, width: p.size * 1.3, height: p.size * 0.64 * scaleY)
                copy.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: .color(color))
            } else {
                let s = p.size * (1.0 - 0.35 * progress)
                let rect = CGRect(x: x - s * 0.5, y: y - s * 0.5, width: s, height: s)
                context.fill(Path(ellipseIn: rect), with: .color(color))
            }
        }
    }
}

// MARK: - Tier 3: Grand Finale Fireworks & Confetti Shower

private struct FireworkBurst: Sendable {
    let launchDelay: Double
    let centerX: Double     // normalized 0...1
    let centerY: Double     // normalized 0...1
    let primaryColorIndex: Int
    let secondaryColorIndex: Int
    let sparks: [FireworkSpark]
}

private struct FireworkSpark: Sendable {
    let angle: Double
    let speed: Double
    let size: Double
    let useSecondary: Bool
    let twinklePhase: Double
}

private struct ConfettiPiece: Sendable {
    let startX: Double      // normalized 0...1
    let delay: Double
    let fallSpeed: Double
    let swayAmplitude: Double
    let swayFrequency: Double
    let swayPhase: Double
    let spinSpeed: Double
    let tumbleSpeed: Double
    let width: Double
    let height: Double
    let colorIndex: Int
    let isCircle: Bool
}

/// Full-screen single-Canvas Fireworks + 3D-tumbling Confetti celebration on puzzle completion.
/// Runs cleanly at 120Hz for 3.8s and stops automatically for zero idle overhead.
struct GrandFinaleCelebrationView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var startDate = Date()
    @State private var isPlaying = true
    @State private var fireworks: [FireworkBurst] = []
    @State private var confetti: [ConfettiPiece] = []

    private let totalDuration: TimeInterval = 3.8

    var body: some View {
        Group {
            if reduceMotion {
                // Serene static luminous halo for Reduce Motion users
                RadialGradient(
                    colors: [Color.accentColor.opacity(0.22), .clear],
                    center: .center,
                    startRadius: 20,
                    endRadius: 260
                )
                .ignoresSafeArea()
            } else if isPlaying {
                TimelineView(.animation) { timeline in
                    let elapsed = timeline.date.timeIntervalSince(startDate)
                    Canvas { context, size in
                        guard elapsed >= 0, elapsed <= totalDuration else { return }
                        drawFireworks(in: &context, size: size, elapsed: elapsed)
                        drawConfetti(in: &context, size: size, elapsed: elapsed)
                    }
                    .ignoresSafeArea()
                }
            }
        }
        .allowsHitTesting(false)
        .onAppear {
            guard !reduceMotion else { return }
            startDate = Date()
            fireworks = Self.makeFireworks()
            confetti = Self.makeConfetti()
            isPlaying = true
        }
        .task {
            guard !reduceMotion else { return }
            try? await Task.sleep(for: .milliseconds(3850))
            isPlaying = false
        }
    }

    private func drawFireworks(in context: inout GraphicsContext, size: CGSize, elapsed: TimeInterval) {
        let burstLifetime = 1.25
        let gravity = 155.0

        for burst in fireworks {
            let t = elapsed - burst.launchDelay
            guard t >= 0, t <= burstLifetime else { continue }
            let progress = t / burstLifetime
            let cx = burst.centerX * size.width
            let cy = burst.centerY * size.height

            // Soft core flash on ignition
            if progress < 0.22 {
                let flashAlpha = (1.0 - progress / 0.22) * 0.45
                let r = 10.0 + progress * 140.0
                let flashRect = CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)
                context.fill(
                    Path(ellipseIn: flashRect),
                    with: .color(CelebrationPalette.colors[burst.primaryColorIndex].opacity(flashAlpha))
                )
            }

            // Radial firework sparks with comet trails & twinkle
            let drag = 1.0 - 0.45 * progress
            let fade = progress < 0.55 ? 1.0 : max(0, 1.0 - (progress - 0.55) / 0.45)

            for spark in burst.sparks {
                let vx = cos(spark.angle) * spark.speed
                let vy = sin(spark.angle) * spark.speed
                let x = cx + vx * t * drag
                let y = cy + vy * t * drag + 0.5 * gravity * t * t

                // Trail tail slightly behind current position
                let tPrev = max(0, t - 0.055)
                let dragPrev = 1.0 - 0.45 * (tPrev / burstLifetime)
                let px = cx + vx * tPrev * dragPrev
                let py = cy + vy * tPrev * dragPrev + 0.5 * gravity * tPrev * tPrev

                let twinkle = 0.72 + 0.28 * sin(elapsed * 22.0 + spark.twinklePhase)
                let colorIdx = spark.useSecondary ? burst.secondaryColorIndex : burst.primaryColorIndex
                let baseColor = CelebrationPalette.colors[colorIdx]

                var trail = Path()
                trail.move(to: CGPoint(x: px, y: py))
                trail.addLine(to: CGPoint(x: x, y: y))
                context.stroke(
                    trail,
                    with: .color(baseColor.opacity(fade * 0.52 * twinkle)),
                    style: StrokeStyle(lineWidth: spark.size * 0.75, lineCap: .round)
                )

                let dotSize = spark.size * (1.0 - 0.3 * progress)
                let dotRect = CGRect(x: x - dotSize * 0.5, y: y - dotSize * 0.5, width: dotSize, height: dotSize)
                context.fill(Path(ellipseIn: dotRect), with: .color(baseColor.opacity(fade * twinkle)))
            }
        }
    }

    private func drawConfetti(in context: inout GraphicsContext, size: CGSize, elapsed: TimeInterval) {
        let fadeStart = totalDuration - 0.85
        let globalFade = elapsed > fadeStart ? max(0, 1.0 - (elapsed - fadeStart) / 0.85) : 1.0

        for piece in confetti {
            let t = elapsed - piece.delay
            guard t >= 0 else { continue }

            let y = -24.0 + piece.fallSpeed * t + 18.0 * t * t
            guard y < size.height + 30 else { continue }

            let sway = sin(t * piece.swayFrequency + piece.swayPhase) * piece.swayAmplitude
            let x = piece.startX * size.width + sway
            let color = CelebrationPalette.colors[piece.colorIndex].opacity(0.9 * globalFade)

            var copy = context
            copy.translateBy(x: x, y: y)
            copy.rotate(by: .radians(piece.spinSpeed * t))
            let tumble = max(0.22, abs(cos(piece.tumbleSpeed * t)))

            if piece.isCircle {
                let r = piece.width * 0.5
                copy.fill(Path(ellipseIn: CGRect(x: -r, y: -r * tumble, width: r * 2, height: r * 2 * tumble)), with: .color(color))
            } else {
                let rect = CGRect(
                    x: -piece.width * 0.5,
                    y: -piece.height * 0.5 * tumble,
                    width: piece.width,
                    height: piece.height * tumble
                )
                copy.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(color))
            }
        }
    }

    private static func makeFireworks() -> [FireworkBurst] {
        let specs: [(delay: Double, x: Double, y: Double, c1: Int, c2: Int)] = [
            (0.05, 0.24, 0.24, 0, 1),
            (0.32, 0.76, 0.20, 4, 5),
            (0.62, 0.50, 0.16, 3, 0),
            (0.95, 0.30, 0.30, 2, 1),
            (1.22, 0.72, 0.28, 5, 4)
        ]

        return specs.map { spec in
            let sparkCount = 26
            let sparks: [FireworkSpark] = (0..<sparkCount).map { i in
                let baseAngle = (Double(i) / Double(sparkCount)) * 2.0 * .pi
                return FireworkSpark(
                    angle: baseAngle + Double.random(in: -0.1...0.1),
                    speed: Double.random(in: 75...165),
                    size: Double.random(in: 2.6...4.4),
                    useSecondary: i % 3 == 0,
                    twinklePhase: Double.random(in: 0...(2 * .pi))
                )
            }
            return FireworkBurst(
                launchDelay: spec.delay,
                centerX: spec.x,
                centerY: spec.y,
                primaryColorIndex: spec.c1,
                secondaryColorIndex: spec.c2,
                sparks: sparks
            )
        }
    }

    private static func makeConfetti() -> [ConfettiPiece] {
        (0..<85).map { i in
            ConfettiPiece(
                startX: Double.random(in: 0.04...0.96),
                delay: Double.random(in: 0.0...0.95),
                fallSpeed: Double.random(in: 145...265),
                swayAmplitude: Double.random(in: 14...38),
                swayFrequency: Double.random(in: 2.2...4.5),
                swayPhase: Double.random(in: 0...(2 * .pi)),
                spinSpeed: Double.random(in: -5.5...5.5),
                tumbleSpeed: Double.random(in: 3.5...7.5),
                width: Double.random(in: 6.5...10.5),
                height: Double.random(in: 4.0...7.0),
                colorIndex: i % CelebrationPalette.colors.count,
                isCircle: i % 5 == 0
            )
        }
    }
}
#endif
