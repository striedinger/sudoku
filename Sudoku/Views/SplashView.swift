import SwiftUI

struct SplashView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var settled = false

    var body: some View {
        ZStack {
            AppPalette.canvas.ignoresSafeArea()

            VStack(spacing: 22) {
                emblem
                    .scaleEffect(settled || reduceMotion ? 1.0 : 0.96)

                Text("Sudoku")
                    .font(.system(size: 28, weight: .semibold, design: .default))
                    .tracking(-0.4)
                    .foregroundStyle(.primary)
            }
        }
        .onAppear {
            guard !reduceMotion else {
                settled = true
                return
            }
            withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) {
                settled = true
            }
        }
    }

    private var emblem: some View {
        let glyphs: [Int: String] = [0: "5", 2: "3", 4: "9", 6: "7", 8: "1"]

        return VStack(spacing: 0) {
            ForEach(0..<3, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<3, id: \.self) { col in
                        let idx = row * 3 + col
                        let isCenter = idx == 4
                        ZStack {
                            if isCenter {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color.accentColor)
                                    .padding(3)
                            }
                            if let glyph = glyphs[idx] {
                                Text(glyph)
                                    .font(.system(size: 16, weight: isCenter ? .semibold : .medium))
                                    .foregroundStyle(isCenter ? Color.white : Color.primary)
                            }
                        }
                        .frame(width: 32, height: 32)
                    }
                }
            }
        }
        .overlay {
            Canvas { context, size in
                let step = size.width / 3
                var path = Path()
                for i in 1...2 {
                    let offset = CGFloat(i) * step
                    path.move(to: CGPoint(x: offset, y: 0))
                    path.addLine(to: CGPoint(x: offset, y: size.height))
                    path.move(to: CGPoint(x: 0, y: offset))
                    path.addLine(to: CGPoint(x: size.width, y: offset))
                }
                context.stroke(path, with: .color(AppPalette.hairline), lineWidth: 0.8)
            }
            .allowsHitTesting(false)
        }
        .frame(width: 96, height: 96)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .liquidGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous), interactive: false)
    }
}
