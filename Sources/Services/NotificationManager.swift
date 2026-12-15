import Foundation
import UserNotifications

final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()

    static let reminderCategoryId = "BACKUP_REMINDER_CATEGORY"
    static let actionDelay30 = "ACTION_DELAY_30"
    static let actionDelay60 = "ACTION_DELAY_60"
    static let actionSkipTonight = "ACTION_SKIP_TONIGHT"
    private let reminderRequestId = "scheduled_pre_backup_reminder"

    var onQuickAction: ((String) -> Void)?

    private override init() {
        super.init()
    }

    func configure() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self

        let delay30 = UNNotificationAction(identifier: Self.actionDelay30, title: "推迟 30 分钟", options: [])
        let delay60 = UNNotificationAction(identifier: Self.actionDelay60, title: "推迟 1 小时", options: [])
        let skip = UNNotificationAction(identifier: Self.actionSkipTonight, title: "跳过今晚", options: [.destructive])
        let category = UNNotificationCategory(
            identifier: Self.reminderCategoryId,
            actions: [delay30, delay60, skip],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([category])
    }

    func requestAuthorization() async -> Bool {
        let center = UNUserNotificationCenter.current()
        do {
            return try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    func checkAuthorizationStatus() async -> UNAuthorizationStatus {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return settings.authorizationStatus
    }

    /// Schedules an exact local iOS notification N minutes before the upcoming backup.
    /// Fires reliably even when the app is closed or the iPhone is locked.
    func syncPreBackupReminder(hostName: String, nextRun: Date, remindBeforeMinutes: Int, isRunning: Bool) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [reminderRequestId])

        guard !isRunning, remindBeforeMinutes > 0 else { return }
        let fireDate = nextRun.addingTimeInterval(-Double(remindBeforeMinutes) * 60.0)
        guard fireDate.timeIntervalSinceNow > 5 else { return }

        let content = UNMutableNotificationContent()
        content.title = "即将开始自动备份"
        content.subtitle = hostName
        content.body = "将在 \(remindBeforeMinutes) 分钟后（\(DateFormatting.timeOnlyFormatter.string(from: nextRun))）执行自动备份并在完成后关机。长按通知或打开 App 可推迟。"
        content.sound = .default
        content.categoryIdentifier = Self.reminderCategoryId
        content.interruptionLevel = .timeSensitive

        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        let req = UNNotificationRequest(identifier: reminderRequestId, content: content, trigger: trigger)
        center.add(req, withCompletionHandler: nil)
    }

    func sendImmediateNotification(title: String, subtitle: String? = nil, body: String, timeSensitive: Bool = false) {
        let content = UNMutableNotificationContent()
        content.title = title
        if let sub = subtitle, !sub.isEmpty {
            content.subtitle = sub
        }
        content.body = body
        content.sound = .default
        content.interruptionLevel = timeSensitive ? .timeSensitive : .active

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 0.4, repeats: false)
        let req = UNNotificationRequest(identifier: "evt_\(UUID().uuidString)", content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(req, withCompletionHandler: nil)
    }

    // Show banners even while the app is open in the foreground
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .list])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let actionId = response.actionIdentifier
        if actionId == Self.actionDelay30 || actionId == Self.actionDelay60 || actionId == Self.actionSkipTonight {
            onQuickAction?(actionId)
        }
        completionHandler()
    }
}
