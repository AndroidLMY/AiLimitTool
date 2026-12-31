#!/usr/bin/env swift
// Run this script only to regenerate the checked-in app icon.
import AppKit

let root = URL(fileURLWithPath: CommandLine.arguments[0])
    .deletingLastPathComponent().deletingLastPathComponent()
let files = FileManager.default
let scratch = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
let iconset = scratch.appendingPathComponent("AppIcon.iconset")
try files.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? files.removeItem(at: scratch) }

func drawIcon(pixels: Int) throws -> Data {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0
    )!
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!.cgContext
    let scale = CGFloat(pixels) / 1024
    context.scaleBy(x: scale, y: scale)
    let plate = CGPath(
        roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824),
        cornerWidth: 195, cornerHeight: 195, transform: nil
    )
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -12 * scale),
                      blur: 21 * scale, color: CGColor(gray: 0, alpha: 0.27))
    context.addPath(plate)
    context.setFillColor(CGColor(red: 0.09, green: 0.39, blue: 0.86, alpha: 1))
    context.fillPath()
    context.restoreGState()
    context.addPath(plate)
    context.clip()
    let colors = [
        CGColor(red: 0.32, green: 0.77, blue: 1, alpha: 1),
        CGColor(red: 0.06, green: 0.48, blue: 0.97, alpha: 1),
        CGColor(red: 0.06, green: 0.26, blue: 0.76, alpha: 1)
    ]
    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                              colors: colors as CFArray, locations: [0, 0.48, 1])!
    context.drawLinearGradient(gradient, start: CGPoint(x: 220, y: 940),
                               end: CGPoint(x: 735, y: 80), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    context.setLineCap(.round)
    context.setLineJoin(.round)
    context.setLineWidth(pixels <= 32 ? 63 : 53)
    for (endAngle, opacity) in [(-52.0, 0.28), (32.0, 1.0)] {
        context.setStrokeColor(CGColor(gray: 1, alpha: opacity))
        context.addArc(center: CGPoint(x: 512, y: 506), radius: 295,
                       startAngle: 232 * .pi / 180, endAngle: endAngle * .pi / 180, clockwise: true)
        context.strokePath()
    }
    context.setLineWidth(pixels <= 32 ? 78 : 66)
    context.move(to: CGPoint(x: 353, y: 584))
    context.addLine(to: CGPoint(x: 460, y: 477))
    context.addLine(to: CGPoint(x: 353, y: 370))
    context.move(to: CGPoint(x: 536, y: 370))
    context.addLine(to: CGPoint(x: 664, y: 370))
    context.strokePath()
    guard let png = bitmap.representation(using: .png, properties: [:]) else {
        throw CocoaError(.fileWriteUnknown)
    }
    return png
}

for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try drawIcon(pixels: points * scale).write(to: iconset.appendingPathComponent(name))
    }
}

let resources = root.appendingPathComponent("Resources")
try files.createDirectory(at: resources, withIntermediateDirectories: true)
let result = scratch.appendingPathComponent("AppIcon.icns")
let convert = Process()
convert.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
convert.arguments = ["--convert", "icns", "--output", result.path, iconset.path]
try convert.run()
convert.waitUntilExit()
guard convert.terminationStatus == 0 else {
    try? files.removeItem(at: scratch)
    exit(convert.terminationStatus)
}
try Data(contentsOf: result).write(to: resources.appendingPathComponent("AppIcon.icns"), options: .atomic)
