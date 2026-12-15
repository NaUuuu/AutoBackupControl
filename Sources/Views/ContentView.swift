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
            return .teal
        }
    }

    var body: some View {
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
        .background {
            LiquidGlassBackdrop(tint: ambientTint)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 10) {
                if let toast = controller.toastMessage {
                    toastBanner(message: toast, isError: controller.toastIsError)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                FloatingGlassTabBar(selectedTab: $selectedTab)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
            .padding(.top, 4)
        }
    }

    private func toastBanner(message: String, isError: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(isError ? Color.red : Color.green)
            Text(message)
                .font(.system(size: 13.5, weight: .medium, design: .rounded))
                .foregroundStyle(.primary)
                .lineLimit(2)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background {
            Capsule(style: .continuous)
                .fill(.regularMaterial)
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(Color.white.opacity(0.32), lineWidth: 0.75)
                }
                .shadow(color: Color.black.opacity(0.20), radius: 14, y: 6)
        }
    }
}
