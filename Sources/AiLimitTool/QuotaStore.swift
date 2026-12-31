import Combine
import Foundation
import LimitCore

@MainActor
final class QuotaStore: ObservableObject {
    @Published private(set) var state = UsageState()
    @Published private(set) var refreshing = false
    @Published var inSettings = false
    @Published var cycle: DisplayCycle {
        didSet { defaults.set(cycle.rawValue, forKey: "cycle") }
    }
    @Published var interval: Int {
        didSet {
            defaults.set(interval, forKey: "refreshMinutes")
            if !refreshing { schedule() }
        }
    }

    static let intervals = [1, 5, 15]
    let options = SystemOptions()
    private let defaults = UserDefaults.standard
    private let client = CodexClient()
    private var request: Task<Void, Never>?
    private var timer: Timer?
    private var lastAttempt: Date?

    init() {
        cycle = DisplayCycle(rawValue: defaults.string(forKey: "cycle") ?? "") ?? .automatic
        let saved = defaults.integer(forKey: "refreshMinutes")
        interval = Self.intervals.contains(saved) ? saved : 5
    }

    func refreshIfNeeded() {
        let now = Date()
        if let lastAttempt, now.timeIntervalSince(lastAttempt) < 60,
           !hasReset(since: lastAttempt, now: now) { return }
        refresh()
    }

    func refresh() {
        guard request == nil else { return }
        timer?.invalidate()
        refreshing = true
        request = Task {
            do {
                let snapshot = try await client.fetch()
                guard !Task.isCancelled else { return }
                state.update(snapshot)
                options.observeUsage(snapshot)
            } catch is CancellationError {
                return
            } catch let failure as FetchFailure {
                state.fail(failure.reason, account: failure.account)
            } catch {
                state.fail(.connection, account: nil)
            }
            lastAttempt = Date()
            refreshing = false
            request = nil
            schedule()
        }
    }

    func stop() {
        timer?.invalidate()
        request?.cancel()
        request = nil
    }

    private func hasReset(since last: Date, now: Date) -> Bool {
        guard let reset = state.snapshot?.nextReset(after: last) else { return false }
        return reset <= now
    }

    private func schedule() {
        timer?.invalidate()
        let now = Date()
        var next = (lastAttempt ?? now).addingTimeInterval(TimeInterval(interval * 60))
        if let snapshot = state.snapshot {
            if let reset = snapshot.nextReset(after: now) {
                next = min(next, reset.addingTimeInterval(1))
            }
            // A just-reset API window can lag behind the local clock. Retry gently.
            if snapshot.windows.contains(where: { $0.isExpired(at: now) }) {
                next = min(next, now.addingTimeInterval(60))
            }
        }
        let timer = Timer(fire: max(next, now), interval: 0, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }
}
