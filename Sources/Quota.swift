import Foundation

/// Localized copy follows the Mac's language preferences, with an in-app override.
enum Copy {
    static var chinese: Bool {
        switch UserDefaults.standard.string(forKey: "language") {
        case "zh": return true
        case "en": return false
        default: return Locale.preferredLanguages.first?.hasPrefix("zh") ?? false
        }
    }
}

func tr(_ zh: String, _ en: String) -> String { Copy.chinese ? zh : en }

struct LimitWindow: Decodable, Equatable {
    let usedPercent: Double
    let windowDurationMins: Int?
    let resetsAt: TimeInterval?

    var remaining: Double { min(100, max(0, 100 - usedPercent)) }
    var reset: Date? {
        guard let stamp = resetsAt, stamp > 0, stamp < 253_402_300_800 else { return nil }
        return Date(timeIntervalSince1970: stamp)
    }
    var label: String {
        guard let duration = windowDurationMins, duration > 0 else { return tr("额度窗口", "Quota") }
        switch duration {
        case 10_080: return tr("每周", "Weekly")
        case 1_440: return tr("每日", "Daily")
        case let n where n % 1_440 == 0: return tr("\(n / 1440) 天", "\(n / 1440) days")
        case let n where n % 60 == 0: return tr("\(n / 60) 小时", "\(n / 60)h")
        default: return tr("\(duration) 分钟", "\(duration) min")
        }
    }
    func expired(at date: Date) -> Bool { reset.map { $0 <= date } ?? false }

    func amount(at date: Date) -> String {
        if expired(at: date) { return "—" }
        if remaining > 0 && remaining < 1 { return "<1" }
        if remaining > 99 && remaining < 100 { return ">99" }
        return String(Int(remaining.rounded()))
    }

    func countdown(at date: Date) -> String {
        guard let reset else { return tr("时间未提供", "Time unavailable") }
        guard reset > date else { return tr("等待更新", "Reset pending") }
        let seconds = Int(ceil(reset.timeIntervalSince(date)))
        let m = seconds / 60 % 60, h = seconds / 3600 % 24, d = seconds / 86400
        if d > 0 { return tr("\(d) 天 \(h) 小时", "\(d)d \(h)h") }
        if h > 0 { return tr("\(h) 小时 \(m) 分", "\(h)h \(m)m") }
        if m > 0 { return tr("\(m) 分 \(seconds % 60) 秒", "\(m)m \(seconds % 60)s") }
        return tr("\(seconds) 秒", "\(seconds)s")
    }

    func resetText(at date: Date, calendar: Calendar = .current) -> String {
        guard let reset else { return tr("暂无重置时间", "No reset time") }
        let f = DateFormatter()
        f.locale = Locale(identifier: Copy.chinese ? "zh_Hans_CN" : "en_US_POSIX")
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.dateFormat = "HH:mm"
        let clock = f.string(from: reset)
        if calendar.isDate(reset, inSameDayAs: date) { return tr("今天 ", "Today ") + clock }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: date),
           calendar.isDate(reset, inSameDayAs: tomorrow) { return tr("明天 ", "Tomorrow ") + clock }
        f.dateFormat = Copy.chinese ? "M 月 d 日 HH:mm" : "MMM d, HH:mm"
        return f.string(from: reset)
    }
}

/// Fraction of the current weekly cycle that has elapsed, independent of usage.
struct Pace {
    let elapsed: Double
    let used: Double
    let dailyBudget: Double

    init?(_ window: LimitWindow?, at now: Date) {
        guard let window, window.windowDurationMins == 10_080, let reset = window.reset else { return nil }
        let left = reset.timeIntervalSince(now)
        guard left > 0, left <= 604_800 else { return nil }
        elapsed = 1 - left / 604_800
        used = (100 - window.remaining) / 100
        dailyBudget = window.remaining / max(1, left / 86_400)
    }
}

struct Bucket: Decodable, Equatable {
    let limitId: String?
    let limitName: String?
    let primary: LimitWindow?
    let secondary: LimitWindow?
    let planType: String?

    var windows: [LimitWindow] {
        [primary, secondary].compactMap { $0 }.sorted {
            ($0.windowDurationMins ?? Int.max) < ($1.windowDurationMins ?? Int.max)
        }
    }
    var weekly: LimitWindow? { windows.first { $0.windowDurationMins == 10_080 } }
    var plan: String? {
        guard let planType, !planType.isEmpty, planType != "unknown" else { return nil }
        if planType.contains("business") { return "Business" }
        if planType.contains("enterprise") { return "Enterprise" }
        return planType == "prolite" ? "Pro Lite" : planType.capitalized
    }
}

struct Report: Decodable {
    let rateLimits: Bucket?
    let rateLimitsByLimitId: [String: Bucket]?

    var groups: [String: Bucket] {
        var result = (rateLimitsByLimitId ?? [:]).filter { !$0.value.windows.isEmpty }
        if let base = rateLimits, !base.windows.isEmpty {
            let id = base.limitId ?? "codex"
            if result[id] == nil, !result.values.contains(base) { result[id] = base }
        }
        return result
    }
    func preferred(_ choice: String) -> String? {
        let keys = groups.keys
        if keys.contains(choice) { return choice }
        return keys.contains("codex") ? "codex" : keys.sorted().first
    }
    static func demo(at now: Date) -> Report {
        let base = Bucket(limitId: "codex", limitName: nil,
            primary: LimitWindow(usedPercent: 32, windowDurationMins: 300,
                                 resetsAt: now.timeIntervalSince1970 + 9420),
            secondary: LimitWindow(usedPercent: 18, windowDurationMins: 10_080,
                                   resetsAt: now.timeIntervalSince1970 + 409_200),
            planType: "plus")
        return Report(rateLimits: base, rateLimitsByLimitId: nil)
    }
}

enum ReadFailure: Error, Equatable {
    case missingCLI, login, network, timeout, unsupported, empty, busy, invalid
    var message: String {
        switch self {
        case .missingCLI: return tr("找不到 Codex。请安装 ChatGPT 桌面版或 Codex CLI。", "Install the ChatGPT desktop app or Codex CLI to get started.")
        case .login: return tr("请先在 Codex 中使用 ChatGPT 账号登录。", "Sign in to Codex with your ChatGPT account.")
        case .network: return tr("连接失败，请检查网络后重试。", "Cannot connect. Check your network and retry.")
        case .timeout: return tr("请求超时，请稍后重试。", "Request timed out. Please try again.")
        case .unsupported: return tr("当前版本不支持额度查询，请更新 Codex。", "Update Codex to a version that supports usage limits.")
        case .empty: return tr("此账号暂未返回额度窗口。请在官方用量页核对。", "No quota windows returned. Check your usage dashboard.")
        case .busy: return tr("请求过于频繁，请稍后再试。", "Too many requests. Please try again later.")
        case .invalid: return tr("未能读取额度，请检查 Codex 登录状态和版本。", "Can't read limits. Check your Codex sign-in and version.")
        }
    }
    static func from(_ error: [String: Any]) -> Self {
        let reason = (error["message"] as? String ?? "").lowercased()
        if error["code"] as? Int == -32601 { return .unsupported }
        if ["401", "sign in", "log in", "login", "auth", "api key", "apikey", "chatgpt account"].contains(where: reason.contains) { return .login }
        if reason.contains("429") { return .busy }
        if ["network", "connect", "send", "request", "dns", "fetch"].contains(where: reason.contains) { return .network }
        return .invalid
    }
}
