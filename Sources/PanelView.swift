import SwiftUI

private enum Ink {
    static let iris = Color(red: 0.38, green: 0.34, blue: 0.96)
    static let mint = Color(red: 0.03, green: 0.66, blue: 0.55)
    static func color(weekly: Bool, dark: Bool) -> Color {
        if weekly { return dark ? Color(red: 0.28, green: 0.86, blue: 0.73) : Color(red: 0, green: 0.54, blue: 0.46) }
        return dark ? Color(red: 0.64, green: 0.64, blue: 1) : iris
    }
}

private struct Tile: ViewModifier {
    @Environment(\.colorScheme) var scheme
    func body(content: Content) -> some View {
        content.background(scheme == .dark ? Color.white.opacity(0.06) : .white,
                           in: RoundedRectangle(cornerRadius: 17, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous)
                .strokeBorder(Color.primary.opacity(scheme == .dark ? 0.08 : 0.055), lineWidth: 0.75))
    }
}

private struct SmallIcon: View {
    let symbol: String
    let tip: String
    var isBusy: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if isBusy { ProgressView().controlSize(.small) }
                else { Image(systemName: symbol).font(.system(size: 15, weight: .medium)) }
            }
            .foregroundStyle(Color.secondary)
            .frame(width: 29, height: 29)
            .background(Color.primary.opacity(0.045), in: Circle())
            .contentShape(Rectangle())
        }
        .disabled(isBusy).buttonStyle(.plain).help(tip).accessibilityLabel(tip)
    }
}

private struct Dial: View {
    let window: LimitWindow
    let now: Date
    var weekly: Bool { window.windowDurationMins == 10_080 }
    @Environment(\.colorScheme) var scheme
    private var fraction: Double { window.expired(at: now) ? 0 : window.remaining / 100 }
    private var accent: Color {
        if window.expired(at: now) { return .secondary }
        if fraction <= 0.1 { return .orange }
        return Ink.color(weekly: weekly, dark: scheme == .dark)
    }
    private var start: Color {
        if fraction <= 0.1 { return .red }
        return weekly ? Color(red: 0.23, green: 0.84, blue: 0.74) : Color(red: 0.54, green: 0.54, blue: 1)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: weekly ? "calendar" : "bolt.fill")
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(accent)
                Text(window.label).font(.system(size: 14, weight: .semibold))
            }
            .frame(height: 19).padding(.bottom, 14)
            ZStack {
                Circle().stroke(accent.opacity(0.12), lineWidth: 9)
                if fraction > 0 {
                    Circle().trim(from: 0, to: fraction)
                        .stroke(LinearGradient(colors: [start, accent], startPoint: .leading, endPoint: .trailing),
                                style: StrokeStyle(lineWidth: 9, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Circle().fill(.white).frame(width: 4, height: 4)
                        .offset(y: -51).rotationEffect(.degrees(360 * fraction))
                }
                VStack(spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 1) {
                        Text(window.amount(at: now)).font(.system(size: 32, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        if !window.expired(at: now) {
                            Text("%").font(.system(size: 15, weight: .semibold, design: .rounded))
                        }
                    }.foregroundStyle(fraction <= 0.1 ? accent : .primary)
                     .minimumScaleFactor(0.8).lineLimit(1).frame(maxWidth: 82)
                    Text(tr("剩余", "left")).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                }
            }
            .frame(width: 102, height: 102)
            .padding(.bottom, 16)
            Text(window.reset == nil ? tr("重置时间", "Reset time") : window.countdown(at: now) + (window.expired(at: now) ? "" : tr("后重置", " to reset")))
                .font(.system(size: 13, weight: .medium)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.8)
            Text(window.reset == nil ? tr("暂未提供", "Unavailable") : window.resetText(at: now))
                .font(.system(size: 12)).monospacedDigit().foregroundStyle(.secondary)
                .padding(.top, 4).lineLimit(1).minimumScaleFactor(0.85)
        }
        .padding(.vertical, 17).padding(.horizontal, 6)
        .frame(maxWidth: .infinity)
        .modifier(Tile())
        .accessibilityElement(children: .combine)
    }
}

private struct PaceView: View {
    let pace: Pace
    @Environment(\.colorScheme) var scheme
    var color: Color { Ink.color(weekly: true, dark: scheme == .dark) }
    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 4) {
                Text(tr("本周用量节奏", "Weekly pace"))
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                Text(tr("日均可用", "Daily budget")).foregroundStyle(.secondary)
                Text(String(format: "%.1f%%", pace.dailyBudget))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(color)
            }
            GeometryReader { geo in
                let width = geo.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.secondary.opacity(0.14)).frame(height: 7)
                    Capsule().fill(LinearGradient(colors: [Ink.mint, color], startPoint: .leading, endPoint: .trailing))
                        .frame(width: width * pace.used, height: 7)
                    Capsule().fill(Color.primary).frame(width: 2, height: 13)
                        .overlay(Capsule().stroke(scheme == .dark ? Color(white: 0.18) : .white, lineWidth: 0.8))
                        .offset(x: (width - 2) * pace.elapsed)
                }.frame(height: 7)
            }.frame(height: 7)
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 7, height: 7)
                Text(tr("已用 ", "Used ") + String(format: "%.0f%%", pace.used * 100))
                Spacer()
                Capsule().fill(Color.primary).frame(width: 2, height: 9)
                Text(tr("时间已过 ", "Time elapsed ") + String(format: "%.1f%%", pace.elapsed * 100))
            }.foregroundStyle(.secondary).monospacedDigit()
        }
        .font(.system(size: 12))
        .padding(15).modifier(Tile())
        .help(tr("日均可用为剩余额度除以本周期剩余天数，不足一天按一天计算。", "Remaining weekly allowance divided by days left, with a minimum of one day."))
    }
}

struct PanelView: View {
    @ObservedObject var store: Store
    @Environment(\.colorScheme) var scheme
    let openDashboard: () -> Void
    let openSettings: () -> Void
    let quit: () -> Void

    var body: some View {
        VStack(spacing: 13) {
            if store.settings {
                preferences
            } else {
                header
                dashboard
                footer
            }
        }
        .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 15)
        .frame(width: Store.width)
        .fixedSize(horizontal: false, vertical: true)
        .background(LinearGradient(colors: scheme == .dark
            ? [Color(red: 0.126, green: 0.127, blue: 0.17), Color(red: 0.095, green: 0.102, blue: 0.125)]
            : [Color(red: 0.946, green: 0.95, blue: 0.985), Color(red: 0.96, green: 0.967, blue: 0.979)],
            startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius: 23, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 23, style: .continuous)
            .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.8))
        .tint(Ink.iris)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 35, height: 35)
            Text(store.name).font(.system(size: 17, weight: .bold)).lineLimit(1)
            if let plan = store.group?.plan {
                Text(plan).font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Ink.color(weekly: false, dark: scheme == .dark))
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Ink.iris.opacity(0.1), in: Capsule()).lineLimit(1)
            }
            Spacer(minLength: 0)
            SmallIcon(symbol: "arrow.clockwise", tip: tr("立即刷新", "Refresh") + "  ⌘R",
                      isBusy: store.loading, action: store.refresh)
            SmallIcon(symbol: "gearshape", tip: tr("设置", "Settings") + "  ⌘,", action: openSettings)
        }
    }

    @ViewBuilder private var dashboard: some View {
        if let group = store.group {
            HStack(spacing: 11) {
                ForEach(Array(group.windows.enumerated()), id: \.offset) { _, window in
                    Dial(window: window, now: store.now)
                }
            }
            if let pace = Pace(group.weekly, at: store.now) { PaceView(pace: pace) }
            if let error = store.failure {
                Label(tr("上次读数 · ", "Last reading · ") + error.message,
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 12)).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
        } else {
            VStack(spacing: 12) {
                if store.loading {
                    ProgressView().controlSize(.small)
                    Text(tr("正在读取 Codex 额度…", "Reading Codex limits…"))
                } else {
                    Image(systemName: "gauge.with.needle").font(.title).foregroundStyle(Ink.iris)
                    Text(store.failure?.message ?? tr("正在准备", "Getting ready"))
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    HStack {
                        if store.failure == .missingCLI || store.failure == .login || store.failure == .unsupported {
                            Link(tr("安装与登录指南", "Setup guide"), destination: URL(string: "https://developers.openai.com/codex/cli/")!)
                        }
                        Button(tr("重试", "Retry"), action: store.refresh).buttonStyle(.bordered)
                    }
                }
            }.font(.system(size: 13)).padding(24).frame(maxWidth: .infinity, minHeight: 160).modifier(Tile())
        }
    }

    private var footer: some View {
        HStack(spacing: 6) {
            Circle().fill(store.failure != nil || store.expired ? Color.orange :
                          (store.loading ? Ink.iris : Ink.mint)).frame(width: 6, height: 6)
            Text(store.age).foregroundStyle(.secondary)
            Spacer()
            Button(action: openDashboard) {
                HStack(spacing: 4) {
                    Text(tr("官方用量页", "Usage dashboard"))
                    Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .semibold))
                }
            }.buttonStyle(.plain).foregroundStyle(Ink.color(weekly: false, dark: scheme == .dark))
        }
        .font(.system(size: 12, weight: .medium)).padding(.horizontal, 4).padding(.vertical, 1)
    }

    private func row<Control: View>(_ icon: String, _ name: String, @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).foregroundStyle(.secondary).frame(width: 16)
            Text(name).lineLimit(1)
            Spacer(minLength: 4)
            control().labelsHidden().accessibilityLabel(name)
        }.font(.system(size: 13)).frame(minHeight: 26)
    }

    @ViewBuilder private var preferences: some View {
        HStack {
            SmallIcon(symbol: "chevron.left", tip: tr("返回", "Back")) {
                store.settings = false
                store.note = nil
            }
            Text(tr("设置", "Settings")).font(.system(size: 17, weight: .bold))
            Spacer()
            Text("QuotaBar  1.0").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
        }
        VStack(spacing: 8) {
            if let groups = store.report?.groups, groups.count > 1 {
                row("square.stack", tr("额度组", "Limit group")) {
                    Picker("Limit", selection: Binding(get: { store.groupID }, set: { store.selected = $0 })) {
                        ForEach(groups.keys.sorted(), id: \.self) { id in Text(groups[id]?.limitName ?? id).tag(id) }
                    }.frame(maxWidth: 160)
                }
                Divider()
            }
            row("menubar.rectangle", tr("菜单栏显示", "Menu bar")) {
                Picker("Display", selection: $store.mode) {
                    ForEach(StatusMode.allCases, id: \.self) { Text($0.title).tag($0) }
                }.frame(width: 145, alignment: .trailing)
            }
            Divider()
            row("arrow.clockwise", tr("自动刷新", "Refresh every")) {
                Picker("Interval", selection: $store.interval) {
                    ForEach([1, 3, 5, 15], id: \.self) { n in Text(tr("\(n) 分钟", "\(n) min")).tag(n) }
                }.frame(width: 145, alignment: .trailing)
            }
            Divider()
            row("globe", tr("语言", "Language")) {
                Picker("Language", selection: $store.language) {
                    Text(tr("跟随系统", "System")).tag("auto")
                    Text("简体中文").tag("zh")
                    Text("English").tag("en")
                }.frame(width: 145, alignment: .trailing)
            }
        }.padding(14).modifier(Tile())
        VStack(spacing: 8) {
            row("cursorarrow", tr("悬停展开", "Show on hover")) { Toggle("Hover", isOn: $store.hover) }
            Divider()
            row("bell", tr("剩余 ≤ 10% 及恢复时提醒", "Alert at 10% and on recovery")) {
                Toggle("Alerts", isOn: Binding(get: { store.alerts }, set: store.setAlerts))
            }
            Divider()
            row("power", tr("登录时启动", "Launch at login")) {
                Toggle("Login", isOn: Binding(get: { store.autostart }, set: store.setAutostart))
            }
        }.toggleStyle(.switch).controlSize(.small).padding(14).modifier(Tile())
        if let note = store.note {
            Text(note).font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
        }
        HStack {
            Text(tr("数据来自本机 Codex", "Source · local Codex")).foregroundStyle(.secondary)
            Spacer()
            Button(tr("退出 QuotaBar", "Quit QuotaBar"), action: quit).buttonStyle(.plain)
        }.font(.system(size: 12)).padding(.horizontal, 4)
    }
}
