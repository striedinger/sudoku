import SwiftUI

public enum AppPalette {
    /// Calm Apple-native grouped canvas (#F5F5F7 in light mode, true OLED black in dark mode).
    public static let canvas = Color(
        uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor.black
                : UIColor(red: 245 / 255, green: 245 / 255, blue: 247 / 255, alpha: 1.0)
        }
    )

    public static let cardSurface = Color(
        uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: 28 / 255, green: 28 / 255, blue: 30 / 255, alpha: 1.0)
                : .white
        }
    )

    public static let boardSurface = Color(
        uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: 22 / 255, green: 22 / 255, blue: 24 / 255, alpha: 1.0)
                : .white
        }
    )

    public static let hairline = Color(
        uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor.white.withAlphaComponent(0.10)
                : UIColor.black.withAlphaComponent(0.11)
        }
    )

    public static let boxDivider = Color(
        uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor.white.withAlphaComponent(0.32)
                : UIColor.black.withAlphaComponent(0.42)
        }
    )

    public static let cellPeerTint = Color(
        uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor.white.withAlphaComponent(0.055)
                : UIColor(red: 238 / 255, green: 240 / 255, blue: 246 / 255, alpha: 0.72)
        }
    )

    public static let cellSameDigitTint = Color(
        uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor.systemBlue.withAlphaComponent(0.24)
                : UIColor.systemBlue.withAlphaComponent(0.14)
        }
    )

    public static let cellSelectedTint = Color(
        uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor.systemBlue.withAlphaComponent(0.36)
                : UIColor.systemBlue.withAlphaComponent(0.22)
        }
    )

    public static let cellClearPulseTint = Color(
        uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor.systemBlue.withAlphaComponent(0.44)
                : UIColor.systemBlue.withAlphaComponent(0.28)
        }
    )

    public static let cellConflictTint = Color(
        uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor.systemRed.withAlphaComponent(0.28)
                : UIColor.systemRed.withAlphaComponent(0.16)
        }
    )

    public static let segmentHighlight = Color(
        uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor.white.withAlphaComponent(0.16)
                : UIColor.white
        }
    )
}

/// Batches adjacent Liquid Glass controls into a single iOS 26 `GlassEffectContainer`
/// so mounting a keypad or toolbar avoids creating separate backdrop passes per button.
public struct LiquidGlassGroup<Content: View>: View {
    let spacing: CGFloat
    let content: Content

    public init(spacing: CGFloat = 12, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    public var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content
            }
        } else {
            content
        }
        #else
        content
        #endif
    }
}

/// Applies native iOS 26 Liquid Glass when available, and falls back gracefully
/// to an adaptive light/dark frosted material with a whisper-thin specular rim on iOS 18–25.
public struct LiquidGlassSurface<S: InsettableShape>: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    let shape: S
    let tint: Color?
    let interactive: Bool

    public init(shape: S, tint: Color? = nil, interactive: Bool = true) {
        self.shape = shape
        self.tint = tint
        self.interactive = interactive
    }

    public func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content.glassEffect(resolvedGlass, in: shape)
        } else {
            fallback(content)
        }
        #else
        fallback(content)
        #endif
    }

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    private var resolvedGlass: Glass {
        var glass: Glass = .regular
        if let tint {
            glass = glass.tint(tint)
        }
        if interactive {
            glass = glass.interactive()
        }
        return glass
    }
    #endif

    @ViewBuilder
    private func fallback(_ content: Content) -> some View {
        let isDark = colorScheme == .dark
        content
            .background {
                ZStack {
                    shape.fill(isDark ? .thinMaterial : .ultraThinMaterial)
                    if let tint {
                        shape.fill(tint.opacity(isDark ? 0.28 : 0.18))
                    } else {
                        shape.fill(isDark ? Color.white.opacity(0.06) : Color.white.opacity(0.45))
                    }
                }
            }
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: isDark
                            ? [Color.white.opacity(0.24), Color.white.opacity(0.06)]
                            : [Color.white.opacity(0.88), Color.white.opacity(0.26)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.8
                )
            }
            .shadow(
                color: Color.black.opacity(isDark ? 0.35 : 0.06),
                radius: isDark ? 10 : 8,
                x: 0,
                y: 3
            )
    }
}

public extension View {
    func liquidGlass<S: InsettableShape>(
        in shape: S = Capsule(),
        tint: Color? = nil,
        interactive: Bool = true
    ) -> some View {
        modifier(LiquidGlassSurface(shape: shape, tint: tint, interactive: interactive))
    }
}

/// Subtle, first-party Apple-style tactile press scale for buttons and pills.
public struct TactileScaleButtonStyle: ButtonStyle {
    let pressedScale: CGFloat

    public init(pressedScale: CGFloat = 0.96) {
        self.pressedScale = pressedScale
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressedScale : 1.0)
            .opacity(configuration.isPressed ? 0.92 : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.74), value: configuration.isPressed)
    }
}
