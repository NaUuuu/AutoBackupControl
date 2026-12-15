import SwiftUI

// MARK: - iOS 27 Liquid Glass Design System

struct LiquidGlassBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    let tint: Color

    var body: some View {
        GeometryReader { geo in
            ZStack {
                (scheme == .dark
                    ? Color(red: 0.035, green: 0.043, blue: 0.075)
                    : Color(red: 0.945, green: 0.957, blue: 0.985))

                Circle()
                    .fill(tint.opacity(scheme == .dark ? 0.28 : 0.16))
                    .frame(width: geo.size.width * 0.9, height: geo.size.width * 0.9)
                    .blur(radius: 90)
                    .position(x: geo.size.width * 0.18, y: geo.size.height * 0.12)

                Circle()
                    .fill(Color.cyan.opacity(scheme == .dark ? 0.16 : 0.14))
                    .frame(width: geo.size.width * 0.85, height: geo.size.width * 0.85)
                    .blur(radius: 95)
                    .position(x: geo.size.width * 0.88, y: geo.size.height * 0.34)

                Circle()
                    .fill(Color.indigo.opacity(scheme == .dark ? 0.22 : 0.10))
                    .frame(width: geo.size.width * 0.95, height: geo.size.width * 0.95)
                    .blur(radius: 105)
                    .position(x: geo.size.width * 0.30, y: geo.size.height * 0.88)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.8), value: tint)
    }
}

struct LiquidGlassCard<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    let cornerRadius: CGFloat
    let padding: CGFloat
    @ViewBuilder let content: () -> Content

    init(cornerRadius: CGFloat = 28, padding: CGFloat = 20, @ViewBuilder content: @escaping () -> Content) {
        self.cornerRadius = cornerRadius
        self.padding = padding
        self.content = content
    }

    var body: some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(.ultraThinMaterial)

                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(scheme == .dark ? 0.11 : 0.58),
                                    Color.white.opacity(scheme == .dark ? 0.02 : 0.15),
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
                                Color.white.opacity(scheme == .dark ? 0.28 : 0.90),
                                Color.white.opacity(scheme == .dark ? 0.06 : 0.32),
                                Color.white.opacity(scheme == .dark ? 0.14 : 0.50)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.8
                    )
            }
            .shadow(
                color: Color.black.opacity(scheme == .dark ? 0.36 : 0.06),
                radius: 22,
                x: 0,
                y: 10
            )
    }
}

struct LiquidGlassButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    let accent: Color
    let prominent: Bool
    let compact: Bool

    init(accent: Color = .blue, prominent: Bool = false, compact: Bool = false) {
        self.accent = accent
        self.prominent = prominent
        self.compact = compact
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: compact ? 14 : 15, weight: .semibold, design: .rounded))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .foregroundStyle(prominent ? Color.white : (accent == .primary ? Color.primary : accent))
            .frame(maxWidth: .infinity)
            .padding(.vertical, compact ? 11 : 13.5)
            .padding(.horizontal, compact ? 8 : 14)
            .background {
                ZStack {
                    if prominent {
                        Capsule(style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [accent.opacity(0.95), accent.opacity(0.75)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    } else {
                        Capsule(style: .continuous)
                            .fill(.thinMaterial)
                        Capsule(style: .continuous)
                            .fill(accent.opacity(scheme == .dark ? 0.14 : 0.10))
                    }
                    Capsule(style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color.white.opacity(prominent ? 0.26 : 0.20), Color.clear],
                                startPoint: .top,
                                endPoint: .center
                            )
                        )
                }
            }
            .overlay {
                Capsule(style: .continuous)
                    .strokeBorder(
                        Color.white.opacity(prominent ? 0.34 : (scheme == .dark ? 0.16 : 0.65)),
                        lineWidth: 0.75
                    )
            }
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .opacity(configuration.isPressed ? 0.88 : 1.0)
            .animation(.spring(response: 0.24, dampingFraction: 0.78), value: configuration.isPressed)
    }
}

struct GlassMetricItem: View {
    @Environment(\.colorScheme) private var scheme
    let icon: String
    let label: String
    let value: String
    let tint: Color

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(tint.opacity(scheme == .dark ? 0.18 : 0.12), in: Circle())

            VStack(alignment: .leading, spacing: 1.5) {
                Text(label)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(value)
                    .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
        }
    }
}

struct GlassHairlineDivider: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Rectangle()
            .fill(Color.primary.opacity(scheme == .dark ? 0.10 : 0.08))
            .frame(height: 0.6)
    }
}

struct FloatingGlassTabBar: View {
    @Environment(\.colorScheme) private var scheme
    @Binding var selectedTab: AppTab
    @Namespace private var tabNamespace

    var body: some View {
        HStack(spacing: 4) {
            ForEach(AppTab.allCases) { tab in
                let active = selectedTab == tab
                Button {
                    Haptics.light()
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                        selectedTab = tab
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 15, weight: .semibold))
                        Text(tab.title)
                            .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(active ? Color.primary : Color.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background {
                        if active {
                            Capsule(style: .continuous)
                                .fill(.regularMaterial)
                                .overlay {
                                    Capsule(style: .continuous)
                                        .fill(Color.white.opacity(scheme == .dark ? 0.15 : 0.68))
                                }
                                .overlay {
                                    Capsule(style: .continuous)
                                        .strokeBorder(Color.white.opacity(scheme == .dark ? 0.28 : 0.90), lineWidth: 0.75)
                                }
                                .shadow(color: Color.black.opacity(scheme == .dark ? 0.24 : 0.07), radius: 8, y: 3)
                                .matchedGeometryEffect(id: "ACTIVE_GLASS_TAB", in: tabNamespace)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(5)
        .frame(maxWidth: 300)
        .background {
            Capsule(style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(scheme == .dark ? 0.30 : 0.90),
                                    Color.white.opacity(scheme == .dark ? 0.08 : 0.40)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.85
                        )
                }
                .shadow(color: Color.black.opacity(scheme == .dark ? 0.44 : 0.11), radius: 22, y: 10)
        }
    }
}
