import SwiftUI

// MARK: - Liquid Glass
//
// Liquid Glass is the material for the *functional* layer: bars, floating
// buttons, the quick-add pill, partial-height sheets. It refracts a little,
// carries a rim light top and bottom, and is bordered by a dark burn hairline
// rather than a white stroke.
//
// Two facts matter for this build:
//  • iOS 26+ system glass (`glassEffect`) is the ideal path, but referencing it
//    requires an SDK that declares it. The deployment target is iOS 17, so the
//    material path below is the canonical implementation.
//  • The material path follows the same lighting recipe: tone *below* the lens,
//    rim light top and bottom, dark hairline outside, soft shadow, no white
//    border. Reduce Transparency and Increase Contrast are honoured.
//
// This is what the simulator matrix in CI exercises.

// MARK: Material surface

struct GlassShapeBackground<S: InsettableShape>: View {
    var shape: S
    var material: Material
    var tint: Color?

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var scheme

    private var increaseContrast: Bool { contrast == .increased }

    private var tone: Color {
        if let tint {
            return tint.opacity(increaseContrast ? 0.55 : 0.34)
        }
        return scheme == .dark
            ? Color.white.opacity(0.035)
            : Color.white.opacity(0.30)
    }

    var body: some View {
        ZStack {
            if reduceTransparency {
                shape.fill(Color.lumenSurface.opacity(0.985))
            } else {
                shape.fill(material)
                shape.fill(tone)
            }

            // Specular sheen: strongest just under the top edge, gone by
            // the middle. Reads as light entering the bevel.
            shape.fill(
                LinearGradient(
                    stops: [
                        .init(color: .white.opacity(scheme == .dark ? 0.10 : 0.34), location: 0),
                        .init(color: .white.opacity(scheme == .dark ? 0.03 : 0.10), location: 0.28),
                        .init(color: .clear, location: 0.55)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )

            // Rim light: additive top + bottom, faint dispersion tint inside
            // the band only.
            shape.strokeBorder(
                LinearGradient(
                    stops: [
                        .init(color: .white.opacity(scheme == .dark ? 0.42 : 0.80), location: 0),
                        .init(color: .white.opacity(scheme == .dark ? 0.10 : 0.22), location: 0.30),
                        .init(color: .clear, location: 0.52),
                        .init(color: .white.opacity(scheme == .dark ? 0.06 : 0.14), location: 0.78),
                        .init(color: .white.opacity(scheme == .dark ? 0.28 : 0.46), location: 1)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: increaseContrast ? 1.2 : 1
            )

            // Dark burn hairline outside the lit edge.
            shape.strokeBorder(Color.black.opacity(scheme == .dark ? 0.45 : 0.10), lineWidth: 0.5)
                .blendMode(.plusDarker)
                .opacity(reduceTransparency ? 0.4 : 1)
        }
        .shadow(
            color: .black.opacity(scheme == .dark ? 0.42 : 0.10),
            radius: 18,
            x: 0,
            y: 8
        )
        .compositingGroup()
    }
}

extension View {
    /// Applies the Lumen glass treatment. The shape is drawn behind the content
    /// and clipped, so call `.padding()` first and this last.
    func lumenGlass<S: InsettableShape>(
        _ shape: S = Capsule(),
        material: Material = .ultraThinMaterial,
        tint: Color? = nil
    ) -> some View {
        self
            .background(GlassShapeBackground(shape: shape, material: material, tint: tint))
            .clipShape(shape)
    }
}

// MARK: - Glass buttons

/// Press feedback: +2 % growth, 50 ms in, spring out. Reduce Motion keeps the
/// colour change but drops the scale.
struct GlassPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 1.015 : 1)
            .opacity(configuration.isPressed ? 0.94 : 1)
            .animation(
                reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.72),
                value: configuration.isPressed
            )
    }
}

struct GlassCapsuleLabel: View {
    let title: String
    var systemImage: String?
    var tint: Color?
    var prominent = false

    var body: some View {
        HStack(spacing: LumenSpacing.sm) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 15, weight: .semibold))
            }
            Text(title)
                .font(.subheadline.weight(.semibold))
        }
        .foregroundStyle(prominent ? Color.white : Color.lumenInk)
        .padding(.horizontal, LumenSpacing.lg)
        .frame(minHeight: 44)
        .lumenGlass(
            Capsule(),
            material: prominent ? .thinMaterial : .ultraThinMaterial,
            tint: prominent ? (tint ?? .lumenAccent) : tint
        )
        .contentShape(Capsule())
    }
}

/// The one tinted control on a screen: a primary action.
struct GlassProminentButtonStyle: ButtonStyle {
    var tint: Color = .lumenAccent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, LumenSpacing.xl)
            .frame(minHeight: 50)
            .lumenGlass(Capsule(), material: .thinMaterial, tint: tint)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1)
            .animation(
                reduceMotion ? .easeOut(duration: 0.12) : .spring(response: 0.22, dampingFraction: 0.75),
                value: configuration.isPressed
            )
            .contentShape(Capsule())
    }
}

/// Liquid-glass capsule for in-content actions: material face, tinted burn,
/// specular rim top and bottom, and a spring that compresses the whole shape
/// while held. Reduce Motion keeps the tint change but drops the travel.
struct LiquidGlassButtonStyle: ButtonStyle {
    enum Level {
        case primary, secondary, quiet
    }

    var level: Level = .secondary
    var tint: Color = .lumenAccent
    var height: CGFloat = 50

    func makeBody(configuration: Configuration) -> some View {
        LiquidGlassButtonFace(
            configuration: configuration,
            level: level,
            tint: tint,
            height: height
        )
    }
}

private struct LiquidGlassButtonFace: View {
    let configuration: ButtonStyleConfiguration
    let level: LiquidGlassButtonStyle.Level
    let tint: Color
    let height: CGFloat

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var pressed: Bool { configuration.isPressed && isEnabled }

    private var foreground: Color {
        switch level {
        case .primary: return .white
        case .secondary: return .lumenInk
        case .quiet: return tint
        }
    }

    var body: some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(foreground)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: height)
            .background {
                ZStack {
                    Capsule().fill(.ultraThinMaterial)
                    switch level {
                    case .primary:
                        Capsule().fill(tint.opacity(0.92))
                    case .secondary:
                        Capsule().fill(Color.lumenSurface.opacity(0.30))
                    case .quiet:
                        Capsule().fill(tint.opacity(0.10))
                    }
                    Capsule().fill(
                        LinearGradient(
                            stops: [
                                .init(color: .white.opacity(level == .primary ? 0.42 : 0.30), location: 0),
                                .init(color: .clear, location: 0.48),
                                .init(color: .white.opacity(0.10), location: 1)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    Capsule().strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: .white.opacity(0.78), location: 0),
                                .init(color: .clear, location: 0.50),
                                .init(color: .white.opacity(0.34), location: 1)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
                    Capsule().strokeBorder(Color.black.opacity(0.10), lineWidth: 0.5)
                }
            }
            .clipShape(Capsule())
            .shadow(
                color: .black.opacity(pressed ? 0.08 : 0.15),
                radius: pressed ? 6 : 16,
                x: 0,
                y: pressed ? 2 : 8
            )
            .scaleEffect(pressed && !reduceMotion ? 0.955 : 1)
            .brightness(pressed ? -0.03 : 0)
            .animation(
                reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.62),
                value: pressed
            )
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(Capsule())
    }
}

struct GlassIconButton: View {
    let systemName: String
    var tint: Color = .lumenInk
    var accessibilityLabel: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(GlassPressStyle())
        .accessibilityLabel(accessibilityLabel)
    }
}

/// Floating action button used for "quick add" above the tab bar.
struct GlassFloatingButton: View {
    var systemName: String = "plus"
    var accessibilityLabel: String
    var action: () -> Void

    var body: some View {
        Button {
            LumenHaptic.light()
            action()
        } label: {
            Image(systemName: systemName)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(Color.lumenInk)
                .frame(width: 56, height: 56)
                .lumenGlass(Circle(), material: .ultraThinMaterial)
                .contentShape(Circle())
        }
        .buttonStyle(GlassPressStyle())
        .accessibilityLabel(accessibilityLabel)
    }
}

// MARK: - Sheet surface
//
// Partial-height sheets are the only place a large glass face is allowed. Full
// height sheets stay opaque so text never sits on a moving backdrop.

struct GlassSheetSurface<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .background(.ultraThinMaterial)
            .overlay(alignment: .top) {
                LinearGradient(
                    colors: [.white.opacity(0.35), .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 1)
                .accessibilityHidden(true)
            }
    }
}
