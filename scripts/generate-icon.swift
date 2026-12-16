#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

// Generates an Apple Tahoe Liquid Glass trackpad icon (.icns) using a continuous superellipse squircle.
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

/// Builds a smooth continuous superellipse (Apple squircle, n = 4.6) inside `rect`.
func squirclePath(in rect: CGRect, exponent n: CGFloat = 4.6, segments: Int = 180) -> CGPath {
    let path = CGMutablePath()
    let rx = rect.width / 2.0
    let ry = rect.height / 2.0
    let cx = rect.midX
    let cy = rect.midY
    let inv = 2.0 / n

    for i in 0...segments {
        let t = (CGFloat(i) / CGFloat(segments)) * 2.0 * .pi
        let ct = cos(t)
        let st = sin(t)
        let x = cx + rx * (ct >= 0 ? 1 : -1) * pow(abs(ct), inv)
        let y = cy + ry * (st >= 0 ? 1 : -1) * pow(abs(st), inv)
        if i == 0 {
            path.move(to: CGPoint(x: x, y: y))
        } else {
            path.addLine(to: CGPoint(x: x, y: y))
        }
    }
    path.closeSubpath()
    return path
}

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
    let colorSpace = CGColorSpaceCreateDeviceRGB()

    // macOS HIG continuous squircle canvas (824/1024 grid)
    let margin = s * 0.098
    let tileRect = CGRect(x: margin, y: margin, width: s - margin * 2, height: s - margin * 2)
    let tilePath = squirclePath(in: tileRect)

    // Single soft drop elevation under tile (no extra outline stacked on top)
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -s * 0.016),
        blur: s * 0.030,
        color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.28)
    )
    ctx.addPath(tilePath)
    ctx.setFillColor(CGColor(red: 0.14, green: 0.17, blue: 0.23, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    // Liquid Glass tinted deep sapphire-slate gradient + soft top refraction sheen
    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()

    let bgColors = [
        CGColor(red: 0.09, green: 0.11, blue: 0.16, alpha: 1.0),
        CGColor(red: 0.16, green: 0.20, blue: 0.28, alpha: 1.0),
        CGColor(red: 0.23, green: 0.29, blue: 0.40, alpha: 1.0),
    ] as CFArray
    if let grad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.58, 1.0]) {
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: tileRect.midX, y: tileRect.minY),
            end: CGPoint(x: tileRect.midX, y: tileRect.maxY),
            options: []
        )
    }

    // Subtle upper optical glass reflection arc
    let sheenRect = CGRect(
        x: tileRect.minX - tileRect.width * 0.15,
        y: tileRect.midY + tileRect.height * 0.08,
        width: tileRect.width * 1.30,
        height: tileRect.height * 0.72
    )
    let sheenColors = [
        CGColor(red: 1, green: 1, blue: 1, alpha: 0.18),
        CGColor(red: 1, green: 1, blue: 1, alpha: 0.0),
    ] as CFArray
    if let sheenGrad = CGGradient(colorsSpace: colorSpace, colors: sheenColors, locations: [0.0, 1.0]) {
        ctx.saveGState()
        ctx.addEllipse(in: sheenRect)
        ctx.clip()
        ctx.drawLinearGradient(
            sheenGrad,
            start: CGPoint(x: tileRect.midX, y: tileRect.maxY),
            end: CGPoint(x: tileRect.midX, y: tileRect.midY),
            options: []
        )
        ctx.restoreGState()
    }
    ctx.restoreGState()

    // Recessed frosted-glass trackpad plate (continuous superellipse)
    let padW = tileRect.width * 0.74
    let padH = tileRect.height * 0.56
    let padRect = CGRect(
        x: tileRect.midX - padW / 2,
        y: tileRect.midY - padH / 2,
        width: padW,
        height: padH
    )
    let padPath = squirclePath(in: padRect, exponent: 5.2)

    ctx.saveGState()
    ctx.addPath(padPath)
    ctx.clip()
    let padColors = [
        CGColor(red: 1, green: 1, blue: 1, alpha: 0.11),
        CGColor(red: 1, green: 1, blue: 1, alpha: 0.22),
    ] as CFArray
    if let grad = CGGradient(colorsSpace: colorSpace, colors: padColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: padRect.midX, y: padRect.minY),
            end: CGPoint(x: padRect.midX, y: padRect.maxY),
            options: []
        )
    }
    ctx.restoreGState()

    // Left and right Liquid Glass edge slider capsules
    let railW = padW * 0.095
    let railH = padH * 0.64
    let railInset = padW * 0.078

    let rails: [(CGRect, Double)] = [
        (
            CGRect(
                x: padRect.minX + railInset,
                y: padRect.midY - railH / 2,
                width: railW,
                height: railH
            ),
            0.54
        ),
        (
            CGRect(
                x: padRect.maxX - railInset - railW,
                y: padRect.midY - railH / 2,
                width: railW,
                height: railH
            ),
            0.78
        ),
    ]

    for (railRect, fillRatio) in rails {
        let trackPath = CGPath(
            roundedRect: railRect,
            cornerWidth: railW / 2,
            cornerHeight: railW / 2,
            transform: nil
        )
        ctx.saveGState()
        ctx.addPath(trackPath)
        ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.24))
        ctx.fillPath()
        ctx.restoreGState()

        let fillH = railRect.height * CGFloat(fillRatio)
        let fillRect = CGRect(
            x: railRect.minX,
            y: railRect.minY,
            width: railRect.width,
            height: fillH
        )
        let fillPath = CGPath(
            roundedRect: fillRect,
            cornerWidth: railW / 2,
            cornerHeight: railW / 2,
            transform: nil
        )
        ctx.saveGState()
        ctx.addPath(fillPath)
        ctx.clip()
        let fillColors = [
            CGColor(red: 0.04, green: 0.48, blue: 1.0, alpha: 1.0),
            CGColor(red: 0.32, green: 0.72, blue: 1.0, alpha: 1.0),
        ] as CFArray
        if let fillGrad = CGGradient(colorsSpace: colorSpace, colors: fillColors, locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(
                fillGrad,
                start: CGPoint(x: fillRect.midX, y: fillRect.minY),
                end: CGPoint(x: fillRect.midX, y: fillRect.maxY),
                options: []
            )
        }
        ctx.restoreGState()
    }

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
