#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

// Generates a crisp native macOS app icon (.icns) showing a rounded trackpad with glowing edge rails.
guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate-icon.swift <output.icns>\n", stderr)
    exit(1)
}

let outputPath = CommandLine.arguments[1]
let tmpRoot = URL(fileURLWithPath: NSTemporaryDirectory())
    .appendingPathComponent("touchy-icon-\(UUID().uuidString)", isDirectory: true)
let iconsetDir = tmpRoot.appendingPathComponent("Touchy.iconset", isDirectory: true)

try FileManager.default.createDirectory(at: iconsetDir, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: tmpRoot) }

func drawIcon(pixelSize: Int) -> NSImage {
    let size = NSSize(width: pixelSize, height: pixelSize)
    let img = NSImage(size: size)
    img.lockFocus()

    let s = CGFloat(pixelSize)
    guard let ctx = NSGraphicsContext.current?.cgContext else {
        img.unlockFocus()
        return img
    }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    // macOS squircle-like outer rounded icon tile
    let margin = s * 0.08
    let tileRect = CGRect(x: margin, y: margin, width: s - margin * 2, height: s - margin * 2)
    let tileRadius = tileRect.width * 0.225
    let tilePath = CGPath(roundedRect: tileRect, cornerWidth: tileRadius, cornerHeight: tileRadius, transform: nil)

    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bgColors = [
        CGColor(red: 0.11, green: 0.13, blue: 0.18, alpha: 1.0),
        CGColor(red: 0.17, green: 0.20, blue: 0.28, alpha: 1.0),
    ] as CFArray
    if let grad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: tileRect.midX, y: tileRect.minY),
            end: CGPoint(x: tileRect.midX, y: tileRect.maxY),
            options: []
        )
    }
    ctx.restoreGState()

    // Subtle tile rim highlight
    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.14))
    ctx.setLineWidth(max(1.0, s * 0.008))
    ctx.strokePath()
    ctx.restoreGState()

    // Inner trackpad plate
    let padW = tileRect.width * 0.72
    let padH = tileRect.height * 0.54
    let padRect = CGRect(
        x: tileRect.midX - padW / 2,
        y: tileRect.midY - padH / 2,
        width: padW,
        height: padH
    )
    let padRadius = padH * 0.16
    let padPath = CGPath(roundedRect: padRect, cornerWidth: padRadius, cornerHeight: padRadius, transform: nil)

    ctx.saveGState()
    ctx.addPath(padPath)
    ctx.setFillColor(CGColor(red: 0.23, green: 0.27, blue: 0.36, alpha: 0.92))
    ctx.fillPath()
    ctx.addPath(padPath)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.24))
    ctx.setLineWidth(max(1.0, s * 0.012))
    ctx.strokePath()
    ctx.restoreGState()

    // Left glowing brightness rail (warm amber)
    let railW = padW * 0.095
    let railH = padH * 0.62
    let railInset = padW * 0.075
    let leftRail = CGRect(
        x: padRect.minX + railInset,
        y: padRect.midY - railH / 2,
        width: railW,
        height: railH
    )
    let leftPath = CGPath(roundedRect: leftRail, cornerWidth: railW / 2, cornerHeight: railW / 2, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: s * 0.03, color: CGColor(red: 1.0, green: 0.74, blue: 0.24, alpha: 0.75))
    ctx.addPath(leftPath)
    ctx.setFillColor(CGColor(red: 1.0, green: 0.78, blue: 0.30, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    // Right glowing volume rail (crisp cyan-blue)
    let rightRail = CGRect(
        x: padRect.maxX - railInset - railW,
        y: padRect.midY - railH / 2,
        width: railW,
        height: railH
    )
    let rightPath = CGPath(roundedRect: rightRail, cornerWidth: railW / 2, cornerHeight: railW / 2, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: s * 0.03, color: CGColor(red: 0.28, green: 0.76, blue: 1.0, alpha: 0.75))
    ctx.addPath(rightPath)
    ctx.setFillColor(CGColor(red: 0.35, green: 0.80, blue: 1.0, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    img.unlockFocus()
    return img
}

func savePNG(_ image: NSImage, to url: URL, pixelSize: Int) throws {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else {
        throw NSError(domain: "IconGen", code: 1)
    }
    rep.size = NSSize(width: pixelSize, height: pixelSize)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    image.draw(in: NSRect(x: 0, y: 0, width: pixelSize, height: pixelSize))
    NSGraphicsContext.restoreGraphicsState()

    guard let data = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "IconGen", code: 2)
    }
    try data.write(to: url)
}

let specs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

for (name, px) in specs {
    let img = drawIcon(pixelSize: px)
    try savePNG(img, to: iconsetDir.appendingPathComponent(name), pixelSize: px)
}

let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
proc.arguments = ["-c", "icns", iconsetDir.path, "-o", outputPath]
try proc.run()
proc.waitUntilExit()
if proc.terminationStatus != 0 {
    fputs("iconutil failed with status \(proc.terminationStatus)\n", stderr)
    exit(proc.terminationStatus)
}
