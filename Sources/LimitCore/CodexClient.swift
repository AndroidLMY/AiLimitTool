import Darwin
import Foundation

/// Account identity is kept in memory only, so a failed refresh can be matched
/// to a previous snapshot without showing another account's data.
public struct FetchFailure: Error, Sendable {
    public let account: AccountContext?
    public let reason: UsageError

    public init(account: AccountContext?, reason: UsageError) {
        self.account = account
        self.reason = reason
    }
}

public struct CodexClient: Sendable {
    private let executable: URL?
    private let timeout: TimeInterval

    public init() {
        self.init(executable: nil, timeout: 20)
    }

    init(executable: URL?, timeout: TimeInterval) {
        self.executable = executable
        self.timeout = timeout
    }

    public func fetch() async throws -> UsageSnapshot {
        // Closing the write end interrupts poll immediately, including during
        // a network stall. Keep blocking subprocess I/O off Swift's executors.
        let cancellation = Pipe()
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { completion in
                DispatchQueue.global(qos: .utility).async {
                    completion.resume(with: Result {
                        try query(cancellation: cancellation.fileHandleForReading)
                    })
                }
            }
        } onCancel: {
            try? cancellation.fileHandleForWriting.close()
        }
    }

    private func query(cancellation: FileHandle) throws -> UsageSnapshot {
        var account: AccountContext?
        do {
            let installation = try Installation(executable: executable)
            var rpc = Session(cancellation: cancellation, timeout: timeout)
            try rpc.start(installation)
            defer { rpc.stop() }

            try rpc.send("initialize", id: 1, params: [
                "clientInfo": ["name": "ailimittool", "title": "AiLimitTool", "version": "1.0.0"]
            ])
            _ = try rpc.result(id: 1)
            try rpc.send("initialized")
            try rpc.send("account/read", id: 2, params: ["refreshToken": false])
            let context = try UsageParser.account(from: rpc.result(id: 2))
            account = context
            try rpc.send("account/rateLimits/read", id: 3)
            return try UsageParser.snapshot(from: rpc.result(id: 3), account: context)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw FetchFailure(account: account, reason: error as? UsageError ?? .connection)
        }
    }
}

private struct Installation {
    let executable: URL
    let environment: [String: String]

    init(executable override: URL?) throws {
        let fm = FileManager.default
        var env = ProcessInfo.processInfo.environment
        let home = fm.homeDirectoryForCurrentUser.path
        // Finder and login items don't inherit the user's interactive shell PATH.
        var directories = (env["PATH"] ?? "").split(separator: ":").map(String.init)
            .filter { $0.hasPrefix("/") }
        for directory in ["/opt/homebrew/bin", "/usr/local/bin", home + "/.local/bin",
                          home + "/.npm-global/bin", home + "/.volta/bin",
                          "/usr/bin", "/bin", "/usr/sbin", "/sbin"] where !directories.contains(directory) {
            directories.append(directory)
        }
        env["PATH"] = directories.joined(separator: ":")
        environment = env

        var candidates = directories.map { $0 + "/codex" }
        for root in ["/Applications", home + "/Applications"] {
            for name in ["ChatGPT", "Codex"] {
                let resources = root + "/" + name + ".app/Contents/Resources"
                candidates += [resources + "/codex-cli/bin/codex",
                               resources + "/codex-cli/CodexCLI.app/Contents/MacOS/codex",
                               resources + "/codex"]
            }
        }
        if let override { candidates = [override.path] }
        for path in candidates where fm.isExecutableFile(atPath: path) {
            let url = URL(fileURLWithPath: path)
            if url.resolvingSymlinksInPath().pathExtension == "js",
               !directories.contains(where: { fm.isExecutableFile(atPath: $0 + "/node") }) {
                continue
            }
            executable = url
            return
        }
        throw UsageError.missingCLI
    }
}

/// A single short-lived, read-only JSON-RPC session. All methods run on the
/// same worker, so each response is consumed before issuing the next request.
private struct Session {
    let cancellation: FileHandle
    let deadline: TimeInterval
    let process = Process()
    let input = Pipe()
    let output = Pipe()
    var buffer = Data()
    var bytesLeft = 4 * 1024 * 1024

    init(cancellation: FileHandle, timeout: TimeInterval) {
        self.cancellation = cancellation
        deadline = ProcessInfo.processInfo.systemUptime + timeout
    }

    func start(_ installation: Installation) throws {
        process.executableURL = installation.executable
        process.arguments = ["app-server", "--stdio"]
        process.environment = installation.environment
        process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        // A CLI that exits early must not take down the menu bar app.
        guard fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1) != -1 else {
            throw UsageError.connection
        }
        try process.run()
    }

    func stop() {
        try? input.fileHandleForWriting.close()
        try? output.fileHandleForReading.close()
        guard process.isRunning else { return }
        process.terminate()
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 1) { [process] in
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        }
    }

    func send(_ method: String, id: Int? = nil, params: [String: Any]? = nil) throws {
        var message: [String: Any] = ["method": method]
        if let id { message["id"] = id }
        if let params { message["params"] = params }
        var data = try JSONSerialization.data(withJSONObject: message)
        data.append(10)
        try input.fileHandleForWriting.write(contentsOf: data)
    }

    mutating func result(id: Int) throws -> Data {
        var scanFrom = buffer.startIndex
        while true {
            let remaining = deadline - ProcessInfo.processInfo.systemUptime
            guard remaining > 0 else { throw UsageError.timeout }
            // Bound CPU as well as memory for a peer that never emits a newline.
            guard let newline = buffer.range(of: Data([10]), in: scanFrom..<buffer.endIndex)?.lowerBound else {
                scanFrom = buffer.endIndex
                try readChunk(remaining: remaining)
                continue
            }
            let line = buffer.prefix(upTo: newline)
            buffer.removeSubrange(...newline)
            scanFrom = buffer.startIndex
            if line.isEmpty { continue }
            guard let response = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else {
                throw UsageError.incompatible
            }
            // Ignore server notifications, server requests and unrelated replies.
            guard response["method"] == nil, response["id"] as? Int == id else { continue }
            if let error = response["error"] as? [String: Any] {
                switch error["code"] as? Int {
                case -32601, -32602: throw UsageError.incompatible
                case 401: throw UsageError.signedOut
                default: throw UsageError.connection
                }
            }
            guard let result = response["result"] as? [String: Any] else {
                throw UsageError.incompatible
            }
            return try JSONSerialization.data(withJSONObject: result)
        }
    }

    mutating func readChunk(remaining: TimeInterval) throws {
        let fd = output.fileHandleForReading.fileDescriptor
        var fds = [pollfd(fd: fd, events: Int16(POLLIN), revents: 0),
                   pollfd(fd: cancellation.fileDescriptor, events: Int16(POLLIN), revents: 0)]
        let ready = poll(&fds, 2, Int32(ceil(remaining * 1_000)))
        if ready < 0 && errno == EINTR { return }
        guard ready >= 0 else { throw UsageError.connection }
        guard ready > 0 else { throw UsageError.timeout }
        if fds[1].revents != 0 { throw CancellationError() }
        var chunk = [UInt8](repeating: 0, count: 16_384)
        let count = read(fd, &chunk, chunk.count)
        if count < 0 && errno == EINTR { return }
        guard count > 0 else { throw UsageError.connection }
        bytesLeft -= count
        guard bytesLeft >= 0 else { throw UsageError.incompatible }
        buffer.append(contentsOf: chunk.prefix(count))
    }
}
