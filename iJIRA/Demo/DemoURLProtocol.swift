#if DEBUG
import AppKit
import Foundation

/// Beantwortet im Demo-Modus jede HTTP(S)-Anfrage der App aus `DemoWorld`.
/// Anfragen an andere Hosts scheitern wie ohne Netz — im Demo-Modus verlässt
/// nichts den Prozess.
final class DemoURLProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool {
        guard DemoMode.isActive, let scheme = request.url?.scheme?.lowercased() else { return false }
        return scheme == "http" || scheme == "https"
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, url.host == DemoMode.siteHost || url.host == DemoMode.harvestHost else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        let answer = DemoWorld.shared.respond(method: request.httpMethod ?? "GET", url: url, body: bodyData())
        Log.app.info("Demo: \(self.request.httpMethod ?? "GET", privacy: .public) \(url.path, privacy: .public) → \(answer.status) (\(answer.body.count) B)")
        let response = HTTPURLResponse(url: url, statusCode: answer.status, httpVersion: "HTTP/1.1",
                                       headerFields: ["Content-Type": answer.contentType])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: answer.body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    /// URLSession reicht den Body an Protokolle als Stream weiter, nicht als
    /// `httpBody`.
    private func bodyData() -> Data? {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 16_384)
        while stream.hasBytesAvailable {
            let read = stream.read(&buffer, maxLength: buffer.count)
            guard read > 0 else { break }
            data.append(buffer, count: read)
        }
        return data
    }
}

/// Bilder der Demo-Site: Avatare mit Initialen und ein Design-Entwurf als
/// Anhang.
enum DemoImages {
    static func avatar(initials: String, colors: (UInt32, UInt32)) -> Data {
        render(width: 96, height: 96) { rect in
            let gradient = NSGradient(starting: color(colors.0), ending: color(colors.1))
            gradient?.draw(in: rect, angle: -45)
            let font = NSFont.systemFont(ofSize: 38, weight: .semibold)
            let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.white]
            let text = initials as NSString
            let size = text.size(withAttributes: attributes)
            text.draw(at: NSPoint(x: (rect.width - size.width) / 2, y: (rect.height - size.height) / 2),
                      withAttributes: attributes)
        }
    }

    /// Entwurf des Konflikt-Dialogs (Anhang an NOVA-142).
    static let conflictScreen: Data = render(width: 1200, height: 760) { rect in
        color(0x0B1020).setFill()
        rect.fill()
        let title: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 34, weight: .bold),
                                                    .foregroundColor: NSColor.white]
        ("Two versions of “Weekend trip”" as NSString).draw(at: NSPoint(x: 80, y: 650), withAttributes: title)
        let cards: [(String, String, [String], UInt32)] = [
            ("This iPhone · 09:41", "Weekend trip to Lisbon", ["Book train", "Pack charger", "Pastéis de nata"], 0x00E5FF),
            ("iPad · 09:38", "Weekend trip", ["Pack charger", "Book train", "Museum tickets"], 0x5A6CFF),
        ]
        for (index, card) in cards.enumerated() {
            let frame = NSRect(x: 80 + CGFloat(index) * 540, y: 170, width: 500, height: 430)
            let path = NSBezierPath(roundedRect: frame, xRadius: 28, yRadius: 28)
            color(0x16203F).setFill()
            path.fill()
            color(card.3).setStroke()
            path.lineWidth = 3
            path.stroke()
            let small: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 22, weight: .medium),
                                                        .foregroundColor: color(card.3)]
            (card.0 as NSString).draw(at: NSPoint(x: frame.minX + 36, y: frame.maxY - 66), withAttributes: small)
            let heading: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 30, weight: .semibold),
                                                          .foregroundColor: NSColor.white]
            (card.1 as NSString).draw(at: NSPoint(x: frame.minX + 36, y: frame.maxY - 126), withAttributes: heading)
            let item: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 26),
                                                       .foregroundColor: NSColor(white: 0.85, alpha: 1)]
            for (row, text) in card.2.enumerated() {
                let y = frame.maxY - 200 - CGFloat(row) * 62
                let box = NSBezierPath(roundedRect: NSRect(x: frame.minX + 36, y: y, width: 28, height: 28), xRadius: 7, yRadius: 7)
                NSColor(white: 0.6, alpha: 1).setStroke()
                box.lineWidth = 2
                box.stroke()
                (text as NSString).draw(at: NSPoint(x: frame.minX + 84, y: y - 2), withAttributes: item)
            }
        }
        let buttons: [(String, UInt32, NSColor)] = [("Keep both", 0x00E5FF, color(0x0B1020)),
                                                    ("Use this version", 0x2A3558, .white)]
        for (index, button) in buttons.enumerated() {
            let frame = NSRect(x: 80 + CGFloat(index) * 300, y: 70, width: 270, height: 64)
            color(button.1).setFill()
            NSBezierPath(roundedRect: frame, xRadius: 32, yRadius: 32).fill()
            let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 24, weight: .semibold),
                                                             .foregroundColor: button.2]
            let size = (button.0 as NSString).size(withAttributes: attributes)
            (button.0 as NSString).draw(at: NSPoint(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2),
                                        withAttributes: attributes)
        }
    }

    private static func color(_ hex: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }

    private static func render(width: Int, height: Int, draw: (NSRect) -> Void) -> Data {
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: rep) else { return Data() }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        draw(NSRect(x: 0, y: 0, width: width, height: height))
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:]) ?? Data()
    }
}
#endif
