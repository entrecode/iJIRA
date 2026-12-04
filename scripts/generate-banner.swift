#!/usr/bin/env swift
// Erzeugt das Banner oben im README im Stil der Projektseite: Navy-Verlauf,
// Headline mit leuchtendem „gray“, rechts der Newsfeed vor den drei
// Neon-Chevrons des App-Icons.
//
//   swift scripts/generate-banner.swift [ausgabe.webp|.png]   (Standard: docs/banner.webp)
//
// Nimmt site/shots/feed.webp und site/icon-256.png — nach neuen Screenshots
// (scripts/screenshots.sh) erneut ausführen. Farben und Maße wie site/index.html.
// WebP braucht cwebp (brew install webp); als PNG wäre das Banner 1,4 MB groß.

import AppKit

let root = URL(fileURLWithPath: #filePath).standardized.deletingLastPathComponent().deletingLastPathComponent()
let output = CommandLine.arguments.count > 1
    ? URL(fileURLWithPath: CommandLine.arguments[1])
    : root.appendingPathComponent("docs/banner.webp")

let width: CGFloat = 1200, height: CGFloat = 440, scale: CGFloat = 2

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

let navy = NSColor(hex: 0x0B1020), navy2 = NSColor(hex: 0x101A3A)
let text = NSColor(hex: 0xEEF2FF), muted = NSColor(hex: 0xA9B4D6)
let cyan = NSColor(hex: 0x00E5FF), azure = NSColor(hex: 0x2E8CFF), indigo = NSColor(hex: 0x5A6CFF)

func image(_ path: String) -> NSImage {
    guard let image = NSImage(contentsOf: root.appendingPathComponent(path)) else { fatalError("\(path) fehlt") }
    return image
}

/// Schatten und Blur rechnet Core Graphics in Pixeln, nicht in Punkten.
func glow(_ color: NSColor, blur: CGFloat, y: CGFloat = 0) -> NSShadow {
    let shadow = NSShadow()
    shadow.shadowColor = color
    shadow.shadowBlurRadius = blur * scale
    shadow.shadowOffset = NSSize(width: 0, height: -y * scale)
    return shadow
}

func display(_ size: CGFloat, weight: NSFont.Weight, color: NSColor, tracking: CGFloat = 0) -> [NSAttributedString.Key: Any] {
    [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color, .kern: tracking * size]
}

func draw(_ ctx: CGContext) {
    // Koordinaten wie im Browser: Ursprung oben links.
    let bounds = CGRect(x: 0, y: 0, width: width, height: height)
    NSBezierPath(roundedRect: bounds, xRadius: 28, yRadius: 28).addClip()

    // body: linear-gradient(160deg, navy-2, navy 55%)
    let angle = 160 * CGFloat.pi / 180
    let dir = CGPoint(x: sin(angle), y: -cos(angle))
    let length = abs(width * dir.x) + abs(height * dir.y)
    let center = CGPoint(x: width / 2, y: height / 2)
    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                              colors: [navy2.cgColor, navy.cgColor] as CFArray, locations: [0, 0.55])!
    ctx.drawLinearGradient(gradient,
                           start: CGPoint(x: center.x - dir.x * length / 2, y: center.y - dir.y * length / 2),
                           end: CGPoint(x: center.x + dir.x * length / 2, y: center.y + dir.y * length / 2),
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])

    // Rechts: Newsfeed (406 pt breit wie auf der Seite), unten angeschnitten,
    // dahinter die Chevrons des Hero (.hero .mark).
    let feed = image("site/shots/feed.webp")
    let shot = CGRect(x: width - 64 - 406, y: 40, width: 406, height: 546)
    let mark = CGRect(x: shot.maxX + 40 - 480, y: 14, width: 480, height: 480)
    ctx.saveGState()
    ctx.setAlpha(0.85)
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    ctx.translateBy(x: mark.minX, y: mark.minY)
    ctx.scaleBy(x: mark.width / 400, y: mark.height / 400)
    for (color, points) in [(indigo, [(40, 170), (200, 170), (200, 330)]),
                            (azure, [(95, 115), (285, 115), (285, 305)]),
                            (cyan, [(150, 60), (370, 60), (370, 280)])] {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: points[0].0, y: points[0].1))
        points.dropFirst().forEach { path.line(to: NSPoint(x: $0.0, y: $0.1)) }
        path.lineWidth = 70
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        NSGraphicsContext.saveGraphicsState()
        glow(color, blur: 40).set()
        color.setStroke()
        path.stroke()
        NSGraphicsContext.restoreGraphicsState()
    }
    ctx.endTransparencyLayer()
    ctx.restoreGState()

    // .shot-pop: drop-shadow(0 30px 60px rgba(0,0,0,.55)) drop-shadow(0 0 50px rgba(46,140,255,.3))
    NSGraphicsContext.saveGraphicsState()
    glow(NSColor(white: 0, alpha: 0.55), blur: 60, y: 30).set()
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    glow(azure.withAlphaComponent(0.3), blur: 50).set()
    feed.draw(in: shot, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    ctx.endTransparencyLayer()
    NSGraphicsContext.restoreGraphicsState()

    // Links: Kopfzeile, Headline, Unterzeile.
    let left: CGFloat = 64
    image("site/icon-256.png").draw(in: CGRect(x: left, y: 44, width: 40, height: 40), from: .zero,
                                    operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    NSAttributedString(string: "iJIRA", attributes: display(22, weight: .bold, color: text, tracking: -0.01))
        .draw(at: NSPoint(x: left + 52, y: 50))

    let h1 = display(66, weight: .heavy, color: text, tracking: -0.035)
    NSAttributedString(string: "Jira without", attributes: h1).draw(at: NSPoint(x: left - 3, y: 118))
    let line2 = NSMutableAttributedString(string: "the ", attributes: h1)
    var glowing = h1
    glowing[.foregroundColor] = cyan
    glowing[.shadow] = glow(cyan.withAlphaComponent(0.55), blur: 28)
    line2.append(NSAttributedString(string: "gray", attributes: glowing))
    line2.append(NSAttributedString(string: ".", attributes: h1))
    line2.draw(at: NSPoint(x: left - 3, y: 186))

    NSAttributedString(string: "Feels like a Mac app. Because it is one.",
                       attributes: display(27, weight: .bold, color: text, tracking: -0.015))
        .draw(at: NSPoint(x: left, y: 282))
    NSAttributedString(string: "Native Mac app for Jira Cloud. Free, no server in between.",
                       attributes: display(18, weight: .regular, color: muted))
        .draw(at: NSPoint(x: left, y: 330))
}

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width * scale), pixelsHigh: Int(height * scale),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = NSSize(width: width, height: height)
let base = NSGraphicsContext(bitmapImageRep: rep)!
let ctx = base.cgContext
ctx.translateBy(x: 0, y: height)
ctx.scaleBy(x: 1, y: -1)
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
draw(ctx)
NSGraphicsContext.restoreGraphicsState()

guard let data = rep.representation(using: .png, properties: [:]) else { fatalError("PNG-Encoding fehlgeschlagen") }
try FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
if output.pathExtension == "webp" {
    let png = FileManager.default.temporaryDirectory.appendingPathComponent("ijira-banner.png")
    try data.write(to: png)
    let cwebp = Process()
    cwebp.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    cwebp.arguments = ["cwebp", "-quiet", "-q", "88", "-alpha_q", "100", png.path, "-o", output.path]
    try cwebp.run()
    cwebp.waitUntilExit()
    guard cwebp.terminationStatus == 0 else { fatalError("cwebp fehlgeschlagen") }
} else {
    try data.write(to: output)
}
print("OK: \(output.path) (\(Int(width * scale))×\(Int(height * scale)))")
