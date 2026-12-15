import Foundation

struct AppEventModel: Codable, Equatable {
    let id: String
    let type: String
    let title: String
    let body: String
    let time: String
}

struct StatusResponse: Codable, Equatable {
    let host: String
    let ip: String?
    let appVersion: String?
    let mode: String?
    let bootId: String?
    let uptimeSeconds: Int?
    let autostartMode: String?
    let running: Bool
    let progressPercent: Int
    let progressText: String
    let nextRun: String
    let scheduledRun: String
    let defaultRunTime: String
    let isDelayed: Bool
    let isSkipped: Bool
    let remainSeconds: Int
    let remindBeforeMinutes: Int
    let barkEnabled: Bool
    let barkConfigured: Bool?
    let lastEvent: AppEventModel?
    let mountedDrives: [String]
    let logs: [String]
}

struct ActionResponse: Codable {
    let ok: Bool
    let message: String
    let authRequired: Bool?
    let oldBootId: String?
}

struct DiscoveryReply: Codable {
    let service: String
    let version: String?
    let host: String
    let ip: String?
    let port: Int
    let bootId: String?
    let authRequired: Bool?
}

struct DiscoveredHost: Identifiable, Hashable, Codable {
    var id: String { "\(address):\(port)" }
    let name: String
    let address: String
    let port: Int
    let bootId: String?
    let authRequired: Bool

    var baseURLString: String {
        "http://\(address):\(port)"
    }
}

enum ConnectionPhase: Equatable {
    case searching
    case connected
    case rebooting(startedAt: Date)
    case offline(String)
    case authRequired
}

enum AppTab: Int, CaseIterable, Identifiable {
    case dashboard = 0
    case logs = 1
    case settings = 2

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .dashboard: return "概览"
        case .logs: return "日志"
        case .settings: return "设置"
        }
    }

    var icon: String {
        switch self {
        case .dashboard: return "sparkles"
        case .logs: return "doc.text.fill"
        case .settings: return "gearshape.fill"
        }
    }
}

enum DateFormatting {
    static let serverFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    static let timeOnlyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm"
        return f
    }()

    static func parseServerDate(_ str: String) -> Date? {
        serverFormatter.date(from: str)
    }

    static func relativeDayAndTime(_ date: Date) -> String {
        let cal = Calendar.current
        let timeStr = timeOnlyFormatter.string(from: date)
        if cal.isDateInToday(date) {
            return "今天 \(timeStr)"
        } else if cal.isDateInTomorrow(date) {
            return "明天 \(timeStr)"
        } else if let dayAfter = cal.date(byAdding: .day, value: 2, to: cal.startOfDay(for: Date())),
                  cal.isDate(date, inSameDayAs: dayAfter) {
            return "后天 \(timeStr)"
        } else {
            let comps = cal.dateComponents([.month, .day], from: date)
            return "\(comps.month ?? 1)月\(comps.day ?? 1)日 \(timeStr)"
        }
    }

    static func formatCountdown(seconds: Int) -> String {
        let clamped = max(0, seconds)
        let h = clamped / 3600
        let m = (clamped % 3600) / 60
        let s = clamped % 60
        return String(format: "%02d:%02d:%02d", h, m, s)
    }

    static func formatUptime(seconds: Int) -> String {
        let s = max(0, seconds)
        let d = s / 86400
        let h = (s % 86400) / 3600
        let m = (s % 3600) / 60
        if d > 0 { return "\(d)天 \(h)小时" }
        if h > 0 { return "\(h)小时 \(m)分钟" }
        return "\(max(1, m))分钟"
    }
}
