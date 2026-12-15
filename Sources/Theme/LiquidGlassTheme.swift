import SwiftUI

// MARK: - iOS 27 Liquid Glass Visual System

struct LiquidGlassBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    let tint: Color

    var body: some View {
        ZStack {
            (scheme == .dark ? Color(red: 0.04, green: 0.05, blue: 0.09) : Color(red: 0.94, green: 0.96, blue: 0.99))
                .ignoresSafeArea()

            // Primary ambient luminous orb
            Circle()
                .fill(tint.opacity(scheme == .dark ? 0.34 : 0.22))
                .frame(width: 380, height: 380)
                .blur(radius: 95)
                .offset(x: -110, y: -260)

            // Secondary cool refractive orb
            Circle()
                .fill(Color.cyan.opacity(scheme == .dark ? 0.22 : 0.18))
                .frame(width: 340, height: 340)
                .blur(radius: 90)
                .offset(x: 150, y: -60)

            // Lower depth glow
            Circle()
                .fill(Color.indigo.opacity(scheme == .dark ? 0.24 : 0.12))
                .frame(width: 360, height: 360)
                .blur(radius: 100)
                .offset(x: -80, y: 310)
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.9), value: tint)
    }
}

struct LiquidGlassCard<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    let cornerRadius: CGFloat
    let padding: CGFloat
    @ViewBuilder let content: () -> Content

    init(cornerRadius: CGFloat = 26, padding: CGFloat = 18, @ViewBuilder content: @escaping () -> Content) {
        self.cornerRadius = cornerRadius
        self.padding = padding
        self.content = content
    }

    var body: some View {
        content()
            .padding(padding)
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(.ultraThinMaterial)

                    // Subtle top specular refraction sheen
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(scheme == .dark ? 0.14 : 0.55),
                                    Color.white.opacity(scheme == .dark ? 0.02 : 0.12),
                                    Color.clear
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(scheme == .dark ? 0.34 : 0.85),
                                Color.white.opacity(scheme == .dark ? 0.08 : 0.28),
                                Color.white.opacity(scheme == .dark ? 0.16 : 0.45)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.85
                    )
            }
            .shadow(
                color: Color.black.opacity(scheme == .dark ? 0.38 : 0.07),
                radius: 20,
                x: 0,
                y: 10
            )
    }
}

struct LiquidGlassPillButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    let accent: Color
    let prominent: Bool

    init(accent: Color = .blue, prominent: Bool = false) {
        self.accent = accent
        self.prominent = prominent
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold, design: .rounded))
            .foregroundStyle(prominent ? Color.white : (accent == .primary ? Color.primary : accent))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .padding(.horizontal, 12)
            .background {
                ZStack {
                    if prominent {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [accent.opacity(0.95), accent.opacity(0.76)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    } else {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(.thinMaterial)
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(accent.opacity(scheme == .dark ? 0.16 : 0.11))
                    }
                    // Specular gloss top edge
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color.white.opacity(prominent ? 0.28 : 0.22), Color.clear],
                                startPoint: .top,
                                endPoint: .center
                            )
                        )
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(
                        Color.white.opacity(prominent ? 0.35 : (scheme == .dark ? 0.18 : 0.55)),
                        lineWidth: 0.75
                    )
            }
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .opacity(configuration.isPressed ? 0.88 : 1.0)
            .animation(.spring(response: 0.25, dampingFraction: 0.75), value: configuration.isPressed)
    }
}

struct GlassStatusChip: View {
    @Environment(\.colorScheme) private var scheme
    let icon: String
    let title: String
    let value: String
    let tint: Color

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .background(tint.opacity(scheme == .dark ? 0.20 : 0.14), in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.ultraThinMaterial)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(scheme == .dark ? 0.14 : 0.45), lineWidth: 0.7)
        }
    }
}

struct FloatingGlassTabBar: View {
    @Environment(\.colorScheme) private var scheme
    @Binding var selectedTab: AppTab
    @Namespace private var tabNamespace

    var body: some View {
        HStack(spacing: 6) {
            ForEach(AppTab.allCases) { tab in
                let active = selectedTab == tab
                Button {
                    Haptics.light()
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) {
                        selectedTab = tab
                    }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 16, weight: .semibold))
                        Text(tab.title)
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(active ? Color.primary : Color.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background {
                        if active {
                            Capsule(style: .continuous)
                                .fill(.regularMaterial)
                                .overlay {
                                    Capsule(style: .continuous)
                                        .fill(Color.white.opacity(scheme == .dark ? 0.14 : 0.55))
                                }
                                .overlay {
                                    Capsule(style: .continuous)
                                        .strokeBorder(Color.white.opacity(scheme == .dark ? 0.30 : 0.85), lineWidth: 0.8)
                                }
                                .shadow(color: Color.black.opacity(scheme == .dark ? 0.25 : 0.08), radius: 8, y: 3)
                                .matchedGeometryEffect(id: "ACTIVE_GLASS_TAB", in: tabNamespace)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(6)
        .background {
            Capsule(style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(scheme == .dark ? 0.32 : 0.85),
                                    Color.white.opacity(scheme == .dark ? 0.10 : 0.35)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.85
                        )
                }
                .shadow(color: Color.black.opacity(scheme == .dark ? 0.45 : 0.12), radius: 22, y: 10)
        }
        .padding(.horizontal, 24)
    }
}
