import Combine
import Foundation
import LimitCore
import ServiceManagement
import UserNotifications

@MainActor
final class SystemOptions: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    @Published private(set) var launchAtLogin = false
    @Published private(set) var notificationsEnabled = false
    @Published var message: String?

    private let isApp = Bundle.main.bundleURL.pathExtension == "app" && Bundle.main.bundleIdentifier != nil
    private let notificationKey = "lowQuotaNotifications"
    private var permissionTask: Task<Void, Never>?
    private var accountID: String?
    private var alerts: [Int: Alert] = [:]
    private struct Alert: Equatable {
        let reset: Date?
        let threshold: Int
    }

    override init() {
        super.init()
        guard isApp else { return }
        UNUserNotificationCenter.current().delegate = self
        recheck()
    }

    func recheck() {
        guard isApp else { return }
        launchAtLogin = SMAppService.mainApp.status == .enabled
        guard permissionTask == nil, UserDefaults.standard.bool(forKey: notificationKey) else { return }
        checkNotifications(request: false)
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        guard isApp else {
            message = "请从 AiLimitTool.app 设置登录时启动。"
            return
        }
        message = nil
        let service = SMAppService.mainApp
        do {
            if enabled && service.status == .notRegistered {
                try service.register()
            } else if !enabled && (service.status == .enabled || service.status == .requiresApproval) {
                try service.unregister()
            }
        } catch {
            message = "无法更改登录项，请将应用放入「应用程序」后重试。"
        }
        launchAtLogin = service.status == .enabled
        if service.status == .requiresApproval {
            message = "请在「系统设置 → 通用 → 登录项」允许 AiLimitTool 启动。"
        } else if launchAtLogin != enabled && message == nil {
            message = "登录项暂不可用，请稍后重试。"
        }
    }

    func setNotifications(_ enabled: Bool) {
        guard isApp else {
            message = "请从 AiLimitTool.app 设置额度通知。"
            return
        }
        message = nil
        permissionTask?.cancel()
        permissionTask = nil
        if enabled {
            checkNotifications(request: true)
        } else {
            notificationsEnabled = false
            UserDefaults.standard.set(false, forKey: notificationKey)
        }
    }

    private func checkNotifications(request: Bool) {
        permissionTask = Task {
            let center = UNUserNotificationCenter.current()
            do {
                let granted: Bool
                if request {
                    granted = try await center.requestAuthorization(options: [.alert])
                } else {
                    let status = await center.notificationSettings().authorizationStatus
                    granted = status == .authorized || status == .provisional
                }
                guard !Task.isCancelled else { return }
                notificationsEnabled = granted
                UserDefaults.standard.set(granted, forKey: notificationKey)
                if !granted {
                    message = "请在「系统设置 → 通知」允许 AiLimitTool 发送通知后重试。"
                }
            } catch {
                guard !Task.isCancelled else { return }
                message = "暂时无法获取通知权限，请稍后重试。"
            }
            permissionTask = nil
        }
    }

    func observeUsage(_ snapshot: UsageSnapshot) {
        guard notificationsEnabled else { return }
        // Keep the account identity and warning history in memory only.
        if accountID != snapshot.account.identifier {
            accountID = snapshot.account.identifier
            alerts.removeAll()
        }
        for window in snapshot.windows {
            guard let remaining = window.remaining else { continue }
            let key = window.minutes ?? 0
            let reset = window.resetsAt
            if let reset, reset <= snapshot.updatedAt { continue }
            if let last = alerts[key] {
                if let previous = last.reset {
                    if previous <= snapshot.updatedAt || (reset.map { abs($0.timeIntervalSince(previous)) > 60 } ?? false) {
                        alerts[key] = nil
                    }
                } else if remaining > 20 {
                    // With no reset time, recovery above the warning band signals a new cycle.
                    alerts[key] = nil
                }
            }
            guard remaining <= 20 else { continue }
            let threshold = remaining <= 10 ? 10 : 20
            if let last = alerts[key], last.threshold <= threshold { continue }
            let alert = Alert(reset: reset ?? alerts[key]?.reset, threshold: threshold)
            alerts[key] = alert

            let content = UNMutableNotificationContent()
            content.title = remaining == 0 ? "Codex 额度已用完" : "Codex 额度提醒"
            content.body = "\(window.title)额度剩余 \(remaining)%。"
            let request = UNNotificationRequest(identifier: "codex-\(key)", content: content, trigger: nil)
            UNUserNotificationCenter.current().add(request) { [weak self, id = snapshot.account.identifier] error in
                guard error != nil else { return }
                Task { @MainActor in
                    guard let self, self.accountID == id, self.alerts[key] == alert else { return }
                    self.alerts[key] = nil
                    self.message = "通知发送失败，请检查系统通知权限。"
                }
            }
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }
}
