import SwiftUI
import UIKit

struct SettingsView: View {
    @EnvironmentObject private var controller: BackupController

    @State private var manualHost: String = ""
    @State private var manualPort: String = "18923"
    @State private var manualToken: String = ""

    private var appVersionText: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.1"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "v\(short) (\(build))"
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                HStack {
                    Text("设置")
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                    Spacer()
                }

                // LAN Discovery Card
                LiquidGlassCard(cornerRadius: 28, padding: 18) {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Label("局域网自动发现", systemImage: "wifi")
                                .font(.system(size: 14.5, weight: .semibold, design: .rounded))
                            Spacer()
                            if controller.isScanning {
                                ProgressView().scaleEffect(0.85)
                            }
                        }

                        if !controller.discoveredHosts.isEmpty {
                            VStack(spacing: 8) {
                                ForEach(controller.discoveredHosts) { host in
                                    let selected = (host.address == controller.hostAddress && host.port == controller.hostPort)
                                    Button {
                                        Haptics.light()
                                        controller.selectHost(host)
                                        syncManualFields()
                                    } label: {
                                        HStack(spacing: 10) {
                                            Image(systemName: "desktopcomputer")
                                                .foregroundStyle(selected ? .blue : .secondary)
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(host.name)
                                                    .font(.system(size: 14.5, weight: .semibold, design: .rounded))
                                                    .foregroundStyle(.primary)
                                                Text("\(host.address):\(host.port)")
                                                    .font(.system(size: 12, design: .monospaced))
                                                    .foregroundStyle(.secondary)
                                            }
                                            Spacer()
                                            if selected {
                                                Image(systemName: "checkmark.circle.fill")
                                                    .foregroundStyle(.blue)
                                            }
                                        }
                                        .padding(12)
                                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        } else {
                            Text(controller.hostAddress.isEmpty
                                 ? "尚未发现主机，请点击下方重新扫描。"
                                 : "当前连接：\(controller.hostName.isEmpty ? controller.hostAddress : controller.hostName)（\(controller.hostAddress):\(controller.hostPort)）")
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                        }

                        Button {
                            Haptics.medium()
                            Task {
                                await controller.discoverAndAutoConnect()
                                syncManualFields()
                            }
                        } label: {
                            Label(controller.isScanning ? "扫描局域网中..." : "重新扫描局域网", systemImage: "antenna.radiowaves.left.and.right")
                        }
                        .buttonStyle(LiquidGlassButtonStyle(accent: .blue, prominent: true))
                        .disabled(controller.isScanning)
                    }
                }

                // Manual Override Card
                LiquidGlassCard(cornerRadius: 28, padding: 18) {
                    VStack(alignment: .leading, spacing: 12) {
                        Label("手动连接", systemImage: "network")
                            .font(.system(size: 14.5, weight: .semibold, design: .rounded))

                        TextField("主机 IP 或 .local 域名", text: $manualHost)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 11)
                            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                        HStack(spacing: 10) {
                            TextField("端口", text: $manualPort)
                                .keyboardType(.numberPad)
                                .frame(width: 92)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 11)
                                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                            SecureField("访问口令（留空免密）", text: $manualToken)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .padding(.horizontal, 12)
                                .padding(.vertical, 11)
                                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }

                        Button {
                            Haptics.medium()
                            let portVal = Int(manualPort) ?? LanDiscoveryService.defaultWebPort
                            controller.saveManualConnection(address: manualHost, port: portVal, token: manualToken)
                        } label: {
                            Label("保存并连接", systemImage: "checkmark.circle.fill")
                        }
                        .buttonStyle(LiquidGlassButtonStyle(accent: .primary, prominent: false))
                    }
                }

                // Notification Card
                LiquidGlassCard(cornerRadius: 28, padding: 18) {
                    VStack(alignment: .leading, spacing: 12) {
                        Label("通知通道", systemImage: "bell.badge.fill")
                            .font(.system(size: 14.5, weight: .semibold, design: .rounded))

                        HStack {
                            Text("iPhone 原生通知")
                                .font(.system(size: 14))
                            Spacer()
                            Text(notificationStatusLabel)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(controller.notificationStatus == .authorized ? .green : .orange)
                        }

                        GlassHairlineDivider()

                        HStack {
                            Text("电脑端 Bark（备用）")
                                .font(.system(size: 14))
                            Spacer()
                            Text(controller.status?.barkEnabled == true ? "已启用" : "已关闭")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }

                        HStack(spacing: 10) {
                            Button {
                                if controller.notificationStatus == .denied {
                                    if let url = URL(string: UIApplication.openSettingsURLString) {
                                        UIApplication.shared.open(url)
                                    }
                                } else {
                                    Task {
                                        await controller.refreshNotificationPermission(requestIfUndetermined: true)
                                        controller.sendTestLocalNotification()
                                    }
                                }
                            } label: {
                                Label(controller.notificationStatus == .denied ? "前往系统开启" : "测试通知", systemImage: "bell.and.waves.left.and.right")
                            }
                            .buttonStyle(LiquidGlassButtonStyle(accent: .indigo, prominent: false))

                            if controller.status?.barkConfigured == true {
                                Button {
                                    Haptics.light()
                                    Task { await controller.sendTestBackupBark() }
                                } label: {
                                    Label("测试 Bark", systemImage: "paperplane.fill")
                                }
                                .buttonStyle(LiquidGlassButtonStyle(accent: .secondary, prominent: false))
                            }
                        }
                    }
                }

                // About Card (true transparent BrandLogo)
                LiquidGlassCard(cornerRadius: 28, padding: 18) {
                    HStack(spacing: 14) {
                        Image("BrandLogo")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 52, height: 52)
                            .shadow(color: Color.black.opacity(0.16), radius: 8, y: 3)

                        VStack(alignment: .leading, spacing: 3) {
                            Text("备份控制")
                                .font(.system(size: 17, weight: .bold, design: .rounded))
                            Text("版本 \(appVersionText)")
                                .font(.system(size: 13, weight: .medium, design: .monospaced))
                                .foregroundStyle(.secondary)
                            if let pcVer = controller.status?.appVersion {
                                Text("电脑端 v\(pcVer)")
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .onAppear {
            syncManualFields()
            Task { await controller.refreshNotificationPermission(requestIfUndetermined: false) }
        }
    }

    private var notificationStatusLabel: String {
        switch controller.notificationStatus {
        case .authorized, .provisional, .ephemeral: return "已开启"
        case .denied: return "已拒绝"
        default: return "未授权"
        }
    }

    private func syncManualFields() {
        manualHost = controller.hostAddress
        manualPort = "\(controller.hostPort)"
        manualToken = controller.accessToken
    }
}
