import AppKit
import LimitCore

/// One vector template lets macOS pick the foreground for the menu bar wallpaper.
/// The icon, separator and labels all use the same geometry at 1× and 2×.
extension MenuStatus {
    private static let planFont = NSFont.systemFont(ofSize: 13, weight: .medium)
    private static let quotaFont = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .light)

    func image(height: CGFloat, ink: NSColor = .black) -> NSImage {
        let planText = NSAttributedString(string: plan, attributes: [
            .font: Self.planFont, .foregroundColor: ink.withAlphaComponent(0.96), .kern: 0.2
        ])
        let quotaText = NSAttributedString(string: quota, attributes: [
            .font: Self.quotaFont, .foregroundColor: ink.withAlphaComponent(0.96), .kern: 0.2
        ])
        let divider = 34 + ceil(planText.size().width) + 7
        let width = divider + 8 + ceil(quotaText.size().width) + 9
        let size = NSSize(width: width, height: max(19, min(27, height)))
        let image = NSImage(size: size, flipped: true) { rect in
            let mid = rect.midY
            ink.withAlphaComponent(0.96).setStroke()
            if let cg = NSGraphicsContext.current?.cgContext {
                cg.saveGState()
                cg.translateBy(x: 9, y: mid - 9)
                cg.scaleBy(x: 0.9, y: 0.9)
                cg.setLineCap(.round)
                cg.setLineJoin(.round)
                cg.setLineWidth(1.85)
                cg.addArc(center: CGPoint(x: 10, y: 11.12), radius: 8.15,
                          startAngle: 144 * .pi / 180, endAngle: 396 * .pi / 180, clockwise: false)
                cg.move(to: CGPoint(x: 6.7, y: 7.2))
                cg.addLine(to: CGPoint(x: 9.9, y: 10.3))
                cg.addLine(to: CGPoint(x: 6.7, y: 13.4))
                cg.move(to: CGPoint(x: 11.5, y: 13.5))
                cg.addLine(to: CGPoint(x: 13.9, y: 13.5))
                cg.strokePath()
                cg.restoreGState()
            }
            planText.draw(at: NSPoint(x: 34, y: mid - planText.size().height / 2))
            ink.withAlphaComponent(0.28).setFill()
            NSRect(x: divider, y: mid - 6, width: 1, height: 12).fill()
            quotaText.draw(at: NSPoint(x: divider + 8, y: mid - quotaText.size().height / 2))
            return true
        }
        image.isTemplate = true
        return image
    }
}
