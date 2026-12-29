import Foundation

@main
struct Checks {
    static var passed = 0
    static func check(_ value: @autoclosure () -> Bool, _ description: String) {
        if !value() { fatalError("Failed: " + description) }
        passed += 1
    }

    static func main() throws {
        UserDefaults.standard.setVolatileDomain(["language": "zh"], forName: UserDefaults.argumentDomain)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func sample(_ used: Double, _ minutes: Int?, _ left: Double?) -> LimitWindow {
            LimitWindow(usedPercent: used, windowDurationMins: minutes,
                        resetsAt: left.map { now.timeIntervalSince1970 + $0 })
        }
        let short = sample(37, 300, 3660)
        check(short.amount(at: now) == "63", "remaining, not used")
        check(short.label == "5 小时", "window length")
        check(short.countdown(at: now) == "1 小时 1 分", "hour countdown")
        check(short.countdown(at: now.addingTimeInterval(3659.9)) == "1 秒", "last second")
        check(short.amount(at: now.addingTimeInterval(3660)) == "—", "expired value hidden")
        check(short.countdown(at: now.addingTimeInterval(3660)) == "等待更新", "pending reset")
        check(sample(132, nil, nil).remaining == 0, "over limit")
        check(sample(-1, nil, nil).remaining == 100, "negative")
        check(sample(99.6, nil, 20).amount(at: now) == "<1", "small fraction")
        check(sample(8, 60, nil).reset == nil, "missing reset")
        check(sample(8, nil, nil).label == "额度窗口", "no invented duration")
        check(!sample(8, 1440, nil).expired(at: now), "unknown reset is not expired")
        let week = sample(30, 10080, 302400)
        check(week.countdown(at: now) == "3 天 12 小时", "multi-day countdown")
        let pace = Pace(week, at: now)!
        check(pace.elapsed == 0.5 && pace.used == 0.3 && pace.dailyBudget == 20, "pace")
        check(Pace(sample(50, 10080, 120), at: now)?.dailyBudget == 50, "partial final day")
        check(Pace(short, at: now) == nil, "no pace without a week")
        check(Pace(sample(3, 10080, 604801), at: now) == nil, "inconsistent date")
        check(Pace(sample(3, 10080, -1), at: now) == nil, "past week")
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let midnight = calendar.startOfDay(for: now)
        let nextDay = LimitWindow(usedPercent: 50, windowDurationMins: 300, resetsAt: midnight.timeIntervalSince1970 + 86460)
        check(nextDay.resetText(at: midnight, calendar: calendar) == "明天 00:01", "tomorrow in specified zone")
        let data = Data(#"{"rateLimits":{"limitId":"codex","primary":{"usedPercent":20,"windowDurationMins":10080},"secondary":{"usedPercent":95,"windowDurationMins":300}},"rateLimitsByLimitId":{"extra":{"primary":{"usedPercent":19}},"empty":{}}}"#.utf8)
        let report = try JSONDecoder().decode(Report.self, from: data)
        check(report.groups.count == 2, "merge and filter groups")
        check(report.preferred("not-found") == "codex", "default fallback")
        check(report.preferred("extra") == "extra", "preserve selection")
        check(report.groups["codex"]?.windows.first?.remaining == 5, "sort by duration")
        check(report.groups["codex"]?.weekly?.remaining == 80, "weekly in primary")
        check(report.groups["extra"]?.weekly == nil, "no fictitious weekly")
        check(ReadFailure.from(["message": "Auth required"]) == .login, "login")
        check(ReadFailure.from(["message": "429"]) == .busy, "throttle")
        check(ReadFailure.from(["message": "network unavailable"]) == .network, "network")
        check(ReadFailure.from(["code": -32601]) == .unsupported, "unknown method")
        try testTransport()
        print("Passed \(passed) checks.")
    }

    static func testTransport() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let cli = dir.appendingPathComponent("codex")
        func mock(_ response: String) throws {
            let body = """
            #!/bin/sh
            read -r init
            case "$init" in *initialize*) ;; *) exit 1 ;; esac
            echo '{"id":1,"result":{}}'
            read -r ready
            read -r request
            case "$request" in *account/rateLimits/read*) ;; *) exit 1 ;; esac
            echo '{"method":"notification"}'
            echo '{"id":22,"result":{}}'
            \(response)
            """
            try body.write(to: cli, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: cli.path)
        }
        try mock("""
            printf '%s' '{"id":2,"result":{"rateLimits":{"primary":'
            echo '{"usedPercent":42}}}}'
            """)
        let response = try CodexClient.read(from: cli)
        check(response.groups["codex"]?.windows.first?.remaining == 58, "fragmented JSON and unrelated packets")
        func failure(_ url: URL?) -> ReadFailure? {
            do { _ = try CodexClient.read(from: url, timeout: 0.4); return nil }
            catch { return error as? ReadFailure }
        }
        check(failure(nil) == .missingCLI, "missing binary")
        try mock("echo '{\"id\":2,\"result\":{\"rateLimits\":{}}}'")
        check(failure(cli) == .empty, "no windows")
        try mock("echo '{\"id\":2,\"error\":{\"message\":\"401\"}}'")
        check(failure(cli) == .login, "unauthorized")
        try mock("echo 'malformed'")
        check(failure(cli) == .invalid, "unexpected close")
        try mock("exec sleep 2")
        check(failure(cli) == .timeout, "hung server")
    }
}
