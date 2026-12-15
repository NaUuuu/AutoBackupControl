import SwiftUI

struct DashboardView: View {
    @EnvironmentObject private var controller: BackupController

    @State private var customTime: Date = Calendar.current.date(bySettingHour: 3, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var timeInitialized = false
    @State private var tokenInput = ""

    @State private var showSkipConfirm = false
    @State private var showRunNowConfirm = false
    @State private var showRebootConfirm = false

    private var canControl: Bool {
        controller.phase == .connected && controller.status?.running == false && !controller.isBusy
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                headerBar

                if case .rebooting(let startedAt) = controller.phase {
                    rebootingCard(startedAt: startedAt)
                }

                if controller.phase == .authRequired {
                    authCard
                } else if case .offline(let reason) = controller.phase, controller.status == nil {
                    offlineCard(reason: reason)
                } else if controller.phase == .searching && controller.status == nil {
                    searchingCard
                } else {
                    heroScheduleCard
                    delayCard
                    powerCard
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .refreshable {
            await controller.bootstrapConnection()
        }
        .onChange(of: controller.status?.nextRun) { newVal in
            guard !timeInitialized, let s = newVal, let d = DateFormatting.parseServerDate(s) else { return }
            customTime = d.addingTimeInterval(3600)
            timeInitialized = true
        }
        .alert("跳过今晚备份？", isPresented: $showSkipConfirm) {
            Button("取消", role: .cancel) {}
            Button("确认跳过今晚", role: .destructive) {
                Task { await controller.skipTonight() }
            }
        } message: {
            Text("本次备份将直接推迟到明天的常规时间，今晚不会卸载加密盘或关机。")
        }
        .alert("立即执行一轮备份？", isPresented: $showRunNowConfirm) {
            Button("取消", role: .cancel) {}
            Button("立即执行", role: .destructive) {
                Task { await controller.runNow() }
            }
        } message: {
            Text("将立即强制卸载加密盘、备份镜像并启动批处理同步，同步完成后将按主机设置自动关机。")
        }
        .alert("二次确认：重启电脑", isPresented: $showRebootConfirm) {
            Button("取消", role: .cancel) {}
            Button("确认重启电脑", role: .destructive) {
                Task { await controller.rebootHost(force: false) }
            }
        } message: {
            let name = controller.hostName.isEmpty ? controller.hostAddress : controller.hostName
            Text("确定要重启主机「\(name)」吗？\n\n重启期间局域网服务将短暂中断；重启完成后后台服务会自动恢复，并向 iPhone 发送重启成功通知。")
        }
    }

    // MARK: - Minimalist Header

    private var headerBar: some View {
        HStack(spacing: 12) {
            Image("BrandLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 42, height: 42)
                .shadow(color: Color.black.opacity(0.16), radius: 8, y: 3)

            VStack(alignment: .leading, spacing: 2) {
                Text(controller.hostName.isEmpty ? "备份控制" : controller.hostName)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Text(controller.hostAddress.isEmpty ? "局域网自动发现" : "\(controller.hostAddress):\(controller.hostPort)")
                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            statusPill

            Button {
                Haptics.light()
                Task { await controller.bootstrapConnection() }
            } label: {
                Image(systemName: controller.isScanning ? "antenna.radiowaves.left.and.right" : "arrow.clockwise")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 34, height: 34)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.28), lineWidth: 0.7))
            }
            .buttonStyle(.plain)
        }
    }

    private var statusPill: some View {
        let info: (String, Color) = {
            switch controller.phase {
            case .searching: return ("搜索中", .cyan)
            case .rebooting: return ("重启中", .orange)
            case .authRequired: return ("需口令", .red)
            case .offline: return ("离线", .red)
            case .connected:
                if controller.status?.running == true { return ("执行中", .blue) }
                if controller.status?.isSkipped == true { return ("已跳过", .orange) }
                if controller.status?.isDelayed == true { return ("已推迟", .orange) }
                return ("等待中", .green)
            }
        }()

        return HStack(spacing: 5) {
            Circle().fill(info.1).frame(width: 6.5, height: 6.5)
            Text(info.0)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(info.1)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(info.1.opacity(0.32), lineWidth: 0.75))
    }

    // MARK: - Rebooting Banner

    private func rebootingCard(startedAt: Date) -> some View {
        TimelineView(.periodic(from: startedAt, by: 1)) { ctx in
            let elapsed = max(0, Int(ctx.date.timeIntervalSince(startedAt)))
            LiquidGlassCard(cornerRadius: 24, padding: 16) {
                HStack(spacing: 14) {
                    ProgressView().tint(.orange)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("正在等待电脑重启恢复...")
                            .font(.system(size: 15.5, weight: .bold, design: .rounded))
                        Text("已等待 \(elapsed) 秒 · 恢复上线后将推送成功通知")
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    // MARK: - Hero Schedule Card

    private var heroScheduleCard: some View {
        LiquidGlassCard(cornerRadius: 28, padding: 20) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .center) {
                    Text("下次自动备份")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                    Spacer()
                    if let st = controller.status, st.isDelayed {
                        Text(st.isSkipped ? "已跳过今晚" : "原计划 \(st.defaultRunTime) · 仅本次")
                            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Color.orange.opacity(0.15), in: Capsule())
                    }
                }

                if let st = controller.status {
                    if st.running {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("正在执行备份")
                                .font(.system(size: 32, weight: .bold, design: .rounded))
                            ProgressView(value: st.progressPercent >= 0 ? Double(st.progressPercent) / 100.0 : 0.0)
                                .tint(.blue)
                                .scaleEffect(x: 1, y: 1.7, anchor: .center)
                            Text(st.progressText.isEmpty ? "正在执行备份步骤，完成后自动关机" : st.progressText)
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        let nextDate = DateFormatting.parseServerDate(st.nextRun)
                        VStack(alignment: .leading, spacing: 10) {
                            Text(nextDate.map(DateFormatting.relativeDayAndTime) ?? st.nextRun)
                                .font(.system(size: 40, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)

                            HStack(spacing: 8) {
                                HStack(spacing: 5) {
                                    Image(systemName: "timer")
                                        .font(.system(size: 12.5, weight: .semibold))
                                    Text(DateFormatting.formatCountdown(seconds: controller.liveRemainSeconds))
                                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                                        .monospacedDigit()
                                }
                                .foregroundStyle(.blue)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Color.blue.opacity(0.12), in: Capsule())

                                Spacer()

                                Text(st.nextRun)
                                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    GlassHairlineDivider()

                    // Clean borderless 2x2 metric grid inside the hero glass surface
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 14) {
                        GlassMetricItem(
                            icon: "externaldrive.fill",
                            label: "加密卷",
                            value: st.mountedDrives.isEmpty ? "未挂载" : "已挂载 \(st.mountedDrives.joined(separator: " "))",
                            tint: st.mountedDrives.isEmpty ? .secondary : .teal
                        )
                        GlassMetricItem(
                            icon: "bell.badge.fill",
                            label: "提前提醒",
                            value: st.remindBeforeMinutes > 0 ? "提前 \(st.remindBeforeMinutes) 分钟" : "已关闭",
                            tint: st.remindBeforeMinutes > 0 ? .indigo : .secondary
                        )
                        GlassMetricItem(
                            icon: "bolt.shield.fill",
                            label: "开机自启",
                            value: autostartLabel(st.autostartMode),
                            tint: st.autostartMode == "boot" ? .green : .orange
                        )
                        GlassMetricItem(
                            icon: "desktopcomputer",
                            label: "已开机",
                            value: DateFormatting.formatUptime(seconds: st.uptimeSeconds ?? 0),
                            tint: .cyan
                        )
                    }
                }
            }
        }
    }

    // MARK: - Delay Controls Card

    private var delayCard: some View {
        LiquidGlassCard(cornerRadius: 28, padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("推迟本次备份")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                    Spacer()
                    Text("次日自动恢复原计划")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }

                // Sleek 4-column quick delay capsule strip
                HStack(spacing: 8) {
                    delayQuickButton("+30分", minutes: 30, prominent: true)
                    delayQuickButton("+1时", minutes: 60, prominent: true)
                    delayQuickButton("+2时", minutes: 120, prominent: false)
                    delayQuickButton("+3时", minutes: 180, prominent: false)
                }

                GlassHairlineDivider()

                // Custom time selector row
                HStack(spacing: 10) {
                    Label("指定时间", systemImage: "clock")
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)

                    Spacer()

                    DatePicker("目标时间", selection: $customTime, displayedComponents: .hourAndMinute)
                        .labelsHidden()
                        .datePickerStyle(.compact)

                    Button {
                        Haptics.medium()
                        Task { await controller.delayToTime(customTime) }
                    } label: {
                        Text("设定")
                    }
                    .buttonStyle(LiquidGlassButtonStyle(accent: .blue, prominent: false, compact: true))
                    .frame(width: 72)
                    .disabled(!canControl)
                }

                // Skip & Restore row
                HStack(spacing: 10) {
                    Button {
                        Haptics.light()
                        showSkipConfirm = true
                    } label: {
                        Label("跳过今晚", systemImage: "forward.end.fill")
                    }
                    .buttonStyle(LiquidGlassButtonStyle(accent: .orange, prominent: false))
                    .disabled(!canControl)

                    Button {
                        Haptics.medium()
                        Task { await controller.restorePlan() }
                    } label: {
                        Label("恢复原计划", systemImage: "arrow.uturn.backward")
                    }
                    .buttonStyle(LiquidGlassButtonStyle(accent: .green, prominent: false))
                    .disabled(!canControl || controller.status?.isDelayed != true)
                }
            }
        }
    }

    private func delayQuickButton(_ title: String, minutes: Int, prominent: Bool) -> some View {
        Button {
            Haptics.medium()
            Task { await controller.delayByMinutes(minutes) }
        } label: {
            Text(title)
        }
        .buttonStyle(LiquidGlassButtonStyle(accent: prominent ? .blue : .indigo, prominent: prominent, compact: true))
        .disabled(!canControl)
    }

    // MARK: - Power & Immediate Actions Card

    private var powerCard: some View {
        LiquidGlassCard(cornerRadius: 28, padding: 18) {
            VStack(alignment: .leading, spacing: 12) {
                Text("主机电源与任务")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))

                HStack(spacing: 10) {
                    Button {
                        Haptics.warning()
                        showRebootConfirm = true
                    } label: {
                        Label("重启电脑", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(LiquidGlassButtonStyle(accent: .orange, prominent: true))
                    .disabled(!canControl)

                    Button {
                        Haptics.warning()
                        showRunNowConfirm = true
                    } label: {
                        Label("立即备份", systemImage: "bolt.fill")
                    }
                    .buttonStyle(LiquidGlassButtonStyle(accent: .red, prominent: false))
                    .disabled(!canControl)
                }
            }
        }
    }

    // MARK: - Empty / Connecting / Auth States

    private var searchingCard: some View {
        LiquidGlassCard(cornerRadius: 28, padding: 28) {
            VStack(spacing: 14) {
                ProgressView().scaleEffect(1.2)
                Text("正在自动发现局域网主机...")
                    .font(.system(size: 16.5, weight: .semibold, design: .rounded))
                Text("请保持 iPhone 与电脑在同一 Wi-Fi 下，并允许本地网络权限。")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
        }
    }

    private func offlineCard(reason: String) -> some View {
        LiquidGlassCard(cornerRadius: 28, padding: 24) {
            VStack(spacing: 14) {
                Image(systemName: "wifi.exclamationmark")
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundStyle(.orange)
                Text("暂未连接到电脑端")
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                Text(reason)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                Button {
                    Haptics.medium()
                    Task { await controller.discoverAndAutoConnect() }
                } label: {
                    Label(controller.isScanning ? "扫描局域网中..." : "自动扫描并连接", systemImage: "antenna.radiowaves.left.and.right")
                }
                .buttonStyle(LiquidGlassButtonStyle(accent: .blue, prominent: true))
                .disabled(controller.isScanning)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var authCard: some View {
        LiquidGlassCard(cornerRadius: 28, padding: 20) {
            VStack(alignment: .leading, spacing: 14) {
                Label("主机已启用访问口令", systemImage: "lock.shield.fill")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                SecureField("输入电脑端配置的 WebToken", text: $tokenInput)
                    .padding(13)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                Button {
                    Haptics.medium()
                    controller.saveManualConnection(address: controller.hostAddress, port: controller.hostPort, token: tokenInput)
                } label: {
                    Text("验证并连接")
                }
                .buttonStyle(LiquidGlassButtonStyle(accent: .blue, prominent: true))
            }
        }
    }

    private func autostartLabel(_ mode: String?) -> String {
        switch mode {
        case "boot": return "真开机无登录"
        case "logon": return "登录后启动"
        case "runkey": return "注册表启动"
        default: return "未开启"
        }
    }
}
