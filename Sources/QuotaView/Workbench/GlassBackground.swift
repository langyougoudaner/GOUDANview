import SwiftUI
import AppKit

/// Native macOS 26 Liquid Glass surface for the V5 Calendar Workbench.
/// - `.regular` (default): Apple's exact native NSMenu / popover Liquid Glass
///   with adaptive frosting, strong optical edge warping, and crisp legibility.
/// - `.clear`: ultra-transparent optical glass paired with an optional tint
///   and diagonal specular rim.
struct V5LiquidGlassSurfaceModifier: ViewModifier {
    let cornerRadius: CGFloat
    let reduceTransparency: Bool
    let colorScheme: ColorScheme
    let glassStyle: CalendarGlassStyle
    let glassTintOpacity: Double
    let fallbackTint: Color

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let tint = min(0.75, max(0.0, glassTintOpacity))

        if reduceTransparency {
            content
                .background(Color(nsColor: .windowBackgroundColor), in: shape)
                .glassBorder(cornerRadius: cornerRadius)
                .clipShape(shape)
                .contentShape(shape)
        } else if #available(macOS 26.0, *) {
            switch glassStyle {
            case .regular:
                content
                    .background {
                        shape
                            .fill(Color.white.opacity(0.001))
                            .glassEffect(.regular, in: shape)
                    }
                    .contentShape(shape)
                    .overlay {
                        shape
                            .stroke(
                                colorScheme == .dark
                                    ? Color.black.opacity(0.35)
                                    : Color.black.opacity(0.10),
                                lineWidth: 0.5
                            )
                            .allowsHitTesting(false)
                    }
                    .shadow(
                        color: Color.black.opacity(colorScheme == .dark ? 0.30 : 0.14),
                        radius: 12,
                        x: 0,
                        y: 5
                    )
            case .clear:
                content
                    .background {
                        shape
                            .fill(Color.white.opacity(0.001))
                            .background {
                                if tint > 0 {
                                    if colorScheme == .dark {
                                        shape.fill(Color.black.opacity(tint))
                                    } else {
                                        shape.fill(Color.white.opacity(tint))
                                    }
                                }
                            }
                            .glassEffect(.clear, in: shape)
                    }
                    .contentShape(shape)
                    .overlay {
                        shape
                            .strokeBorder(specularRimGradient, lineWidth: 1.2)
                            .allowsHitTesting(false)
                    }
                    .overlay {
                        shape
                            .stroke(
                                colorScheme == .dark
                                    ? Color.black.opacity(0.45)
                                    : Color.black.opacity(0.14),
                                lineWidth: 0.6
                            )
                            .allowsHitTesting(false)
                    }
                    .shadow(
                        color: Color.black.opacity(colorScheme == .dark ? 0.30 : 0.14),
                        radius: 12,
                        x: 0,
                        y: 5
                    )
            }
        } else {
            content
                .background(.regularMaterial, in: shape)
                .background(fallbackTint, in: shape)
                .glassBorder(cornerRadius: cornerRadius)
                .clipShape(shape)
                .contentShape(shape)
        }
    }

    private var specularRimGradient: LinearGradient {
        if colorScheme == .dark {
            LinearGradient(
                stops: [
                    .init(color: Color.white.opacity(0.44), location: 0.00),
                    .init(color: Color.white.opacity(0.18), location: 0.24),
                    .init(color: Color.white.opacity(0.07), location: 0.50),
                    .init(color: Color.white.opacity(0.14), location: 0.78),
                    .init(color: Color.white.opacity(0.32), location: 1.00)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        } else {
            LinearGradient(
                stops: [
                    .init(color: Color.white.opacity(0.92), location: 0.00),
                    .init(color: Color.white.opacity(0.55), location: 0.28),
                    .init(color: Color.white.opacity(0.24), location: 0.52),
                    .init(color: Color.white.opacity(0.48), location: 0.80),
                    .init(color: Color.white.opacity(0.78), location: 1.00)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }
}

/// Subtle top-lit border that adapts to light/dark for fallback surfaces.
struct GlassBorder: ViewModifier {
    var cornerRadius: CGFloat = 13
    @Environment(\.colorScheme) private var cs

    func body(content: Content) -> some View {
        content
            .background(Color.clear)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        Color.primary.opacity(cs == .dark ? 0.22 : 0.12),
                        lineWidth: 0.75
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(cs == .dark ? 0.26 : 0.62),
                                Color.white.opacity(0.05)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
            )
    }
}

extension View {
    func glassBorder(cornerRadius: CGFloat = 13) -> some View {
        modifier(GlassBorder(cornerRadius: cornerRadius))
    }

    func liquidGlass(cornerRadius: CGFloat = 16) -> some View {
        self.glassBorder(cornerRadius: cornerRadius)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}
