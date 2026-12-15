import SwiftUI
import UIKit

struct SettingsView: View {
    @EnvironmentObject private var controller: BackupController

    @State private var manualHost: String = ""
    @State private var manualPort: String = "18923"
    @State private var manualToken: String = ""

    private var appVersionText: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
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

                // LAN Auto Discovery Card
                LiquidGlassCard(cornerRadius: 26, padding: 18) {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Label("局域网主机自动发现", systemImage: "wifi")
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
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
                                        HStack {
                                            Image(systemName: "desktopcomputer")
                                                .foregroundStyle(selected ? .blue : .secondary)
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(host.name)
                                                    .font(.system(size: 15, weight: .semibold, design: .rounded))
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
                                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        } else {
                            Text(controller.hostAddress.isEmpty ? "尚未发现主机，请点击下方重新扫描。" : "当前连接：\(controller.hostName.isEmpty ? controller.hostAddress : controller.hostName)（\(controller.hostAddress):\(controller.hostPort)）")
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
                        .buttonStyle(LiquidGlassPillButtonStyle(accent: .blue, prominent: true))
                        .disabled(controller.isScanning)
                    }
                }

                // Manual Connection Card
                LiquidGlassCard(cornerRadius: 26, padding: 18) {
                    VStack(alignment: .leading, spacing: 12) {
                        Label("手动连接（备用）", systemImage: "network")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))

                        TextField("主机 IP 或 .local 域名", text: $manualHost)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                            .padding(12)
                            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                        HStack(spacing: 10) {
                            TextField("端口", text: $manualPort)
                                .keyboardType(.numberPad)
                                .frame(width: 100)
                                .padding(12)
                                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                            SecureField("访问口令（无则留空）", text: $manualToken)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .padding(12)
                                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }

                        Button {
                            Haptics.medium()
                            let portVal = Int(manualPort) ?? LanDiscoveryService.defaultWebPort
                            controller.saveManualConnection(address: manualHost, port: portVal, token: manualToken)
                        } label: {
                            Label("保存并连接", systemImage: "checkmark.circle.fill")
                        }
                        .buttonStyle(LiquidGlassPillButtonStyle(accent: .primary, prominent: false))
                    }
                }

                // Notification Card
                LiquidGlassCard(cornerRadius: 26, padding: 18) {
                    VStack(alignment: .leading, spacing: 12) {
                        Label("通知设置", systemImage: "bell.badge.fill")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))

                        HStack {
                            Text("iPhone 原生通知（默认）")
                                .font(.system(size: 14, weight: .medium))
                            Spacer()
                            Text(notificationStatusLabel)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(controller.notificationStatus == .authorized ? .green : .orange)
                        }

                        HStack {
                            Text("电脑端 Bark 备用推送")
                                .font(.system(size: 14, weight: .medium))
                            Spacer()
                            Text(controller.status?.barkEnabled == true ? "已启用（备用）" : "未启用（默认）")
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
                                Label(controller.notificationStatus == .denied ? "前往系统开启" : "测试 iPhone 通知", systemImage: "bell.and.waves.left.and.right")
                            }
                            .buttonStyle(LiquidGlassPillButtonStyle(accent: .indigo, prominent: false))

                            if controller.status?.barkConfigured == true {
                                Button {
                                    Haptics.light()
                                    Task { await controller.sendTestBackupBark() }
                                } label: {
                                    Label("测试备用 Bark", systemImage: "paperplane.fill")
                                }
                                .buttonStyle(LiquidGlassPillButtonStyle(accent: .secondary, prominent: false))
                            }
                        }

                        Text("提前提醒会通过 iPhone 本地定时通知准时送达，不依赖外网服务器；长按提醒通知可直接推迟备份。")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                }

                // About Card
                LiquidGlassCard(cornerRadius: 26, padding: 18) {
                    HStack(spacing: 14) {
                        Image("BrandLogo")
                            .resizable()
                            .scaledToFill()
                            .frame(width: 54, height: 54)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.45), lineWidth: 0.8)
                            }
                        VStack(alignment: .leading, spacing: 3) {
                            Text("备份控制")
                                .font(.system(size: 17, weight: .bold, design: .rounded))
                            Text("App 版本：\(appVersionText)")
                                .font(.system(size: 13, weight: .medium, design: .monospaced))
                                .foregroundStyle(.secondary)
                            if let pcVer = controller.status?.appVersion {
                                Text("电脑端服务：v\(pcVer)")
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, 112)
        }
        .onAppear {
            syncManualFields()
            Task { await controller.refreshNotificationPermission(requestIfUndetermined: false) }
        }
    }

    private var notificationStatusLabel: String {
        switch controller.notificationStatus {
        case .authorized, .provisional, .ephemeral:
            return "已开启"
        case .denied:
            return "已拒绝"
        default:
            return "未授权"
        }
    }

    private func syncManualFields() {
        manualHost = controller.hostAddress
        manualPort = "\(controller.hostPort)"
        manualToken = controller.accessToken
    }
}
