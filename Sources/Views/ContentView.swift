import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var controller: BackupController
    @State private var selectedTab: AppTab = .dashboard

    private var ambientTint: Color {
        switch controller.phase {
        case .rebooting:
            return .orange
        case .offline, .authRequired:
            return .red
        case .searching:
            return .cyan
        case .connected:
            if controller.status?.running == true { return .blue }
            if controller.status?.isDelayed == true { return .orange }
            return .mint
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            LiquidGlassBackdrop(tint: ambientTint)

            Group {
                switch selectedTab {
                case .dashboard:
                    DashboardView()
                case .logs:
                    LogsView()
                case .settings:
                    SettingsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(spacing: 12) {
                if let toast = controller.toastMessage {
                    toastBanner(message: toast, isError: controller.toastIsError)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                FloatingGlassTabBar(selectedTab: $selectedTab)
            }
            .padding(.bottom, 10)
        }
    }

    private func toastBanner(message: String, isError: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(isError ? Color.red : Color.green)
            Text(message)
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.leading)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background {
            Capsule(style: .continuous)
                .fill(.regularMaterial)
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(Color.white.opacity(0.35), lineWidth: 0.8)
                }
                .shadow(color: Color.black.opacity(0.22), radius: 14, y: 6)
        }
        .padding(.horizontal, 24)
    }
}
