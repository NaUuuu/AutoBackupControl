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
                    heroCountdownCard
                    delayControlCard
                    powerAndActionsCard
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, 112)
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

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: 12) {
            Image("BrandLogo")
                .resizable()
                .scaledToFill()
                .frame(width: 44, height: 44)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.45), lineWidth: 0.8)
                }
                .shadow(color: Color.black.opacity(0.18), radius: 8, y: 4)

            VStack(alignment: .leading, spacing: 2) {
                Text(controller.hostName.isEmpty ? "备份控制" : controller.hostName)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(controller.hostAddress.isEmpty ? "局域网自动发现" : "\(controller.hostAddress):\(controller.hostPort)")
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            statusPill

            Button {
                Haptics.light()
                Task { await controller.bootstrapConnection() }
            } label: {
                Image(systemName: controller.isScanning ? "antenna.radiowaves.left.and.right" : "arrow.clockwise")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 36, height: 36)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.30), lineWidth: 0.7))
            }
            .buttonStyle(.plain)
        }
    }

    private var statusPill: some View {
        let info: (String, Color) = {
            switch controller.phase {
            case .searching:
                return ("搜索中", .cyan)
            case .rebooting:
                return ("重启中", .orange)
            case .authRequired:
                return ("需口令", .red)
            case .offline:
                return ("离线", .red)
            case .connected:
                if controller.status?.running == true { return ("执行中", .blue) }
                if controller.status?.isSkipped == true { return ("已跳过", .orange) }
                if controller.status?.isDelayed == true { return ("已推迟", .orange) }
                return ("等待中", .green)
            }
        }()

        return HStack(spacing: 6) {
            Circle()
                .fill(info.1)
                .frame(width: 7, height: 7)
            Text(info.0)
                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                .foregroundStyle(info.1)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(info.1.opacity(0.35), lineWidth: 0.8))
    }

    // MARK: - Rebooting Banner

    private func rebootingCard(startedAt: Date) -> some View {
        TimelineView(.periodic(from: startedAt, by: 1)) { ctx in
            let elapsed = max(0, Int(ctx.date.timeIntervalSince(startedAt)))
            LiquidGlassCard(cornerRadius: 24, padding: 16) {
                HStack(spacing: 14) {
                    ProgressView()
                        .tint(.orange)
                        .scaleEffect(1.1)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("正在等待电脑重启恢复...")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary)
                        Text("已等待 \(elapsed) 秒 · 重启完成后会自动重连并发送通知")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
            }
        }
    }

    // MARK: - Hero Countdown Card

    private var heroCountdownCard: some View {
        LiquidGlassCard(cornerRadius: 28, padding: 20) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label("最近一次自动备份", systemImage: "clock.badge.checkmark")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                    Spacer()
                    if let st = controller.status, st.isDelayed {
                        Text(st.isSkipped ? "已跳过今晚" : "原计划 \(st.defaultRunTime)")
                            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Color.orange.opacity(0.16), in: Capsule())
                    }
                }

                if let st = controller.status {
                    if st.running {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("正在执行备份")
                                .font(.system(size: 32, weight: .bold, design: .rounded))
                                .foregroundStyle(.primary)

                            ProgressView(value: st.progressPercent >= 0 ? Double(st.progressPercent) / 100.0 : 0.0)
                                .tint(.blue)
                                .scaleEffect(x: 1, y: 1.8, anchor: .center)

                            Text(st.progressText.isEmpty ? "正在执行步骤，完成后将自动关机" : st.progressText)
                                .font(.system(size: 13.5, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        let nextDate = DateFormatting.parseServerDate(st.nextRun)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(nextDate.map(DateFormatting.relativeDayAndTime) ?? st.nextRun)
                                .font(.system(size: 38, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.primary)

                            HStack(spacing: 10) {
                                Label("倒计时 \(DateFormatting.formatCountdown(seconds: controller.liveRemainSeconds))", systemImage: "timer")
                                    .font(.system(size: 15.5, weight: .semibold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(.blue)
                                Spacer()
                                Text(st.nextRun)
                                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    // Two-column compact glass metadata chips
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        GlassStatusChip(
                            icon: "externaldrive.fill",
                            title: "加密卷状态",
                            value: st.mountedDrives.isEmpty ? "未挂载" : "已挂载 \(st.mountedDrives.joined(separator: " "))",
                            tint: st.mountedDrives.isEmpty ? .secondary : .mint
                        )
                        GlassStatusChip(
                            icon: "bell.badge.fill",
                            title: "iPhone 提前提醒",
                            value: st.remindBeforeMinutes > 0 ? "提前 \(st.remindBeforeMinutes) 分钟" : "已关闭",
                            tint: st.remindBeforeMinutes > 0 ? .indigo : .secondary
                        )
                        GlassStatusChip(
                            icon: "bolt.shield.fill",
                            title: "开机自启动",
                            value: autostartLabel(st.autostartMode),
                            tint: st.autostartMode == "boot" ? .green : .orange
                        )
                        GlassStatusChip(
                            icon: "desktopcomputer",
                            title: "已开机时长",
                            value: DateFormatting.formatUptime(seconds: st.uptimeSeconds ?? 0),
                            tint: .cyan
                        )
                    }
                    .padding(.top, 4)
                }
            }
        }
    }

    // MARK: - Delay Controls Card

    private var delayControlCard: some View {
        LiquidGlassCard(cornerRadius: 26, padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label("推迟本次备份", systemImage: "moon.stars.fill")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(.primary)
                    Spacer()
                    Text("仅影响最近一次，次日自动恢复")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    Button {
                        Haptics.medium()
                        Task { await controller.delayByMinutes(30) }
                    } label: {
                        Label("+30 分钟", systemImage: "plus.circle.fill")
                    }
                    .buttonStyle(LiquidGlassPillButtonStyle(accent: .blue, prominent: true))
                    .disabled(!canControl)

                    Button {
                        Haptics.medium()
                        Task { await controller.delayByMinutes(60) }
                    } label: {
                        Label("+1 小时", systemImage: "plus.circle.fill")
                    }
                    .buttonStyle(LiquidGlassPillButtonStyle(accent: .blue, prominent: true))
                    .disabled(!canControl)

                    Button {
                        Haptics.medium()
                        Task { await controller.delayByMinutes(120) }
                    } label: {
                        Label("+2 小时", systemImage: "clock.arrow.circlepath")
                    }
                    .buttonStyle(LiquidGlassPillButtonStyle(accent: .indigo, prominent: false))
                    .disabled(!canControl)

                    Button {
                        Haptics.medium()
                        Task { await controller.delayByMinutes(180) }
                    } label: {
                        Label("+3 小时", systemImage: "clock.arrow.circlepath")
                    }
                    .buttonStyle(LiquidGlassPillButtonStyle(accent: .indigo, prominent: false))
                    .disabled(!canControl)
                }

                // Custom target time row
                HStack(spacing: 10) {
                    DatePicker("目标时间", selection: $customTime, displayedComponents: .hourAndMinute)
                        .labelsHidden()
                        .datePickerStyle(.compact)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                    Button {
                        Haptics.medium()
                        Task { await controller.delayToTime(customTime) }
                    } label: {
                        Label("推迟到此时间", systemImage: "calendar.badge.clock")
                    }
                    .buttonStyle(LiquidGlassPillButtonStyle(accent: .primary, prominent: false))
                    .disabled(!canControl)
                }

                HStack(spacing: 10) {
                    Button {
                        Haptics.light()
                        showSkipConfirm = true
                    } label: {
                        Label("跳过今晚", systemImage: "forward.end.fill")
                    }
                    .buttonStyle(LiquidGlassPillButtonStyle(accent: .orange, prominent: false))
                    .disabled(!canControl)

                    Button {
                        Haptics.medium()
                        Task { await controller.restorePlan() }
                    } label: {
                        Label("恢复原计划", systemImage: "arrow.uturn.backward")
                    }
                    .buttonStyle(LiquidGlassPillButtonStyle(accent: .green, prominent: false))
                    .disabled(!canControl || controller.status?.isDelayed != true)
                }
            }
        }
    }

    // MARK: - Power & Immediate Actions Card

    private var powerAndActionsCard: some View {
        LiquidGlassCard(cornerRadius: 26, padding: 18) {
            VStack(alignment: .leading, spacing: 12) {
                Label("主机控制", systemImage: "power.circle.fill")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)

                HStack(spacing: 10) {
                    Button {
                        Haptics.warning()
                        showRebootConfirm = true
                    } label: {
                        Label("重启电脑", systemImage: "arrow.clockwise.circle.fill")
                    }
                    .buttonStyle(LiquidGlassPillButtonStyle(accent: .orange, prominent: true))
                    .disabled(!canControl)

                    Button {
                        Haptics.warning()
                        showRunNowConfirm = true
                    } label: {
                        Label("立即备份", systemImage: "bolt.fill")
                    }
                    .buttonStyle(LiquidGlassPillButtonStyle(accent: .red, prominent: false))
                    .disabled(!canControl)
                }

                Text("点击「重启电脑」会先弹出二次确认；真开机自启动就绪后，重启完成将自动推送成功通知。")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Searching / Offline / Auth States

    private var searchingCard: some View {
        LiquidGlassCard(cornerRadius: 28, padding: 26) {
            VStack(spacing: 16) {
                ProgressView()
                    .scaleEffect(1.25)
                Text("正在自动发现局域网内的备份主机...")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                Text("请确保 iPhone 与电脑连接在同一局域网 Wi-Fi，并已允许本地网络权限。")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 20)
        }
    }

    private func offlineCard(reason: String) -> some View {
        LiquidGlassCard(cornerRadius: 28, padding: 24) {
            VStack(spacing: 16) {
                Image(systemName: "wifi.exclamationmark")
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundStyle(.orange)
                Text("暂未连接到电脑端")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                Text(reason)
                    .font(.system(size: 13.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                Button {
                    Haptics.medium()
                    Task { await controller.discoverAndAutoConnect() }
                } label: {
                    Label(controller.isScanning ? "扫描局域网中..." : "自动扫描并连接", systemImage: "antenna.radiowaves.left.and.right")
                }
                .buttonStyle(LiquidGlassPillButtonStyle(accent: .blue, prominent: true))
                .disabled(controller.isScanning)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var authCard: some View {
        LiquidGlassCard(cornerRadius: 26, padding: 20) {
            VStack(alignment: .leading, spacing: 14) {
                Label("主机已启用访问口令", systemImage: "lock.shield.fill")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                SecureField("请输入电脑端配置的 WebToken", text: $tokenInput)
                    .padding(14)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                Button {
                    Haptics.medium()
                    controller.saveManualConnection(address: controller.hostAddress, port: controller.hostPort, token: tokenInput)
                } label: {
                    Text("验证并连接")
                }
                .buttonStyle(LiquidGlassPillButtonStyle(accent: .blue, prominent: true))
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
