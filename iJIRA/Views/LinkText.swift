import AppKit
import SwiftUI

// MARK: - Zeigehand

extension View {
    /// Zeigehand-Cursor über klickbaren Links und link-artigen Buttons.
    func linkCursor() -> some View {
        modifier(LinkCursorModifier())
    }
}

private struct LinkCursorModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content.pointerStyle(.link)
        } else {
            content.onContinuousHover { phase in
                switch phase {
                case .active: NSCursor.pointingHand.set()
                case .ended: NSCursor.arrow.set()
                }
            }
        }
    }
}

// MARK: - Text mit Links

/// Text mit echten Links: Zeigehand über dem Link, Klick klappt auch mit
/// etwas Mausbewegung, Auswahl und Kopieren wie gewohnt.
///
/// SwiftUI-`Text` kann das nicht: Über einem Link bleibt der Cursor ein
/// Pfeil bzw. I-Beam, und der Klick zählt nur ohne jede Mausbewegung. Deshalb
/// laufen nur Zeilen mit Links hierüber, reiner Text bleibt `Text`.
///
/// Klicks gehen an die `openURL`-Aktion der Umgebung — so öffnen Browse-Links
/// in der Issue-Ansicht weiterhin die Detailview statt des Browsers.
///
/// Eine `NSTextView` meldet SwiftUI keine Text-Baseline; ohne `alignmentGuide`
/// gälte die Oberkante, und in Listen stünde der Aufzählungspunkt (bzw. Ziffer
/// oder Checkbox) eine Zeile über dem Text.
struct LinkTextView: View {
    let text: NSAttributedString

    var body: some View {
        LinkTextRepresentable(text: text)
            .alignmentGuide(.firstTextBaseline) { dimensions in
                // Eigene Instanz: SwiftUI garantiert hier keinen Main-Thread.
                TextMeasurer().firstBaseline(of: text, width: dimensions.width)
            }
    }
}

private struct LinkTextRepresentable: NSViewRepresentable {
    let text: NSAttributedString

    func makeNSView(context: Context) -> NSTextView {
        let tv = NSTextView(usingTextLayoutManager: false)
        tv.isEditable = false
        tv.isSelectable = true
        tv.isRichText = true
        tv.drawsBackground = false
        tv.textContainerInset = .zero
        tv.textContainer?.lineFragmentPadding = 0
        tv.textContainer?.widthTracksTextView = true
        tv.isVerticallyResizable = false
        tv.isHorizontallyResizable = false
        // Linkfarben stecken im Text selbst (Smart Links sehen anders aus als
        // Textlinks); hier nur der Cursor.
        tv.linkTextAttributes = [.cursor: NSCursor.pointingHand]
        tv.delegate = context.coordinator
        tv.textStorage?.setAttributedString(text)
        return tv
    }

    func updateNSView(_ tv: NSTextView, context: Context) {
        context.coordinator.openURL = context.environment.openURL
        if let storage = tv.textStorage, !storage.isEqual(to: text) {
            storage.setAttributedString(text)
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSTextView, context: Context) -> CGSize? {
        TextMeasurer.shared.size(of: text, width: proposal.width)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var openURL: OpenURLAction?

        func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
            let url = (link as? URL) ?? (link as? String).flatMap { URL(string: $0) }
            guard let url else { return false }
            if let openURL {
                openURL(url)
            } else {
                NSWorkspace.shared.open(url)
            }
            return true
        }
    }
}

/// Misst Text mit derselben Engine (TextKit 1), mit der `LinkTextView`
/// ihn setzt — sonst bricht die Zeile anders um als berechnet.
private final class TextMeasurer {
    /// Wiederverwendet für die häufigen Größenabfragen auf dem Main-Thread.
    @MainActor static let shared = TextMeasurer()

    private let storage = NSTextStorage()
    private let container = NSTextContainer()
    private let layoutManager = NSLayoutManager()

    init() {
        container.lineFragmentPadding = 0
        layoutManager.addTextContainer(container)
        storage.addLayoutManager(layoutManager)
    }

    /// Breite: höchstens die angebotene, sonst die natürliche — wie `Text`
    /// nimmt die View nur so viel Platz, wie der Text braucht.
    func size(of text: NSAttributedString, width: CGFloat?) -> CGSize {
        let available = layOut(text, width: width)
        let used = layoutManager.usedRect(for: container)
        return CGSize(width: min(ceil(used.width), available), height: ceil(used.height))
    }

    /// Abstand der ersten Grundlinie von der Oberkante.
    func firstBaseline(of text: NSAttributedString, width: CGFloat) -> CGFloat {
        layOut(text, width: width)
        guard layoutManager.numberOfGlyphs > 0 else { return 0 }
        return layoutManager.lineFragmentRect(forGlyphAt: 0, effectiveRange: nil).minY
            + layoutManager.location(forGlyphAt: 0).y
    }

    /// Setzt den Text und liefert die dabei verwendete Breite.
    @discardableResult
    private func layOut(_ text: NSAttributedString, width: CGFloat?) -> CGFloat {
        storage.setAttributedString(text)
        let available = width.flatMap { $0.isFinite ? max($0, 1) : nil } ?? 100_000
        container.containerSize = NSSize(width: available, height: .greatestFiniteMagnitude)
        layoutManager.ensureLayout(for: container)
        return available
    }
}

// MARK: - ADF → NSAttributedString

extension ADFNode {
    /// Enthält (rekursiv) einen Textlink oder Smart Link.
    var containsLink: Bool {
        if type == "inlineCard", attrs?.url != nil { return true }
        if marks?.contains(where: { $0.type == "link" }) == true { return true }
        return content?.contains { $0.containsLink } ?? false
    }
}

/// AppKit-Gegenstück zu `ADFContentView.inlineText` bzw. `attributedText()`
/// (`ADFRendering.swift`) für `LinkTextView`. Gleiche Gestaltung, nur mit
/// AppKit-Attributen — SwiftUI-Fonts lassen sich nicht in `NSFont` wandeln.
struct ADFAttributedBuilder {
    /// Schriftgröße in pt (13 = `.body`, 11 = `.subheadline`).
    var size: CGFloat = NSFont.systemFontSize

    private var accent: NSColor { .controlAccentColor }

    private func font(weight: NSFont.Weight = .regular, italic: Bool = false,
                      monospaced: Bool = false) -> NSFont {
        let base = monospaced
            ? NSFont.monospacedSystemFont(ofSize: size, weight: weight)
            : NSFont.systemFont(ofSize: size, weight: weight)
        return italic ? NSFontManager.shared.convert(base, toHaveTrait: .italicFontMask) : base
    }

    private func plain(_ string: String) -> NSAttributedString {
        NSAttributedString(string: string, attributes: [.font: font(), .foregroundColor: NSColor.labelColor])
    }

    /// Inline-Knoten einer Zeile (Absatz-Inhalt).
    func inline(_ nodes: [ADFNode]) -> NSAttributedString {
        let out = NSMutableAttributedString()
        nodes.forEach { appendInline($0, to: out) }
        return out
    }

    /// Ganzes Dokument kompakt (Sprechblasen im Newsfeed) — Aufbau wie
    /// `ADFNode.attributedText()`.
    func document(_ node: ADFNode) -> NSAttributedString {
        let out = NSMutableAttributedString()
        build(node, into: out)
        while out.string.hasSuffix("\n") {
            out.deleteCharacters(in: NSRange(location: out.length - 1, length: 1))
        }
        return out
    }

    private func build(_ node: ADFNode, into out: NSMutableAttributedString) {
        var skipContent = false
        switch node.type {
        case "text", "mention", "emoji", "hardBreak", "inlineCard", "status":
            appendInline(node, to: out)
            skipContent = true
        case "codeBlock":
            let code = node.content?.map { $0.plainText() }.joined(separator: "\n") ?? ""
            out.append(NSAttributedString(string: code + "\n", attributes: [
                .font: font(monospaced: true), .foregroundColor: NSColor.labelColor,
            ]))
            skipContent = true
        case "tableRow":
            for (index, cell) in (node.content ?? []).enumerated() {
                if index > 0 {
                    out.append(NSAttributedString(string: "  │  ", attributes: [
                        .font: font(), .foregroundColor: NSColor.secondaryLabelColor,
                    ]))
                }
                let cellText = NSMutableAttributedString()
                build(cell, into: cellText)
                while cellText.string.hasSuffix("\n") {
                    cellText.deleteCharacters(in: NSRange(location: cellText.length - 1, length: 1))
                }
                if cell.type == "tableHeader" {
                    cellText.addAttribute(.font, value: font(weight: .bold),
                                          range: NSRange(location: 0, length: cellText.length))
                }
                out.append(cellText)
            }
            out.append(plain("\n"))
            skipContent = true
        case "taskItem":
            out.append(plain(node.attrs?.state == "DONE" ? "☑ " : "☐ "))
        default:
            break
        }
        if !skipContent {
            node.content?.forEach { build($0, into: out) }
        }
        if node.type == "paragraph" || node.type == "taskItem" {
            out.append(plain("\n"))
        }
    }

    private func appendInline(_ node: ADFNode, to out: NSMutableAttributedString) {
        switch node.type {
        case "text":
            out.append(styledText(node))
        case "mention":
            out.append(NSAttributedString(string: node.attrs?.text ?? "@?", attributes: [
                .font: font(weight: .semibold), .foregroundColor: accent,
            ]))
        case "emoji":
            out.append(plain(node.attrs?.text ?? node.attrs?.shortName ?? ""))
        case "hardBreak":
            out.append(plain("\n"))
        case "inlineCard":
            guard let raw = node.attrs?.url, let url = URL(string: raw) else { return }
            // Wie in ADFContentView: Key bzw. Host statt Seitentitel.
            let label = JiraKeyParser.directKey(from: raw) ?? url.host ?? raw
            out.append(NSAttributedString(string: label, attributes: [
                .font: font(weight: .medium),
                .foregroundColor: accent,
                .backgroundColor: accent.withAlphaComponent(0.1),
                .link: url,
                .toolTip: raw,
            ]))
        case "status":
            out.append(NSAttributedString(string: " \(node.attrs?.text ?? "?") ", attributes: [
                .font: NSFont.systemFont(ofSize: size - 1, weight: .semibold),
                .foregroundColor: NSColor.secondaryLabelColor,
                .backgroundColor: NSColor.secondaryLabelColor.withAlphaComponent(0.15),
            ]))
        default:
            node.content?.forEach { appendInline($0, to: out) }
        }
    }

    private func styledText(_ node: ADFNode) -> NSAttributedString {
        var bold = false, italic = false, code = false
        var attributes: [NSAttributedString.Key: Any] = [.foregroundColor: NSColor.labelColor]
        for mark in node.marks ?? [] {
            switch mark.type {
            case "strong": bold = true
            case "em": italic = true
            case "code":
                code = true
                attributes[.backgroundColor] = NSColor.labelColor.withAlphaComponent(0.06)
            case "strike":
                attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
            case "link":
                if let href = mark.attrs?.href ?? mark.attrs?.url, let url = URL(string: href) {
                    attributes[.link] = url
                    attributes[.foregroundColor] = accent
                    attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue
                    attributes[.toolTip] = href
                }
            default:
                break
            }
        }
        attributes[.font] = font(weight: bold ? .bold : .regular, italic: italic, monospaced: code)
        return NSAttributedString(string: node.text ?? "", attributes: attributes)
    }
}
