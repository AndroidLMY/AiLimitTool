import AppKit
import Combine
import SwiftUI
import LimitCore

@main
enum ToolApp {
    @MainActor static func main() {
        if CommandLine.arguments.contains("--check") {
            // A headless check for diagnosing CLI connectivity, with no account identifiers.
            Task {
                do {
                    let snapshot = try await CodexClient().fetch()
                    print("Codex · \(snapshot.account.planName ?? "—")")
                    for window in snapshot.windows {
                        let value = window.remaining.map { "\($0)%" } ?? "—"
                        let date = window.resetsAt?.formatted() ?? "—"
                        print("\(window.title)剩余 \(value) · 重置 \(date)")
                    }
                    exit(EXIT_SUCCESS)
                } catch {
                    let reason = (error as? FetchFailure)?.reason ?? .connection
                    print("无法获取 Codex 额度（\(reason)）")
                    exit(EXIT_FAILURE)
                }
            }
            dispatchMain()
        }
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
private final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = QuotaStore()
    private lazy var panel = GlassPanel(store: store)
    private var item: NSStatusItem!
    private var observation: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.title = ""
            button.imagePosition = .imageOnly
            button.imageScaling = .scaleNone
            button.isBordered = false
            (button.cell as? NSButtonCell)?.highlightsBy = []
            button.target = self
            button.action = #selector(togglePanel)
        }
        panel.onDismiss = { [weak self] in
            self?.store.inSettings = false
            self?.updateButton()
        }
        observation = store.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.updateButton() }
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(wake), name: NSWorkspace.didWakeNotification, object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(hidePanel), name: NSWorkspace.activeSpaceDidChangeNotification, object: nil
        )
        NotificationCenter.default.addObserver(
            self, selector: #selector(hidePanel), name: NSApplication.didChangeScreenParametersNotification, object: nil
        )
        updateButton()
        store.refresh()
    }

    private func updateButton() {
        guard let button = item.button else { return }
        let now = Date()
        let state = store.state
        let badge = state.status(cycle: store.cycle, at: now)
        let height = button.bounds.height > 0 ? button.bounds.height : NSStatusBar.system.thickness
        let icon = badge.image(height: height - 1)
        item.length = icon.size.width + 4
        let remaining = badge.window?.remaining ?? 100
        button.contentTintColor = remaining <= 10 ? .systemRed : remaining <= 20 ? .systemOrange : nil
        button.image = icon
        button.setAccessibilityTitle(badge.title)
        var detail = "Codex · \(state.account?.planName ?? "套餐未知")"
        if let window = badge.window, let value = window.remaining {
            detail += " · \(window.title)剩余 \(value)%"
        }
        if let error = state.error { detail += " · " + error.title }
        if store.refreshing { detail += " · 正在刷新" }
        button.toolTip = detail
        button.setAccessibilityLabel(detail)
        if panel.isVisible { panel.reposition() }
    }

    @objc private func togglePanel() {
        if panel.isVisible {
            panel.dismiss()
        } else if let button = item.button {
            store.refreshIfNeeded()
            panel.present(under: button)
            updateButton()
        }
    }

    @objc private func hidePanel() { panel.dismiss() }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !panel.isVisible { togglePanel() }
        return false
    }

    @objc private func wake() {
        updateButton()
        store.refreshIfNeeded()
    }

    func applicationWillTerminate(_ notification: Notification) {
        store.stop()
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        NSStatusBar.system.removeStatusItem(item)
    }
}
