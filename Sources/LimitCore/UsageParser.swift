import Foundation
import CryptoKit

/// Decode only the fields needed by the menu. In particular, ignore credits, upsells,
/// and usage buckets specific to other models.
public enum UsageParser {
    private struct AccountResponse: Decodable {
        struct Account: Decodable {
            let type: String
            let planType: String?
            let email: String?
            let workspaceName: String?
        }
        let userId: String?
        let account: Account?
    }

    private struct LimitResponse: Decodable {
        struct Buckets: Decodable {
            let codex: Bucket?
        }
        let rateLimitsByLimitId: Buckets?
        let rateLimits: Bucket?
    }

    private struct Bucket: Decodable {
        let limitId: String?
        let planType: String?
        let primary: Window?
        let secondary: Window?
    }

    private struct Window: Decodable {
        let windowDurationMins: Int?
        let usedPercent: Int?
        let resetsAt: Int64?

        var value: UsageWindow {
            let minutes = windowDurationMins.flatMap { $0 > 0 ? $0 : nil }
            let remaining = usedPercent.map { 100 - min(100, max(0, $0)) }
            let date = resetsAt.map { Date(timeIntervalSince1970: TimeInterval($0)) }
            return UsageWindow(minutes: minutes, remaining: remaining, resetsAt: date)
        }
    }

    public static func account(from data: Data) throws -> AccountContext {
        guard let response = try? JSONDecoder().decode(AccountResponse.self, from: data) else {
            throw UsageError.incompatible
        }
        guard let account = response.account else { throw UsageError.signedOut }
        guard account.type == "chatgpt" else { throw UsageError.unsupportedLogin }
        let user = response.userId ?? account.email?.lowercased() ?? ""
        let key = [user, account.workspaceName ?? "", account.planType ?? ""].joined(separator: "\u{0}")
        let identifier = user.isEmpty ? "" : Data(SHA256.hash(data: Data(key.utf8))).base64EncodedString()
        return AccountContext(identifier: identifier, plan: account.planType)
    }

    public static func snapshot(from data: Data, account: AccountContext) throws -> UsageSnapshot {
        guard let response = try? JSONDecoder().decode(LimitResponse.self, from: data) else {
            throw UsageError.incompatible
        }
        guard let bucket = response.rateLimitsByLimitId?.codex ?? response.rateLimits,
              bucket.limitId == nil || bucket.limitId == "codex" else {
            throw UsageError.noData
        }
        let windows = [bucket.primary, bucket.secondary].compactMap { $0?.value }
            .sorted { ($0.minutes ?? Int.max) < ($1.minutes ?? Int.max) }
        guard windows.contains(where: { $0.remaining != nil }) else { throw UsageError.noData }
        let plan = bucket.planType.flatMap { $0 == "unknown" ? nil : $0 } ?? account.plan
        return UsageSnapshot(
            account: AccountContext(identifier: account.identifier, plan: plan),
            windows: windows, updatedAt: Date()
        )
    }
}
