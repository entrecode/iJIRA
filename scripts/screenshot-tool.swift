// Hilfsprogramm für scripts/screenshots.sh.
//
//   screenshot-tool backdrop               Neon-Hintergrund bildschirmfüllend zeigen
//                                          (bis zum Beenden). Liegt hinter den Fenstern
//                                          der Demo-App, damit deren Glas die Farben
//                                          des App-Icons durchscheinen lässt.
//   screenshot-tool png <datei> <b> <h>    denselben Hintergrund als PNG schreiben
//                                          (für die Projektseite)
//   screenshot-tool window <pid> <art>     Fensternummer für screencapture -l
//   screenshot-tool bounds <pid> <art>     Fensterrahmen x,y,b,h für screencapture -R
//   screenshot-tool occluded <pid> <art>   listet fremde Fenster über dem Zielfenster
//                                          (art = main | popover | child)
//
// Farben und Chevron-Geometrie wie App-Icon und scripts/generate-social-preview.swift.

import AppKit

enum Design {
    static let backgroundTop: UInt32 = 0x101A3A
    static let backgroundBottom: UInt32 = 0x0B1020
    static let chevronColors: [UInt32] = [0x5A6CFF, 0x2E8CFF, 0x00E5FF]
    static let chevronOffsets: [CGFloat] = [-0.06, 0.12, 0.30]
    static let chevronLengths: [CGFloat] = [0.26, 0.33, 0.40]
    static let thickness: CGFloat = 0.105
    static let glow: CGFloat = 0.08
}

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }
}

/// Navy-Verlauf mit den drei Neon-Chevrons, groß und mittig.
func drawBackdrop(in rect: CGRect) {
    NSGradient(colors: [NSColor(hex: Design.backgroundTop), NSColor(hex: Design.backgroundBottom)])?
        .draw(in: rect, angle: -60)
    let w = min(rect.width, rect.height) * 1.05
    let center = CGPoint(x: rect.midX - w * 0.08, y: rect.midY - w * 0.08)
    let diag = CGPoint(x: 0.7071, y: 0.7071)
    for index in 0..<Design.chevronColors.count {
        let color = NSColor(hex: Design.chevronColors[index])
        let offset = w * Design.chevronOffsets[index]
        let length = w * Design.chevronLengths[index]
        let tip = CGPoint(x: center.x + diag.x * offset, y: center.y + diag.y * offset)
        let path = NSBezierPath()
        path.move(to: CGPoint(x: tip.x - length, y: tip.y))
        path.line(to: tip)
        path.line(to: CGPoint(x: tip.x, y: tip.y - length))
        path.lineWidth = w * Design.thickness
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        let shadow = NSShadow()
        shadow.shadowColor = color.withAlphaComponent(0.7)
        shadow.shadowBlurRadius = w * Design.glow
        shadow.shadowOffset = .zero
        NSGraphicsContext.current?.saveGraphicsState()
        shadow.set()
        color.setStroke()
        path.stroke()
        NSGraphicsContext.current?.restoreGraphicsState()
        color.setStroke()
        path.stroke()
    }
}

final class BackdropView: NSView {
    override func draw(_ dirtyRect: NSRect) { drawBackdrop(in: bounds) }
}

func showBackdrop() -> Never {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    guard let screen = NSScreen.main else { exit(1) }
    let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.level = .normal
    window.collectionBehavior = [.canJoinAllSpaces, .stationary]
    window.contentView = BackdropView(frame: screen.frame)
    window.ignoresMouseEvents = true
    window.orderFrontRegardless()
    signal(SIGTERM) { _ in exit(0) }
    // SIGUSR1: wieder nach vorn, vor alle anderen Apps (vor jeder Szene).
    signal(SIGUSR1, SIG_IGN)
    let raise = DispatchSource.makeSignalSource(signal: SIGUSR1, queue: .main)
    raise.setEventHandler { window.orderFrontRegardless() }
    raise.resume()
    app.run()
    exit(0)
}

func writePNG(path: String, width: Int, height: Int) {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    drawBackdrop(in: CGRect(x: 0, y: 0, width: width, height: height))
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

/// Sichtbares Fenster des Prozesses: `main` ist das größte auf Ebene 0,
/// `popover` das größte darüber (Menüleisten-Popover), `child` das kleinere
/// auf Ebene 0 (Popover im Hauptfenster).
func windowInfo(pid: Int, kind: String) -> [String: Any]? {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    let candidates = list.filter { info in
        guard (info[kCGWindowOwnerPID as String] as? Int) == pid else { return false }
        let layer = info[kCGWindowLayer as String] as? Int ?? 0
        return kind == "popover" ? layer > 0 && layer < 1000 : layer == 0
    }
    func area(_ info: [String: Any]) -> Double {
        let bounds = info[kCGWindowBounds as String] as? [String: Double] ?? [:]
        return (bounds["Width"] ?? 0) * (bounds["Height"] ?? 0)
    }
    if kind == "child" {
        return candidates.count > 1 ? candidates.min { area($0) < area($1) } : nil
    }
    return candidates.max { area($0) < area($1) }
}

/// Fremde Fenster, die über dem Zielfenster liegen und es überdecken —
/// z. B. Mitteilungen anderer Apps. Die Menüleiste zählt nicht.
func occluders(pid: Int, kind: String) -> [String] {
    guard let target = windowInfo(pid: pid, kind: kind),
          let number = target[kCGWindowNumber as String] as? Int,
          let b = target[kCGWindowBounds as String] as? [String: Double] else { return ["Zielfenster fehlt"] }
    let frame = CGRect(x: b["X"] ?? 0, y: b["Y"] ?? 0, width: b["Width"] ?? 0, height: b["Height"] ?? 0)
    let above = CGWindowListCopyWindowInfo([.optionOnScreenAboveWindow], CGWindowID(number)) as? [[String: Any]] ?? []
    return above.compactMap { info in
        guard (info[kCGWindowOwnerPID as String] as? Int) != pid,
              (info[kCGWindowAlpha as String] as? Double ?? 1) > 0,
              let wb = info[kCGWindowBounds as String] as? [String: Double] else { return nil }
        let owner = info[kCGWindowOwnerName as String] as? String ?? "?"
        let name = info[kCGWindowName as String] as? String ?? ""
        if owner == "Window Server" || name == "Menubar" { return nil }
        let rect = CGRect(x: wb["X"] ?? 0, y: wb["Y"] ?? 0, width: wb["Width"] ?? 0, height: wb["Height"] ?? 0)
        guard rect.intersects(frame), rect.intersection(frame).width > 2, rect.intersection(frame).height > 2 else { return nil }
        return "\(owner) \(name) layer \(info[kCGWindowLayer as String] ?? 0)"
    }
}

let args = CommandLine.arguments
switch args.count > 1 ? args[1] : "" {
case "backdrop":
    showBackdrop()
case "png" where args.count == 5:
    writePNG(path: args[2], width: Int(args[3])!, height: Int(args[4])!)
case "window" where args.count == 4:
    guard let number = windowInfo(pid: Int(args[2])!, kind: args[3])?[kCGWindowNumber as String] as? Int else { exit(1) }
    print(number)
case "occluded" where args.count == 4:
    // Exit 0 und Liste, wenn etwas überdeckt; Exit 1, wenn frei.
    let list = occluders(pid: Int(args[2])!, kind: args[3])
    list.forEach { print($0) }
    exit(list.isEmpty ? 1 : 0)
case "bounds" where args.count == 4:
    // x,y,b,h in Punkten — für screencapture -R
    guard let b = windowInfo(pid: Int(args[2])!, kind: args[3])?[kCGWindowBounds as String] as? [String: Double] else { exit(1) }
    print([b["X"], b["Y"], b["Width"], b["Height"]].map { String(Int($0 ?? 0)) }.joined(separator: ","))
default:
    FileHandle.standardError.write(Data("Aufruf: screenshot-tool backdrop | png <datei> <b> <h> | window|bounds|occluded <pid> main|popover|child\n".utf8))
    exit(2)
}
