import XCTest
@testable import LimitCore

final class UsageTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_750_000_000)
    private let account = AccountContext(identifier: "example", plan: "prolite")
    private let dual = #"""
    {
      "rateLimitsByLimitId":{
        "special":{"primary":{"usedPercent":100}},
        "codex":{
          "primary":{"windowDurationMins":10080,"usedPercent":28,"resetsAt":1750120000},
          "secondary":{"windowDurationMins":300,"usedPercent":66,"resetsAt":1750000030}
        }
      },
      "rateLimits":{"primary":{"usedPercent":1}}
    }
    """#

    private func parse(_ input: String) throws -> UsageSnapshot {
        try UsageParser.snapshot(from: Data(input.utf8), account: account)
    }

    func testPrefersCodexAndOrdersByDurationInsteadOfPosition() throws {
        let snapshot = try parse(dual)
        XCTAssertEqual(snapshot.windows.map(\.title), ["5 小时", "每周"])
        XCTAssertEqual(snapshot.windows.map(\.remaining), [34, 72])
        XCTAssertEqual(snapshot.account.planName, "Pro")
        var state = UsageState()
        state.update(snapshot)
        XCTAssertEqual(state.status(cycle: .automatic, at: now).title, "Pro | 5h 34%")
        XCTAssertEqual(state.status(cycle: .fiveHours, at: now).title, "Pro | 5h 34%")
        XCTAssertEqual(state.status(cycle: .weekly, at: now).title, "Pro | 周 72%")
    }

    func testFixedSelectionSurvivesMissingWindowThenRecovers() throws {
        var state = UsageState()
        let onlyWeek = try parse(#"{"rateLimits":{"primary":{"windowDurationMins":10080,"usedPercent":28},"secondary":null}}"#)
        XCTAssertEqual(onlyWeek.windows.count, 1)
        state.update(onlyWeek)
        XCTAssertEqual(state.status(cycle: .fiveHours, at: now).title, "Pro | 周 72%")
        state.update(try parse(dual))
        XCTAssertEqual(state.status(cycle: .fiveHours, at: now).title, "Pro | 5h 34%")
        state.update(try parse(#"{"rateLimits":{"primary":{"windowDurationMins":300,"usedPercent":100}}}"#))
        XCTAssertEqual(state.status(cycle: .weekly, at: now).title, "Pro | 5h 0%")
    }

    func testAutomaticChoosesLowerOrShorterIfEqual() throws {
        let lessWeek = try parse(dual.replacingOccurrences(of: ":28,", with: ":91,"))
        XCTAssertEqual(lessWeek.selected(.automatic, at: now)?.shortTitle, "周")
        let equal = try parse(dual.replacingOccurrences(of: ":28,", with: ":66,"))
        XCTAssertEqual(equal.selected(.automatic, at: now)?.shortTitle, "5h")
    }

    func testResetCannotInventFullQuotaOrShowOldValue() throws {
        let snapshot = try parse(dual)
        let reset = now.addingTimeInterval(30)
        XCTAssertEqual(snapshot.nextReset(after: now), reset)
        XCTAssertEqual(snapshot.selected(.fiveHours, at: reset)?.minutes, 10080)
        XCTAssertNil(snapshot.selected(.weekly, at: now.addingTimeInterval(120000)))
        XCTAssertNil(snapshot.nextReset(after: now.addingTimeInterval(120000)))
    }

    func testMissingPercentAndNonstandardDurations() throws {
        let snapshot = try parse(#"{"rateLimits":{"primary":{"windowDurationMins":15,"usedPercent":null},"secondary":{"windowDurationMins":120,"usedPercent":53}}}"#)
        XCTAssertNil(snapshot.windows[0].remaining)
        XCTAssertEqual(snapshot.windows[0].shortTitle, "15m")
        XCTAssertEqual(snapshot.selected(.automatic, at: now)?.shortTitle, "2h")
        XCTAssertEqual(snapshot.windows[1].remaining, 47)
        let unknown = try parse(#"{"rateLimits":{"primary":{"usedPercent":0}}}"#)
        XCTAssertEqual(unknown.windows.first?.title, "当前")
    }

    func testClampAndPlanReportedWithLimits() throws {
        let snapshot = try parse(#"{"rateLimits":{"planType":"plus","primary":{"usedPercent":-1},"secondary":{"usedPercent":200}}}"#)
        XCTAssertEqual(snapshot.account.planName, "Plus")
        XCTAssertEqual(snapshot.windows.map(\.remaining), [100, 0])
    }

    func testDoesNotUseUnrelatedEmptyOrMalformedBuckets() {
        for json in [
            #"{"rateLimits":{"limitId":"other","primary":{"usedPercent":10}}}"#,
            #"{"rateLimits":{"primary":null,"secondary":null}}"#,
            #"{"rateLimitsByLimitId":{"codex":{"primary":{}}}}"#
        ] {
            XCTAssertThrowsError(try parse(json)) { XCTAssertEqual($0 as? UsageError, .noData) }
        }
        XCTAssertThrowsError(try parse("invalid")) { XCTAssertEqual($0 as? UsageError, .incompatible) }
    }

    func testCacheRequiresSameVerifiedAccountAndTransientFailure() throws {
        let snapshot = try parse(dual)
        var state = UsageState()
        state.update(snapshot)
        state.fail(.timeout, account: account)
        XCTAssertEqual(state.status(cycle: .automatic, at: now).title, "Pro | 5h 34% !")
        state.fail(.connection, account: AccountContext(identifier: "other", plan: "plus"))
        XCTAssertNil(state.snapshot)
        XCTAssertEqual(state.status(cycle: .weekly, at: now).title, "Plus | —")
        state.update(snapshot)
        state.fail(.connection, account: nil)
        XCTAssertNil(state.snapshot)
        state.update(snapshot)
        state.fail(.signedOut, account: account)
        XCTAssertNil(state.account)
        XCTAssertNil(state.snapshot)
        XCTAssertEqual(state.status(cycle: .weekly, at: now).title, "Codex | —")
    }

    func testAccountIsolationAndAuthTypes() throws {
        let json = #"{"account":{"type":"chatgpt","planType":"plus","workspaceName":"Alpha","email":"sample@example.invalid"}}"#
        let primary = try UsageParser.account(from: Data(json.utf8))
        let secondary = try UsageParser.account(from: Data(json.replacingOccurrences(of: "Alpha", with: "Beta").utf8))
        XCTAssertFalse(primary.identifier.contains("@"))
        XCTAssertNotEqual(primary.identifier, secondary.identifier)
        XCTAssertThrowsError(try UsageParser.account(from: Data(#"{"account":{"type":"apiKey"}}"#.utf8))) {
            XCTAssertEqual($0 as? UsageError, .unsupportedLogin)
        }
        XCTAssertThrowsError(try UsageParser.account(from: Data(#"{"account":null}"#.utf8))) {
            XCTAssertEqual($0 as? UsageError, .signedOut)
        }
    }

    func testCountdownAtBoundaries() {
        XCTAssertEqual(QuotaTime.countdown(to: now, now: now), "等待更新")
        XCTAssertEqual(QuotaTime.countdown(to: now.addingTimeInterval(42), now: now), "不到 1 分钟")
        XCTAssertEqual(QuotaTime.countdown(to: now.addingTimeInterval(8700), now: now), "还有 2 小时 25 分")
        XCTAssertEqual(QuotaTime.countdown(to: now.addingTimeInterval(500400), now: now), "还有 5 天 19 小时")
        XCTAssertTrue(QuotaTime.reset(now, now: now).hasPrefix("今天 "))
    }
}
