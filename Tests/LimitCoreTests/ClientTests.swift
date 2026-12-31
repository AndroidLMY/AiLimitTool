import Foundation
import XCTest
@testable import LimitCore

final class ClientTests: XCTestCase {
    // Tests use a disposable stdio peer, never a real Codex installation.
    private func client(_ script: String, timeout: TimeInterval = 3) throws -> CodexClient {
        let fm = FileManager.default
        let url = fm.temporaryDirectory.appendingPathComponent("fake-codex-" + UUID().uuidString)
        let header = #"""
        #!/bin/sh
        set -eu
        [ "$1" = "app-server" ] && [ "$2" = "--stdio" ] || exit 1
        expect() {
            IFS= read -r line
            case "$line" in
                *"$1"*) ;;
                *) exit 2 ;;
            esac
        }
        expect '"initialize"'
        printf '%s\n' '{"method":"account/updated"}' '{"id":14,"result":{}}' '{"id":1,"result":{}}'
        expect '"initialized"'
        expect '"refreshToken":false'
        """#
        try (header + "\n" + script + "\n").write(to: url, atomically: true, encoding: .utf8)
        addTeardownBlock { try? fm.removeItem(at: url) }
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
        return CodexClient(executable: url, timeout: timeout)
    }

    private let account = #"""
    echo '{"id":2,"result":{"account":{"type":"chatgpt","planType":"plus","email":"test@example.invalid"}}}'
    expect '"id":3'

    """#

    func testConversationWithNotificationsAndChunkedResult() async throws {
        let cli = try client(account + #"""
        printf '%s' '{"id":3,"res'
        sleep 0.03
        echo 'ult":{"rateLimits":{"primary":{"windowDurationMins":300,"usedPercent":44}}}}'
        """#)
        let result = try await cli.fetch()
        XCTAssertEqual(result.account.plan, "plus")
        XCTAssertEqual(result.windows.first?.remaining, 56)
    }

    func testSignedOut() async throws {
        let cli = try client(#"echo '{"id":2,"result":{"account":null}}'"#)
        do {
            _ = try await cli.fetch()
            XCTFail("Expected a sign-in error")
        } catch let failure as FetchFailure {
            XCTAssertEqual(failure.reason, .signedOut)
            XCTAssertNil(failure.account)
        }
    }

    func testRateLimitFailureKeepsAccount() async throws {
        for (script, expected): (String, UsageError) in [
            (#"echo '{"id":3,"error":{"code":-32601}}'"#, .incompatible),
            (#"echo '{"id":3,"error":{"code":-32000}}'"#, .connection),
            ("exit 1", .connection),
            ("echo malformed", .incompatible),
            ("/usr/bin/head -c 4194305 /dev/zero", .incompatible)
        ] {
            let cli = try client(account + script)
            do {
                _ = try await cli.fetch()
                XCTFail("Expected a failed query")
            } catch let failure as FetchFailure {
                XCTAssertEqual(failure.reason, expected, script)
                XCTAssertEqual(failure.account?.plan, "plus")
            }
        }
    }

    func testTimeoutRetainsVerifiedAccount() async throws {
        let cli = try client(account + "read blocked", timeout: 1.5)
        do {
            _ = try await cli.fetch()
            XCTFail("Expected deadline to expire")
        } catch let failure as FetchFailure {
            XCTAssertEqual(failure.reason, .timeout)
            XCTAssertEqual(failure.account?.plan, "plus")
        }
    }

    func testCancellationInterruptsRead() async throws {
        let cli = try client(account + "read blocked")
        let task = Task { try await cli.fetch() }
        try await Task.sleep(nanoseconds: 100_000_000)
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("Expected cancellation")
        } catch is CancellationError {}
    }
}
