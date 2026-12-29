import AppKit
import Combine
import ServiceManagement
import UserNotifications

enum StatusMode: String, CaseIterable {
    case short, week, both, icon
    var title: String {
        switch self {
        case .short: return tr("短周期", "Short window")
        case .week: return tr("每周", "Weekly")
        case .both: return tr("两项", "Both")
        case .icon: return tr("仅图标", "Icon only")
        }
    }
}

final class Store: ObservableObject {
    static let width: CGFloat = 376
    let defaults = UserDefaults.standard
    @Published private(set) var report: Report?
    @Published private(set) var now = Date()
    @Published private(set) var lastUpdate: Date?
    @Published private(set) var failure: ReadFailure?
    @Published private(set) var loading = false
    @Published var settings = false
    @Published var note: String?
    @Published var language: String { didSet { defaults.set(language, forKey: "language") } }
    @Published var selected: String { didSet { defaults.set(selected, forKey: "group") } }
    @Published var hover: Bool { didSet { defaults.set(hover, forKey: "hover") } }
    @Published var mode: StatusMode { didSet { defaults.set(mode.rawValue, forKey: "mode") } }
    @Published var interval: Int { didSet { defaults.set(interval, forKey: "interval"); schedule() } }
    @Published private(set) var alerts: Bool
    @Published private(set) var autostart = false
    private var refreshTimer: Timer?
    private var clockTimer: Timer?
    private var lastAttempt: Date?
    private var failures = 0
    private let preview: Bool

    init(previewAt date: Date? = nil) {
        preview = date != nil
        defaults.register(defaults: ["hover": true, "interval": 3, "language": "auto"])
        hover = defaults.bool(forKey: "hover")
        mode = StatusMode(rawValue: defaults.string(forKey: "mode") ?? "") ?? .short
        interval = max(1, min(60, defaults.integer(forKey: "interval")))
        selected = defaults.string(forKey: "group") ?? "codex"
        alerts = defaults.bool(forKey: "alerts")
        language = defaults.string(forKey: "language") ?? "auto"
        if let date {
            now = date
            lastUpdate = date
            report = Report.demo(at: date)
        } else {
            autostart = SMAppService.mainApp.status == .enabled
        }
    }

    var groupID: String { report?.preferred(selected) ?? "codex" }
    var group: Bucket? { report?.groups[groupID] }
    var name: String {
        if groupID == "codex" { return tr("Codex 额度", "Codex usage") }
        return group?.limitName ?? groupID
    }
    var statusTitle: String {
        if mode == .icon { return "" }
        guard let group else { return loading ? "…" : "—" }
        func value(_ window: LimitWindow?) -> String {
            guard let window, !window.expired(at: now) else { return "—" }
            return window.amount(at: now) + "%"
        }
        switch mode {
        case .short: return value(group.windows.first)
        case .week: return value(group.weekly)
        case .both: return group.windows.map { value($0) }.joined(separator: " · ")
        case .icon: return ""
        }
    }
    var statusDescription: String {
        guard let group else { return failure?.message ?? tr("正在查询", "Checking limits") }
        return name + " " + group.windows.map {
            $0.label + " " + $0.amount(at: now) + "% " + $0.resetText(at: now)
        }.joined(separator: ", ")
    }
    var low: Bool { group?.windows.contains { !$0.expired(at: now) && $0.remaining <= 10 } ?? false }
    var expired: Bool { group?.windows.contains { $0.expired(at: now) } ?? false }
    var age: String {
        if loading { return tr("正在更新", "Refreshing") }
        guard let lastUpdate else { return tr("尚未同步", "Not synced") }
        let minutes = max(0, Int(now.timeIntervalSince(lastUpdate) / 60))
        if minutes == 0 { return tr("刚刚更新", "Just updated") }
        if minutes < 60 { return tr("\(minutes) 分钟前更新", "Updated \(minutes)m ago") }
        if minutes < 1440 { return tr("\(minutes / 60) 小时前更新", "Updated \(minutes / 60)h ago") }
        return tr("\(minutes / 1440) 天前更新", "Updated \(minutes / 1440)d ago")
    }

    func setVisible(_ visible: Bool) {
        clockTimer?.invalidate()
        clockTimer = nil
        guard visible, !preview else { return }
        now = Date()
        if now.timeIntervalSince(lastAttempt ?? .distantPast) > 30 { refresh() }
        clockTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            let current = Date()
            // Long countdowns have minute resolution. Rebuild only when a displayed value changes.
            let changes = self.group?.windows.contains { window in
                guard let reset = window.reset else { return false }
                let before = reset.timeIntervalSince(self.now)
                let after = reset.timeIntervalSince(current)
                return before > 0 && (after < 3600 || Int(ceil(before)) / 60 != Int(ceil(after)) / 60)
            } ?? false
            let last = self.lastUpdate ?? .distantPast
            if changes || Int(current.timeIntervalSince(last) / 60) != Int(self.now.timeIntervalSince(last) / 60)
                || !Calendar.current.isDate(self.now, inSameDayAs: current) {
                self.now = current
            }
        }
    }
    func wake() {
        now = Date()
        if now.timeIntervalSince(lastAttempt ?? .distantPast) > 10 || expired { refresh() }
        else { schedule() }
    }
    func refresh() {
        guard !loading, !preview else { return }
        refreshTimer?.invalidate()
        now = Date()
        lastAttempt = now
        loading = true
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let result = Result { try CodexClient.read() }
            DispatchQueue.main.async { [weak self] in self?.apply(result) }
        }
    }
    private func apply(_ result: Result<Report, Error>) {
        let old = group
        let oldID = groupID
        now = Date()
        loading = false
        switch result {
        case .success(let fresh):
            report = fresh
            lastUpdate = now
            failure = nil
            failures = 0
            if alerts, oldID == groupID, let current = group, let old {
                notifyChanges(from: old, to: current)
            }
        case .failure(let error):
            let reason = error as? ReadFailure ?? .invalid
            failure = reason
            failures = min(failures + 1, 6)
            if [.login, .empty, .missingCLI, .unsupported].contains(reason) {
                report = nil
                lastUpdate = nil
            }
        }
        schedule()
    }
    private func schedule() {
        guard !preview, !loading else { return }
        refreshTimer?.invalidate()
        let current = Date()
        var delay = Double(interval * 60)
        if failures > 0 {
            delay = min(900, 30 * pow(2, Double(failures - 1)))
        } else {
            let windows = report?.groups.values.flatMap { $0.windows } ?? []
            for reset in windows.compactMap({ $0.reset }) {
                let left = reset.timeIntervalSince(current)
                delay = min(delay, left > 0 ? left + 1 : 60)
            }
        }
        refreshTimer = Timer.scheduledTimer(withTimeInterval: max(1, delay), repeats: false) { [weak self] _ in
            self?.refresh()
        }
    }
    func setAutostart(_ value: Bool) {
        note = nil
        let service = SMAppService.mainApp
        do {
            if value { try service.register() } else { try service.unregister() }
        } catch {
            note = tr("请将应用移到“应用程序”，再检查系统登录项。", "Move the app to Applications and check Login Items.")
        }
        autostart = service.status == .enabled
        if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }
    func checkLoginItem() { autostart = SMAppService.mainApp.status == .enabled }

    func setAlerts(_ value: Bool) {
        note = nil
        if !value {
            alerts = false
            defaults.set(false, forKey: "alerts")
            return
        }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { [weak self] granted, _ in
            DispatchQueue.main.async { [weak self] in
                self?.alerts = granted
                self?.defaults.set(granted, forKey: "alerts")
                if !granted {
                    self?.note = tr("请在“系统设置 → 通知”中允许 QuotaBar 通知。", "Allow QuotaBar in System Settings → Notifications.")
                }
            }
        }
    }
    private func notifyChanges(from old: Bucket, to new: Bucket) {
        for window in new.windows where !window.expired(at: now) {
            guard let previous = old.windows.first(where: { $0.windowDurationMins == window.windowDurationMins }) else { continue }
            let text: String
            if previous.remaining > 10 && window.remaining <= 10 {
                let left = window.amount(at: now)
                text = tr("额度剩余 \(left)%", "\(left)% remaining")
            } else if previous.remaining <= 10 && window.remaining > 10 {
                text = tr("可用额度已恢复", "Quota is available again")
            } else { continue }
            let content = UNMutableNotificationContent()
            content.title = name + " · " + window.label
            content.body = text
            content.sound = .default
            UNUserNotificationCenter.current().add(UNNotificationRequest(
                identifier: "quota.\(groupID).\(window.windowDurationMins ?? 0)", content: content, trigger: nil))
        }
    }
}
