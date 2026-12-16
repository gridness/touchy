#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

// Generates the Touchy macOS app icon (.icns) — Carbon Split Whorl:
// Matte carbon (#1C1F24) left 63.5% and vermilion-orange (#EE531C) right 36.5% edge band,
// straddled by 4 concentric Swiss-geometric fingerprint arches switching warm bone (#F2EFE9)
// to carbon (#1C1F24) across the seam, masked to the macOS HIG continuous squircle (824/1024).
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

func srgbColor(_ hex: UInt32, alpha: CGFloat = 1.0) -> CGColor {
    let r = CGFloat((hex >> 16) & 0xFF) / 255.0
    let g = CGFloat((hex >> 8) & 0xFF) / 255.0
    let b = CGFloat(hex & 0xFF) / 255.0
    return CGColor(srgbRed: r, green: g, blue: b, alpha: alpha)
}

/// Builds a smooth continuous superellipse (Apple HIG squircle, n = 4.6) inside `rect`.
func squirclePath(in rect: CGRect, exponent n: CGFloat = 4.6, segments: Int = 240) -> CGPath {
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

/// Builds 4 concentric rounded-cap fingerprint arches centered on `cx`.
/// Half-pitch inner radius keeps the centerline in negative space so every arch
/// crosses the vertical split cleanly at 90 degrees with zero half-split stem.
func buildFingerprintPath(
    cx: CGFloat,
    cy: CGFloat,
    pitch: CGFloat,
    ridgeCount: Int,
    archTopOffset: CGFloat,
    padHalfHeight: CGFloat
) -> CGPath {
    let path = CGMutablePath()
    let maxR = (CGFloat(ridgeCount) - 0.5) * pitch
    let topCenterY = cy + archTopOffset
    let rx = maxR * 1.12
    let ry = padHalfHeight

    for i in 0..<ridgeCount {
        let r = (CGFloat(i) + 0.5) * pitch
        let normX = min(0.95, r / rx)
        let ellipseDrop = ry * sqrt(max(0.0, 1.0 - normX * normX))
        let botY = cy - ellipseDrop
        let leftX = cx - r
        let rightX = cx + r

        path.move(to: CGPoint(x: leftX, y: botY))
        path.addLine(to: CGPoint(x: leftX, y: topCenterY))
        path.addArc(
            center: CGPoint(x: cx, y: topCenterY),
            radius: r,
            startAngle: .pi,
            endAngle: 0,
            clockwise: true
        )
        path.addLine(to: CGPoint(x: rightX, y: botY))
    }
    return path
}

func renderIconPNG(pixelSize: Int) throws -> Data {
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    guard let ctx = CGContext(
        data: nil,
        width: pixelSize,
        height: pixelSize,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: cs,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        throw NSError(domain: "IconGen", code: 1)
    }

    let s = CGFloat(pixelSize)
    ctx.interpolationQuality = .high
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.clear(CGRect(x: 0, y: 0, width: s, height: s))

    let carbonHex: UInt32 = 0x1C1F24
    let vermilionHex: UInt32 = 0xEE531C
    let boneHex: UInt32 = 0xF2EFE9

    // Standard macOS HIG icon safe frame: 824 / 1024 (100px margin at 1024px)
    let margin = s * (100.0 / 1024.0)
    let tileRect = CGRect(x: margin, y: margin, width: s - margin * 2.0, height: s - margin * 2.0)
    let tilePath = squirclePath(in: tileRect)

    // Single soft macOS icon elevation shadow
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -s * 0.014),
        blur: s * 0.028,
        color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.30)
    )
    ctx.addPath(tilePath)
    ctx.setFillColor(srgbColor(carbonHex))
    ctx.fillPath()
    ctx.restoreGState()

    // Clip full-bleed vector artwork cleanly to the continuous squircle
    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()

    // Match the slight 2% overscan of the approved squircle comp
    let artRect = tileRect.insetBy(dx: -tileRect.width * 0.02, dy: -tileRect.height * 0.02)
    let aw = artRect.width
    let ah = artRect.height
    let splitX = artRect.minX + aw * 0.635

    // Left 63.5%: solid matte carbon
    ctx.setFillColor(srgbColor(carbonHex))
    ctx.fill(CGRect(x: artRect.minX, y: artRect.minY, width: splitX - artRect.minX, height: ah))

    // Right 36.5%: solid bold vermilion-orange edge band
    ctx.setFillColor(srgbColor(vermilionHex))
    ctx.fill(CGRect(x: splitX, y: artRect.minY, width: artRect.maxX - splitX, height: ah))

    // 4-arch Swiss geometric fingerprint straddling the vertical split
    let strokeW = aw * 0.036
    let pitch = aw * 0.068
    let fp = buildFingerprintPath(
        cx: splitX,
        cy: artRect.minY + ah * 0.495,
        pitch: pitch,
        ridgeCount: 4,
        archTopOffset: ah * 0.055,
        padHalfHeight: ah * 0.285
    )

    // Left half on carbon: warm alabaster bone
    ctx.saveGState()
    ctx.clip(to: CGRect(x: artRect.minX, y: artRect.minY, width: splitX - artRect.minX, height: ah))
    ctx.addPath(fp)
    ctx.setStrokeColor(srgbColor(boneHex))
    ctx.setLineWidth(strokeW)
    ctx.setLineCap(.round)
    ctx.strokePath()
    ctx.restoreGState()

    // Right half on vermilion: deep carbon
    ctx.saveGState()
    ctx.clip(to: CGRect(x: splitX, y: artRect.minY, width: artRect.maxX - splitX, height: ah))
    ctx.addPath(fp)
    ctx.setStrokeColor(srgbColor(carbonHex))
    ctx.setLineWidth(strokeW)
    ctx.setLineCap(.round)
    ctx.strokePath()
    ctx.restoreGState()

    ctx.restoreGState()

    guard let image = ctx.makeImage() else {
        throw NSError(domain: "IconGen", code: 2)
    }
    let rep = NSBitmapImageRep(cgImage: image)
    guard let data = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "IconGen", code: 3)
    }
    return data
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
    let data = try renderIconPNG(pixelSize: px)
    try data.write(to: iconsetDir.appendingPathComponent(name))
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
