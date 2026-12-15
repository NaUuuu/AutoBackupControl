import SwiftUI
import BackgroundTasks

@main
struct AutoBackupControlApp: App {
    @StateObject private var controller = BackupController()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        NotificationManager.shared.configure()
        Self.registerBackgroundRefresh()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(controller)
                .onChange(of: scenePhase) { newPhase in
                    switch newPhase {
                    case .active:
                        controller.onAppBecomeActive()
                    case .background:
                        controller.onAppEnterBackground()
                        Self.scheduleBackgroundRefresh()
                    default:
                        break
                    }
                }
        }
    }

    private static let refreshTaskId = "com.autobackup.control.refresh"

    private static func registerBackgroundRefresh() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: refreshTaskId, using: nil) { task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            scheduleBackgroundRefresh()
            let bgOp = Task {
                let host = UserDefaults.standard.string(forKey: "abc_host_address") ?? ""
                let savedPort = UserDefaults.standard.integer(forKey: "abc_host_port")
                let port = savedPort > 0 ? savedPort : LanDiscoveryService.defaultWebPort
                let token = UserDefaults.standard.string(forKey: "abc_access_token") ?? ""
                guard !host.isEmpty else {
                    refreshTask.setTaskCompleted(success: true)
                    return
                }
                let api = BackupAPIClient(timeout: 4.0)
                if let st = try? await api.fetchStatus(host: host, port: port, token: token) {
                    if let nextDate = DateFormatting.parseServerDate(st.nextRun) {
                        NotificationManager.shared.syncPreBackupReminder(
                            hostName: st.host,
                            nextRun: nextDate,
                            remindBeforeMinutes: st.remindBeforeMinutes,
                            isRunning: st.running
                        )
                    }
                    let oldBoot = UserDefaults.standard.string(forKey: "abc_pending_reboot_boot_id")
                    let lastEvt = UserDefaults.standard.string(forKey: "abc_last_event_id") ?? ""
                    if let ob = oldBoot, let nb = st.bootId, !nb.isEmpty, ob != nb {
                        UserDefaults.standard.removeObject(forKey: "abc_pending_reboot_boot_id")
                        UserDefaults.standard.removeObject(forKey: "abc_pending_reboot_at")
                        NotificationManager.shared.sendImmediateNotification(
                            title: "电脑已重启完成",
                            subtitle: st.host,
                            body: "\(st.host) 已成功重启并恢复后台服务。",
                            timeSensitive: true
                        )
                    } else if let evt = st.lastEvent, evt.type == "reboot_success", evt.id != lastEvt {
                        UserDefaults.standard.set(evt.id, forKey: "abc_last_event_id")
                        NotificationManager.shared.sendImmediateNotification(
                            title: evt.title,
                            subtitle: st.host,
                            body: evt.body,
                            timeSensitive: true
                        )
                    }
                    refreshTask.setTaskCompleted(success: true)
                } else {
                    refreshTask.setTaskCompleted(success: false)
                }
            }
            refreshTask.expirationHandler = {
                bgOp.cancel()
            }
        }
    }

    private static func scheduleBackgroundRefresh() {
        let req = BGAppRefreshTaskRequest(identifier: refreshTaskId)
        req.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(req)
    }
}
