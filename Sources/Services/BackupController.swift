import Foundation
import SwiftUI
import UIKit
import UserNotifications

@MainActor
final class BackupController: ObservableObject {
    @Published var phase: ConnectionPhase = .searching
    @Published var status: StatusResponse?
    @Published var discoveredHosts: [DiscoveredHost] = []
    @Published var isScanning = false
    @Published var isBusy = false
    @Published var toastMessage: String?
    @Published var toastIsError = false
    @Published var liveRemainSeconds: Int = 0
    @Published var notificationStatus: UNAuthorizationStatus = .notDetermined

    @Published var hostAddress: String {
        didSet { UserDefaults.standard.set(hostAddress, forKey: Keys.hostAddress) }
    }
    @Published var hostPort: Int {
        didSet { UserDefaults.standard.set(hostPort, forKey: Keys.hostPort) }
    }
    @Published var hostName: String {
        didSet { UserDefaults.standard.set(hostName, forKey: Keys.hostName) }
    }
    @Published var accessToken: String {
        didSet { UserDefaults.standard.set(accessToken, forKey: Keys.accessToken) }
    }

    private enum Keys {
        static let hostAddress = "abc_host_address"
        static let hostPort = "abc_host_port"
        static let hostName = "abc_host_name"
        static let accessToken = "abc_access_token"
        static let lastEventId = "abc_last_event_id"
        static let pendingRebootBootId = "abc_pending_reboot_boot_id"
        static let pendingRebootAt = "abc_pending_reboot_at"
    }

    private let api = BackupAPIClient()
    private let discovery = LanDiscoveryService()
    private var pollTask: Task<Void, Never>?
    private var countdownTimer: Timer?
    private var toastHideTask: Task<Void, Never>?
    private var bgTaskId: UIBackgroundTaskIdentifier = .invalid

    private var lastSyncedReminderKey: String = ""
    private var lastSeenEventId: String {
        get { UserDefaults.standard.string(forKey: Keys.lastEventId) ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: Keys.lastEventId) }
    }
    private var pendingRebootOldBootId: String? {
        get { UserDefaults.standard.string(forKey: Keys.pendingRebootBootId) }
        set {
            if let v = newValue {
                UserDefaults.standard.set(v, forKey: Keys.pendingRebootBootId)
            } else {
                UserDefaults.standard.removeObject(forKey: Keys.pendingRebootBootId)
            }
        }
    }
    private var pendingRebootAt: Date? {
        get { UserDefaults.standard.object(forKey: Keys.pendingRebootAt) as? Date }
        set {
            if let v = newValue {
                UserDefaults.standard.set(v, forKey: Keys.pendingRebootAt)
            } else {
                UserDefaults.standard.removeObject(forKey: Keys.pendingRebootAt)
            }
        }
    }

    init() {
        self.hostAddress = UserDefaults.standard.string(forKey: Keys.hostAddress) ?? ""
        let savedPort = UserDefaults.standard.integer(forKey: Keys.hostPort)
        self.hostPort = savedPort > 0 ? savedPort : LanDiscoveryService.defaultWebPort
        self.hostName = UserDefaults.standard.string(forKey: Keys.hostName) ?? ""
        self.accessToken = UserDefaults.standard.string(forKey: Keys.accessToken) ?? ""

        NotificationManager.shared.onQuickAction = { [weak self] actionId in
            Task { @MainActor in
                await self?.handleNotificationQuickAction(actionId)
            }
        }

        if let started = pendingRebootAt, Date().timeIntervalSince(started) < 600, pendingRebootOldBootId != nil {
            self.phase = .rebooting(startedAt: started)
        }
    }

    func onAppBecomeActive() {
        startCountdownTimer()
        Task {
            await refreshNotificationPermission(requestIfUndetermined: true)
            await bootstrapConnection()
            startPollingLoop()
        }
    }

    func onAppEnterBackground() {
        countdownTimer?.invalidate()
        countdownTimer = nil
        if case .rebooting = phase {
            beginRebootBackgroundTask()
        } else {
            pollTask?.cancel()
            pollTask = nil
        }
    }

    func refreshNotificationPermission(requestIfUndetermined: Bool = false) async {
        var st = await NotificationManager.shared.checkAuthorizationStatus()
        if st == .notDetermined && requestIfUndetermined {
            _ = await NotificationManager.shared.requestAuthorization()
            st = await NotificationManager.shared.checkAuthorizationStatus()
        }
        notificationStatus = st
    }

    func bootstrapConnection() async {
        if !hostAddress.isEmpty {
            let ok = await refreshStatus(silentOnError: true)
            if ok { return }
        }
        await discoverAndAutoConnect()
    }

    func discoverAndAutoConnect() async {
        guard !isScanning else { return }
        isScanning = true
        if case .rebooting = phase {
            // Keep rebooting banner intact
        } else if status == nil {
            phase = .searching
        }

        let hosts = await discovery.discoverHosts(webPort: hostPort, token: accessToken)
        discoveredHosts = hosts
        isScanning = false

        if let first = hosts.first {
            selectHost(first, showFeedback: false)
            _ = await refreshStatus(silentOnError: false)
        } else if case .rebooting = phase {
            // Still waiting for host to boot back up
        } else if hostAddress.isEmpty {
            phase = .offline("未在当前局域网发现电脑端程序，请确认同一 Wi-Fi 且电脑端已运行")
        } else {
            _ = await refreshStatus(silentOnError: false)
        }
    }

    func selectHost(_ host: DiscoveredHost, showFeedback: Bool = true) {
        hostAddress = host.address
        hostPort = host.port
        hostName = host.name
        if showFeedback {
            showToast("已切换到 \(host.name)（\(host.address)）", isError: false)
            Task { _ = await refreshStatus(silentOnError: false) }
        }
    }

    func saveManualConnection(address: String, port: Int, token: String) {
        hostAddress = address.trimmingCharacters(in: .whitespacesAndNewlines)
        hostPort = max(1024, min(65535, port))
        accessToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            let ok = await refreshStatus(silentOnError: false)
            if ok {
                showToast("连接成功", isError: false)
            }
        }
    }

    @discardableResult
    func refreshStatus(silentOnError: Bool = false) async -> Bool {
        guard !hostAddress.isEmpty else { return false }
        do {
            let st = try await api.fetchStatus(host: hostAddress, port: hostPort, token: accessToken)
            applyNewStatus(st)
            return true
        } catch let err as APIError {
            switch err {
            case .unauthorized:
                phase = .authRequired
            default:
                if case .rebooting(let startedAt) = phase {
                    if Date().timeIntervalSince(startedAt) > 360 {
                        clearPendingReboot()
                        phase = .offline("等待重启超时，请检查电脑状态")
                    }
                } else {
                    phase = .offline(err.localizedDescription)
                    if !silentOnError {
                        showToast(err.localizedDescription, isError: true)
                    }
                }
            }
            return false
        } catch {
            if case .rebooting = phase {
                // Expected while host is rebooting
            } else {
                phase = .offline(error.localizedDescription)
            }
            return false
        }
    }

    private func applyNewStatus(_ st: StatusResponse) {
        let wasRebooting: Bool
        if case .rebooting = phase { wasRebooting = true } else { wasRebooting = false }

        status = st
        hostName = st.host
        liveRemainSeconds = st.running ? 0 : max(0, st.remainSeconds)

        // Check reboot completion!
        if let oldBoot = pendingRebootOldBootId, let newBoot = st.bootId, !newBoot.isEmpty, oldBoot != newBoot {
            clearPendingReboot()
            phase = .connected
            Haptics.success()
            let msg = "\(st.host) 已成功重启并恢复后台服务，当前已就绪。"
            showToast("电脑已重启完成", isError: false)
            NotificationManager.shared.sendImmediateNotification(
                title: "电脑已重启完成",
                subtitle: st.host,
                body: msg,
                timeSensitive: true
            )
            if let evt = st.lastEvent {
                lastSeenEventId = evt.id
            }
        } else if !wasRebooting {
            phase = .connected
        } else if let evt = st.lastEvent, evt.type == "reboot_success", evt.id != lastSeenEventId {
            clearPendingReboot()
            phase = .connected
            lastSeenEventId = evt.id
            Haptics.success()
            showToast("电脑已重启完成", isError: false)
            NotificationManager.shared.sendImmediateNotification(
                title: evt.title,
                subtitle: st.host,
                body: evt.body,
                timeSensitive: true
            )
        } else if wasRebooting {
            // Still same bootId (shutdown hasn't kicked in yet), keep rebooting phase
        }

        // Handle any new server-side reboot_success event even if app was reopened later
        if let evt = st.lastEvent, evt.id != lastSeenEventId {
            lastSeenEventId = evt.id
            if evt.type == "reboot_success" && !wasRebooting {
                NotificationManager.shared.sendImmediateNotification(
                    title: evt.title,
                    subtitle: st.host,
                    body: evt.body,
                    timeSensitive: true
                )
            }
        }

        // Sync exact local iOS pre-backup reminder whenever schedule changes
        let remKey = "\(st.host)|\(st.nextRun)|\(st.remindBeforeMinutes)|\(st.running)"
        if remKey != lastSyncedReminderKey {
            lastSyncedReminderKey = remKey
            if let nextDate = DateFormatting.parseServerDate(st.nextRun) {
                NotificationManager.shared.syncPreBackupReminder(
                    hostName: st.host,
                    nextRun: nextDate,
                    remindBeforeMinutes: st.remindBeforeMinutes,
                    isRunning: st.running
                )
            }
        }
    }

    // MARK: - Actions

    func delayByMinutes(_ minutes: Int) async {
        await performAction(
            path: "/api/delay",
            query: [URLQueryItem(name: "minutes", value: "\(minutes)")],
            notifyTitle: "备份已推迟"
        )
    }

    func delayToTime(_ date: Date) async {
        let hhmm = DateFormatting.timeOnlyFormatter.string(from: date)
        await performAction(
            path: "/api/delay-to",
            query: [URLQueryItem(name: "time", value: hhmm)],
            notifyTitle: "备份时间已调整"
        )
    }

    func skipTonight() async {
        await performAction(
            path: "/api/skip",
            query: [],
            notifyTitle: "已跳过本次备份"
        )
    }

    func restorePlan() async {
        await performAction(
            path: "/api/restore",
            query: [],
            notifyTitle: "已恢复原备份计划"
        )
    }

    func runNow() async {
        await performAction(
            path: "/api/run-now",
            query: [],
            notifyTitle: "已开始执行备份"
        )
    }

    func rebootHost(force: Bool = false) async {
        guard !hostAddress.isEmpty, !isBusy else { return }
        isBusy = true
        defer { isBusy = false }

        let oldBoot = status?.bootId
        do {
            let query = force ? [URLQueryItem(name: "force", value: "true")] : []
            let res = try await api.postAction(host: hostAddress, port: hostPort, token: accessToken, path: "/api/reboot", query: query)
            let recordedBoot = res.oldBootId ?? oldBoot ?? "prev-\(Int(Date().timeIntervalSince1970))"
            let now = Date()
            pendingRebootOldBootId = recordedBoot
            pendingRebootAt = now
            phase = .rebooting(startedAt: now)
            Haptics.warning()
            showToast(res.message, isError: false)
            NotificationManager.shared.sendImmediateNotification(
                title: "已发送重启指令",
                subtitle: hostName.isEmpty ? hostAddress : hostName,
                body: "电脑正在重启，重启完成恢复连接后将推送成功通知。",
                timeSensitive: false
            )
            beginRebootBackgroundTask()
        } catch {
            Haptics.error()
            showToast(error.localizedDescription, isError: true)
        }
    }

    func sendTestLocalNotification() {
        Haptics.light()
        let target = status?.nextRun ?? "等待连接主机"
        NotificationManager.shared.sendImmediateNotification(
            title: "iPhone 通知测试成功",
            subtitle: hostName.isEmpty ? "备份控制" : hostName,
            body: "原生本地通知工作正常。下次备份：\(target)。",
            timeSensitive: true
        )
        showToast("已发送 iPhone 本地测试通知", isError: false)
    }

    func sendTestBackupBark() async {
        await performAction(
            path: "/api/test-bark",
            query: [],
            notifyTitle: nil
        )
    }

    private func performAction(path: String, query: [URLQueryItem], notifyTitle: String?) async {
        guard !hostAddress.isEmpty, !isBusy else { return }
        isBusy = true
        defer { isBusy = false }

        do {
            let res = try await api.postAction(host: hostAddress, port: hostPort, token: accessToken, path: path, query: query)
            Haptics.success()
            showToast(res.message, isError: false)
            _ = await refreshStatus(silentOnError: true)
            if let title = notifyTitle {
                NotificationManager.shared.sendImmediateNotification(
                    title: title,
                    subtitle: hostName.isEmpty ? hostAddress : hostName,
                    body: res.message,
                    timeSensitive: false
                )
            }
        } catch {
            Haptics.error()
            showToast(error.localizedDescription, isError: true)
        }
    }

    private func handleNotificationQuickAction(_ actionId: String) async {
        if hostAddress.isEmpty {
            await discoverAndAutoConnect()
        }
        switch actionId {
        case NotificationManager.actionDelay30:
            await delayByMinutes(30)
        case NotificationManager.actionDelay60:
            await delayByMinutes(60)
        case NotificationManager.actionSkipTonight:
            await skipTonight()
        default:
            break
        }
    }

    // MARK: - Polling & Background Handling

    private func startPollingLoop() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self = self else { return }
                let intervalNs: UInt64
                if case .rebooting = self.phase {
                    intervalNs = 2_000_000_000
                } else if self.status?.running == true {
                    intervalNs = 2_000_000_000
                } else {
                    intervalNs = 4_000_000_000
                }
                try? await Task.sleep(nanoseconds: intervalNs)
                guard !Task.isCancelled else { return }

                if !self.hostAddress.isEmpty {
                    let ok = await self.refreshStatus(silentOnError: true)
                    // If rebooting and saved IP didn't answer after 35s, re-discover in case DHCP IP changed
                    if !ok, case .rebooting(let startedAt) = self.phase, Date().timeIntervalSince(startedAt) > 35 {
                        let hosts = await self.discovery.discoverHosts(webPort: self.hostPort, token: self.accessToken)
                        if let h = hosts.first {
                            self.selectHost(h, showFeedback: false)
                            _ = await self.refreshStatus(silentOnError: true)
                        }
                    }
                }
            }
        }
    }

    private func startCountdownTimer() {
        countdownTimer?.invalidate()
        countdownTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self = self else { return }
                if self.status?.running == false && self.liveRemainSeconds > 0 {
                    self.liveRemainSeconds -= 1
                }
            }
        }
    }

    private func clearPendingReboot() {
        pendingRebootOldBootId = nil
        pendingRebootAt = nil
        endRebootBackgroundTask()
    }

    private func beginRebootBackgroundTask() {
        guard bgTaskId == .invalid else { return }
        bgTaskId = UIApplication.shared.beginBackgroundTask(withName: "WaitHostReboot") { [weak self] in
            Task { @MainActor in
                self?.endRebootBackgroundTask()
            }
        }
    }

    private func endRebootBackgroundTask() {
        if bgTaskId != .invalid {
            UIApplication.shared.endBackgroundTask(bgTaskId)
            bgTaskId = .invalid
        }
    }

    func showToast(_ message: String, isError: Bool) {
        toastHideTask?.cancel()
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            toastMessage = message
            toastIsError = isError
        }
        toastHideTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) {
                self?.toastMessage = nil
            }
        }
    }
}

enum Haptics {
    static func light() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
    static func medium() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }
    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
    static func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
    static func error() {
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }
}
