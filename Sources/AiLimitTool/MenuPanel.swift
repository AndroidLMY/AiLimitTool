import SwiftUI
import LimitCore

struct MenuPanel: View {
    @ObservedObject var store: QuotaStore
    @ObservedObject var options: SystemOptions

    var body: some View {
        VStack(spacing: 0) {
            header
            if store.inSettings { Divider() }
            if store.inSettings {
                preferences
            } else {
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    details(at: context.date)
                }
            }
            Divider()
            footer
        }
        .padding(.horizontal, 20)
        .frame(width: 348)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var header: some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(LinearGradient(
                    colors: [Color(red: 0.3, green: 0.67, blue: 1), Color(red: 0.08, green: 0.36, blue: 0.78)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ))
                .overlay {
                    Path { path in
                        path.move(to: .init(x: 9, y: 9.5))
                        path.addLine(to: .init(x: 15, y: 15.5))
                        path.addLine(to: .init(x: 9, y: 21.5))
                        path.move(to: .init(x: 17, y: 21.5))
                        path.addLine(to: .init(x: 22.5, y: 21.5))
                    }
                    .stroke(.white, style: StrokeStyle(lineWidth: 2.35, lineCap: .round, lineJoin: .round))
                }
                .frame(width: 31, height: 31)
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(.white.opacity(0.22), lineWidth: 0.7))
                .shadow(color: .blue.opacity(0.18), radius: 3, y: 1)
                .accessibilityHidden(true)
            Text(store.inSettings ? "设置" : "Codex")
                .font(.system(size: 17, weight: .semibold))
                .tracking(-0.38)
            if !store.inSettings, let plan = store.state.account?.planName {
                Text(plan)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 9).padding(.vertical, 3)
                    .background(.blue.opacity(0.15), in: Capsule())
                    .overlay(Capsule().strokeBorder(.blue.opacity(0.16), lineWidth: 0.6))
                    .help("套餐标识 · " + (store.state.account?.plan ?? plan))
            }
            Spacer()
            if store.inSettings {
                Button("完成") { store.inSettings = false }
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.blue)
                    .keyboardShortcut(.defaultAction)
            } else {
                HStack(spacing: 2) {
                    if store.refreshing {
                        ProgressView().controlSize(.small).frame(width: 32, height: 32)
                    } else {
                        Button { store.refresh() } label: {
                            PanelIcon(symbol: "arrow.clockwise")
                        }
                        .help("立即刷新").accessibilityLabel("立即刷新")
                        .keyboardShortcut("r", modifiers: .command)
                    }
                    Button {
                        options.message = nil
                        options.recheck()
                        store.inSettings = true
                    } label: {
                        PanelIcon(symbol: "gearshape")
                    }
                    .help("设置").accessibilityLabel("设置")
                    .keyboardShortcut(",", modifiers: .command)
                }
                .padding(2)
                .background(.primary.opacity(0.07), in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 0.7).allowsHitTesting(false))
            }
        }
        .font(.system(size: 15))
        .buttonStyle(.plain)
        .frame(height: 68)
    }

    @ViewBuilder
    private func details(at now: Date) -> some View {
        if let snapshot = store.state.snapshot {
            VStack(alignment: .leading, spacing: 19) {
                ForEach(snapshot.windows.indices, id: \.self) { index in
                    let window = snapshot.windows[index]
                    QuotaRow(window: window, now: now)
                }
                if let error = store.state.error {
                    Label("\(error.title)，显示上次查询结果", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange).font(.callout)
                } else if let wanted = store.cycle.minutes,
                          let selected = snapshot.selected(store.cycle, at: now), selected.minutes != wanted {
                    Text("\(store.cycle.title)额度暂不可用，菜单栏已临时显示\(selected.title)额度。")
                        .font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.top, 5)
            .padding(.bottom, 20)
        } else if store.refreshing || store.state.error == nil {
            Text("正在读取 Codex 额度…").foregroundStyle(.secondary).frame(height: 116)
        } else if let error = store.state.error {
            VStack(spacing: 9) {
                Label(error.title, systemImage: "exclamationmark.circle")
                    .font(.headline)
                Text(error.instructions)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                Button("重新查询") { store.refresh() }
                    .padding(.top, 3)
            }
            .padding(.vertical, 19)
        }
    }

    private var preferences: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text("菜单栏显示周期").font(.headline)
                Picker("菜单栏显示周期", selection: $store.cycle) {
                    ForEach(DisplayCycle.allCases, id: \.self) { cycle in
                        Text(cycle.title).tag(cycle)
                    }
                }
                .labelsHidden().pickerStyle(.segmented)
                Text("所选周期不可用时，临时显示其他可用周期。")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Divider()
            HStack {
                Text("自动刷新")
                Spacer()
                Picker("自动刷新", selection: $store.interval) {
                    ForEach(QuotaStore.intervals, id: \.self) { minutes in
                        Text("\(minutes) 分钟").tag(minutes)
                    }
                }
                .labelsHidden().pickerStyle(.segmented).frame(width: 211)
            }
            HStack {
                Text("登录时启动")
                Spacer()
                Toggle("登录时启动", isOn: Binding(
                    get: { options.launchAtLogin }, set: options.setLaunchAtLogin
                )).labelsHidden()
            }
            HStack {
                Text("低额度通知")
                Spacer()
                Toggle("低额度通知", isOn: Binding(
                    get: { options.notificationsEnabled }, set: options.setNotifications
                )).labelsHidden()
            }
            .help("每个周期剩余不超过 20% 和 10% 时各提醒一次")
            if let message = options.message {
                Text(message).font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            HStack {
                Text("账户来源")
                Spacer()
                Text("Codex CLI").foregroundStyle(.secondary)
            }
        }
        .toggleStyle(.switch)
        .padding(.vertical, 17)
    }

    private var footer: some View {
        HStack {
            if store.refreshing {
                Text("正在刷新…")
            } else if let date = store.state.snapshot?.updatedAt {
                Text("上次更新 " + QuotaTime.updated(date, now: Date()))
            } else {
                Text("尚未更新")
            }
            Spacer()
            Button { NSApp.terminate(nil) } label: {
                Label("退出", systemImage: "power")
                    .labelStyle(.titleAndIcon)
                    .padding(.vertical, 5)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("退出 AiLimitTool").accessibilityLabel("退出 AiLimitTool")
            .keyboardShortcut("q", modifiers: .command)
        }
        .font(.system(size: 12))
        .foregroundStyle(.primary.opacity(0.73))
        .frame(height: 50)
    }
}

private struct PanelIcon: View {
    let symbol: String
    @State private var hovered = false

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(Color.primary.opacity(hovered ? 1 : 0.8))
            .frame(width: 32, height: 32)
            .contentShape(Rectangle())
            .background(Color.primary.opacity(hovered ? 0.12 : 0), in: Circle())
            .onHover { hovered = $0 }
    }
}

private struct QuotaRow: View {
    let window: UsageWindow
    let now: Date
    @Environment(\.colorScheme) private var scheme

    private var remaining: Int? { window.isExpired(at: now) ? nil : window.remaining }
    private var tint: Color {
        switch remaining ?? 100 {
        case ...10: return .red
        case ...20: return .orange
        default: return scheme == .dark
            ? Color(red: 0.345, green: 0.651, blue: 1)
            : Color(red: 0.078, green: 0.471, blue: 0.929)
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(window.title + "额度").font(.system(size: 14, weight: .medium))
                Spacer()
                Text("剩余").foregroundStyle(.primary.opacity(0.7)).font(.callout)
                Text(remaining.map { "\($0)%" } ?? "—")
                    .font(.system(size: 19, weight: .semibold).monospacedDigit())
                    .foregroundStyle((remaining ?? 100) <= 20 ? tint : Color.primary)
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(.primary.opacity(0.13))
                    if let remaining, remaining > 0 {
                        Capsule().fill(tint.gradient)
                            .frame(width: proxy.size.width * CGFloat(remaining) / 100)
                    }
                }
            }
            .frame(height: 7)
            .accessibilityHidden(true)
            HStack(spacing: 4) {
                if let reset = window.resetsAt, reset > now {
                    Text(QuotaTime.reset(reset, now: now) + " 重置")
                    Spacer(minLength: 2)
                    Text(QuotaTime.countdown(to: reset, now: now))
                } else {
                    Text(window.resetsAt == nil ? "暂无重置时间" : "已到重置时间，等待更新")
                    Spacer()
                }
            }
            .font(.system(size: 12).monospacedDigit())
            .foregroundStyle(.primary.opacity(0.72))
            .lineLimit(1).minimumScaleFactor(0.9)
        }
        .accessibilityElement(children: .combine)
    }
}

extension UsageError {
    var title: String {
        switch self {
        case .missingCLI: return "找不到 Codex CLI"
        case .signedOut: return "尚未登录 Codex"
        case .unsupportedLogin: return "登录方式不支持套餐查询"
        case .noData: return "暂无额度信息"
        case .incompatible: return "Codex 接口不兼容"
        case .timeout: return "查询超时"
        case .connection: return "额度未更新"
        }
    }

    var instructions: String {
        switch self {
        case .missingCLI: return "请安装 Codex CLI 或 Codex 桌面应用，登录后重试。"
        case .signedOut, .unsupportedLogin: return "请在终端运行 codex login，使用 ChatGPT 账号登录后重试。"
        case .noData: return "Codex 暂未返回此账号的额度，请稍后重试。"
        case .incompatible: return "请更新本机的 Codex CLI 后重试。"
        case .timeout, .connection: return "请检查网络连接和 Codex 登录状态，然后重试。"
        }
    }
}
