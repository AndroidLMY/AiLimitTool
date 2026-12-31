import Foundation

public enum UsageError: Error, Sendable, Equatable {
    case missingCLI, signedOut, unsupportedLogin, noData, incompatible, timeout, connection
}

public struct AccountContext: Sendable, Equatable {
    // Used only to compare successive responses. Never persist or display this identifier.
    public let identifier: String
    public let plan: String?

    public var planName: String? {
        switch plan?.lowercased() {
        case "free": return "Free"
        case "go": return "Go"
        case "plus": return "Plus"
        case "pro", "prolite", "promax": return "Pro"
        case "team": return "Team"
        case "self_serve_business_prolite", "self_serve_business_usage_based", "business": return "Business"
        case "ent26", "enterprise_cbp_automation", "enterprise_cbp_usage_based", "enterprise": return "Enterprise"
        case "edu": return "Edu"
        case "edu_plus": return "Edu Plus"
        case "edu_pro": return "Edu Pro"
        case "sci": return "Sci"
        case "sci_plus": return "Sci Plus"
        default: return nil
        }
    }
}

public struct UsageWindow: Sendable, Equatable {
    public let minutes: Int?
    public let remaining: Int?
    public let resetsAt: Date?

    public var title: String { label(compact: false) }
    public var shortTitle: String { label(compact: true) }

    private func label(compact: Bool) -> String {
        guard let minutes else { return compact ? "" : "当前" }
        if minutes == 10_080 { return compact ? "周" : "每周" }
        if minutes % 1440 == 0 { return "\(minutes / 1440)" + (compact ? "d" : " 天") }
        if minutes % 60 == 0 { return "\(minutes / 60)" + (compact ? "h" : " 小时") }
        return "\(minutes)" + (compact ? "m" : " 分钟")
    }

    public func isExpired(at now: Date) -> Bool {
        guard let resetsAt else { return false }
        return resetsAt <= now
    }
}

public enum DisplayCycle: String, CaseIterable, Sendable {
    case automatic, fiveHours, weekly

    public var title: String {
        switch self {
        case .automatic: return "自动（剩余最少）"
        case .fiveHours: return "5 小时"
        case .weekly: return "每周"
        }
    }

    public var minutes: Int? {
        switch self {
        case .automatic: return nil
        case .fiveHours: return 300
        case .weekly: return 10_080
        }
    }
}

public struct UsageSnapshot: Sendable, Equatable {
    public let account: AccountContext
    public let windows: [UsageWindow]
    public let updatedAt: Date

    public func selected(_ cycle: DisplayCycle, at now: Date) -> UsageWindow? {
        let available = windows.filter { $0.remaining != nil && !$0.isExpired(at: now) }
        if let minutes = cycle.minutes, let match = available.first(where: { $0.minutes == minutes }) {
            return match
        }
        // Windows are sorted shortest first, including in the event of a tie.
        return available.min { ($0.remaining ?? 101) < ($1.remaining ?? 101) }
    }

    public func nextReset(after now: Date) -> Date? {
        windows.compactMap(\.resetsAt).filter { $0 > now }.min()
    }
}

/// Preserve a last known value only after the CLI has confirmed the same account.
public struct UsageState: Sendable {
    public private(set) var snapshot: UsageSnapshot?
    public private(set) var account: AccountContext?
    public private(set) var error: UsageError?

    public init() {}

    public mutating func update(_ value: UsageSnapshot) {
        snapshot = value
        account = value.account
        error = nil
    }

    public mutating func fail(_ reason: UsageError, account current: AccountContext?) {
        if (reason != .connection && reason != .timeout) ||
            current?.identifier.isEmpty != false ||
            current?.identifier != snapshot?.account.identifier {
            snapshot = nil
        }
        account = (reason == .signedOut || reason == .unsupportedLogin) ? nil : current
        error = reason
    }

    public func status(cycle: DisplayCycle, at now: Date) -> MenuStatus {
        MenuStatus(plan: account?.planName ?? "Codex", window: snapshot?.selected(cycle, at: now),
                   stale: error != nil)
    }
}

public struct MenuStatus: Sendable {
    public let plan: String
    public let window: UsageWindow?
    public let stale: Bool

    public var quota: String {
        guard let window, let value = window.remaining else { return "—" }
        let period = window.shortTitle.isEmpty ? "" : window.shortTitle + " "
        return "\(period)\(value)%" + (stale ? " !" : "")
    }

    public var title: String {
        "\(plan) | \(quota)"
    }
}
