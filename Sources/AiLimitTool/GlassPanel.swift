import AppKit
import SwiftUI

/// A transparent, arrowless window allows the glass to sample the actual desktop.
/// Size changes keep the top edge anchored to the status item.
@MainActor
final class GlassPanel: NSPanel {
    private weak var anchor: NSStatusBarButton?
    private var host: NSView!
    private var measuredSize: CGSize = .zero
    var onDismiss: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(store: QuotaStore) {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 348, height: 218),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        title = "AiLimitTool"
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        isMovable = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = false
        level = .popUpMenu
        collectionBehavior = [.transient, .canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]

        let root = MenuPanel(store: store, options: store.options)
            .onGeometryChange(for: CGSize.self, of: { $0.size }) { [weak self] size in
                DispatchQueue.main.async { self?.resize(to: size) }
            }
        let content = NSHostingView(rootView: root)
        host = content
        content.frame = NSRect(origin: .zero, size: frame.size)
        content.autoresizingMask = [.width, .height]
        let radius: CGFloat = 25
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView(frame: content.frame)
            glass.style = .regular
            glass.cornerRadius = radius
            glass.contentView = content
            contentView = glass
        } else {
            let material = NSVisualEffectView(frame: content.frame)
            material.blendingMode = .behindWindow
            material.material = .menu
            material.state = .active
            material.wantsLayer = true
            material.layer?.cornerRadius = radius
            material.layer?.cornerCurve = .continuous
            material.layer?.masksToBounds = true
            material.addSubview(content)
            contentView = material
        }
    }

    func present(under button: NSStatusBarButton) {
        anchor = button
        resize(to: host.fittingSize)
        makeKeyAndOrderFront(nil)
    }

    private func resize(to size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        measuredSize = CGSize(width: ceil(size.width), height: ceil(size.height))
        reposition()
    }

    func reposition() {
        guard let anchor, let window = anchor.window, let screen = window.screen,
              measuredSize.width > 0 else { return }
        let rect = window.convertToScreen(anchor.convert(anchor.bounds, to: nil))
        let desktop = screen.frame.insetBy(dx: 8, dy: 0)
        let x = min(max(rect.midX - measuredSize.width / 2, desktop.minX), desktop.maxX - measuredSize.width)
        let y = max(desktop.minY + 8, rect.minY - 6 - measuredSize.height)
        let bounds = NSRect(origin: CGPoint(x: round(x), y: round(y)), size: measuredSize)
        guard frame != bounds else { return }
        setFrame(bounds, display: true)
        host.frame = NSRect(origin: .zero, size: measuredSize)
        invalidateShadow()
    }

    override func cancelOperation(_ sender: Any?) { dismiss() }

    override func sendEvent(_ event: NSEvent) {
        // The hosting view may otherwise consume Escape before cancelOperation.
        if event.type == .keyDown, event.keyCode == 53 {
            dismiss()
            return
        }
        super.sendEvent(event)
    }

    override func resignKey() {
        super.resignKey()
        if isVisible { dismiss() }
    }

    func dismiss() {
        guard anchor != nil else { return }
        anchor = nil
        orderOut(nil)
        onDismiss?()
    }
}
