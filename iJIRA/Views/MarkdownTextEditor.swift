import AppKit
import SwiftUI

/// Steuer-Objekt für den Editor: erlaubt der SwiftUI-Seite, an der aktuellen
/// Mention-Query Text zu ersetzen (Auswahl aus der Vorschlagsliste).
@MainActor
final class MarkdownEditorController {
    fileprivate weak var textView: NSTextView?

    /// Ersetzt die aktive `@…`-Query vor dem Cursor durch das Mention-Token.
    func insertMention(_ user: UserDTO) {
        guard let tv = textView, let accountId = user.accountId,
              let queryRange = MarkdownTextEditor.mentionQueryRange(in: tv) else { return }
        let token = "@[\(user.displayName ?? "?")](\(accountId)) "
        if tv.shouldChangeText(in: queryRange, replacementString: token) {
            tv.replaceCharacters(in: queryRange, with: token)
            tv.didChangeText()
        }
        tv.window?.makeFirstResponder(tv)
    }
}

/// NSTextView, der Datei-Drops abfängt: statt des Standardverhaltens
/// (Pfad/Dateiname als Text einfügen) übergibt er die URLs dem Handler —
/// der Composer lädt sie als Anhänge hoch.
final class DropAwareTextView: NSTextView {
    var onFileDrop: (([URL]) -> Void)?

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        if let onFileDrop,
           let urls = sender.draggingPasteboard.readObjects(
               forClasses: [NSURL.self],
               options: [.urlReadingFileURLsOnly: true]) as? [URL],
           !urls.isEmpty {
            onFileDrop(urls)
            return true
        }
        return super.performDragOperation(sender)
    }
}

/// NSTextView-Wrapper mit Live-Markdown-Syntaxfärbung.
/// Hebt die Syntax von `markdownToADFBody` hervor: ```blocks```, `code`,
/// **fett**, *kursiv*, ~~durch~~, # Überschriften, Listen, Tabellen.
/// Mentions (`@[Name](id)`) und hochgeladene Anhänge (`![Datei](media:…)`)
/// erscheinen als Pille wie im fertigen Kommentar — der Text dahinter bleibt
/// das Markdown-Token (Binding, Entwürfe, Kopieren unverändert), nur die
/// Syntax ist ausgeblendet und der Token verhält sich wie ein Zeichen.
struct MarkdownTextEditor: NSViewRepresentable {
    @Binding var text: String
    /// Optional: Controller für Mention-Einfügung.
    var controller: MarkdownEditorController? = nil
    /// Meldet die aktive Mention-Query hinter „@" am Cursor (nil = keine).
    var onMentionQuery: ((String?) -> Void)? = nil
    /// Optional: Datei-Drop (Upload als Anhang) statt Pfad-Einfügen.
    var onFileDrop: (([URL]) -> Void)? = nil
    /// Optional: Höhe des Inhalts (für mitwachsende Editoren, siehe
    /// `GrowingMarkdownEditor`).
    var onContentHeight: ((CGFloat) -> Void)? = nil

    func makeNSView(context: Context) -> NSScrollView {
        // TextKit 1 mit eigenem Layout-Manager — der blendet die Token-Syntax
        // aus und zeichnet die Pillen (TextKit 2 bietet dafür keinen Hook).
        let tv = DropAwareTextView(usingTextLayoutManager: false)
        tv.textContainer?.replaceLayoutManager(TokenLayoutManager())
        tv.minSize = .zero
        tv.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude,
                            height: CGFloat.greatestFiniteMagnitude)
        tv.isVerticallyResizable = true
        tv.isHorizontallyResizable = false
        tv.autoresizingMask = [.width]
        tv.textContainer?.widthTracksTextView = true
        tv.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        tv.onFileDrop = onFileDrop

        tv.delegate = context.coordinator
        tv.isRichText = true
        tv.allowsUndo = true
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.isAutomaticSpellingCorrectionEnabled = false
        tv.font = .systemFont(ofSize: NSFont.systemFontSize)
        tv.textContainerInset = NSSize(width: 4, height: 4)
        tv.drawsBackground = false

        controller?.textView = tv

        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = false
        scrollView.backgroundColor = .clear
        scrollView.documentView = tv
        context.coordinator.observeFrames(textView: tv, scrollView: scrollView)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let tv = scrollView.documentView as? NSTextView else { return }
        controller?.textView = tv
        (tv as? DropAwareTextView)?.onFileDrop = onFileDrop
        // `.disabled()` erreicht die NSTextView nicht von selbst.
        tv.isEditable = context.environment.isEnabled
        guard tv.string != text else { return }

        let saved = tv.selectedRange()
        tv.string = text
        applyMarkdownStyling(to: tv)
        let clamped = NSRange(location: min(saved.location, (text as NSString).length), length: 0)
        tv.setSelectedRange(clamped)
        context.coordinator.reportContentHeight(tv)
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: MarkdownTextEditor
        private weak var textView: NSTextView?
        private weak var scrollView: NSScrollView?
        private var lastReportedHeight: CGFloat = -1
        private var lastScrollViewHeight: CGFloat = 0

        init(_ parent: MarkdownTextEditor) { self.parent = parent }

        deinit {
            NotificationCenter.default.removeObserver(self)
        }

        func textDidChange(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView else { return }
            let saved = tv.selectedRange()
            parent.text = tv.string
            applyMarkdownStyling(to: tv)
            tv.setSelectedRange(saved)
            reportMentionQuery(tv)
            reportContentHeight(tv)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView else { return }
            // Neutral weiterschreiben: hinter einer Pille erbt der Cursor sonst
            // deren (teils unsichtbare) Attribute.
            tv.typingAttributes = MarkdownStyle.baseAttributes
            reportMentionQuery(tv)
        }

        // MARK: Pillen als ein Zeichen

        /// Der Cursor landet nie innerhalb einer Pille: Pfeiltasten springen
        /// über sie hinweg, ein Klick hinein setzt ihn an die nähere Kante,
        /// eine Auswahl umfasst Pillen immer ganz.
        func textView(_ textView: NSTextView,
                      willChangeSelectionFromCharacterRange old: NSRange,
                      toCharacterRange new: NSRange) -> NSRange {
            let tokens = EditorToken.find(in: textView.string)
            guard !tokens.isEmpty else { return new }
            if new.length == 0 {
                guard let token = tokens.first(where: { $0.strictlyContains(new.location) }) else {
                    return new
                }
                let start = token.range.location, end = NSMaxRange(token.range)
                let nearer = new.location - start < end - new.location ? start : end
                // Mausklick: an die nähere Kante. Tastatur: in Laufrichtung
                // über die Pille hinweg.
                if let type = NSApp.currentEvent?.type,
                   [.leftMouseDown, .leftMouseUp, .leftMouseDragged].contains(type) {
                    return NSRange(location: nearer, length: 0)
                }
                if old.location >= end { return NSRange(location: start, length: 0) }
                if NSMaxRange(old) <= start { return NSRange(location: end, length: 0) }
                return NSRange(location: nearer, length: 0)
            }
            var start = new.location, end = NSMaxRange(new)
            for token in tokens {
                if token.strictlyContains(start) { start = token.range.location }
                if token.strictlyContains(end) { end = NSMaxRange(token.range) }
            }
            return NSRange(location: start, length: end - start)
        }

        /// Bearbeitungen, die eine Pille nur anschneiden (z. B. ⌫ dahinter),
        /// erfassen sie ganz — ein halber Token wäre wieder rohes Markdown.
        func textView(_ textView: NSTextView, shouldChangeTextIn range: NSRange,
                      replacementString: String?) -> Bool {
            guard let replacement = replacementString else { return true }
            let tokens = EditorToken.find(in: textView.string)
            guard !tokens.isEmpty else { return true }
            var target = range
            for token in tokens {
                if range.length == 0 {
                    // Einfügen mitten in eine Pille → dahinter.
                    if token.strictlyContains(range.location) {
                        target = NSRange(location: NSMaxRange(token.range), length: 0)
                    }
                    continue
                }
                let overlap = NSIntersectionRange(target, token.range).length
                if overlap > 0 && overlap < token.range.length {
                    let start = min(target.location, token.range.location)
                    let end = max(NSMaxRange(target), NSMaxRange(token.range))
                    target = NSRange(location: start, length: end - start)
                }
            }
            guard target != range else { return true }
            if textView.shouldChangeText(in: target, replacementString: replacement) {
                textView.replaceCharacters(in: target, with: replacement)
                textView.didChangeText()
                let caret = target.location + (replacement as NSString).length
                textView.setSelectedRange(NSRange(location: caret, length: 0))
            }
            return false
        }

        // MARK: Mention-Query

        private func reportMentionQuery(_ tv: NSTextView) {
            guard let handler = parent.onMentionQuery else { return }
            if let range = MarkdownTextEditor.mentionQueryRange(in: tv) {
                let query = (tv.string as NSString).substring(with: range)
                handler(String(query.dropFirst())) // ohne "@"
            } else {
                handler(nil)
            }
        }

        // MARK: Höhe

        func observeFrames(textView: NSTextView, scrollView: NSScrollView) {
            self.textView = textView
            self.scrollView = scrollView
            textView.postsFrameChangedNotifications = true
            scrollView.postsFrameChangedNotifications = true
            NotificationCenter.default.addObserver(
                self, selector: #selector(textViewFrameChanged(_:)),
                name: NSView.frameDidChangeNotification, object: textView)
            NotificationCenter.default.addObserver(
                self, selector: #selector(scrollViewFrameChanged(_:)),
                name: NSView.frameDidChangeNotification, object: scrollView)
        }

        /// Breite geändert → Umbruch und damit Höhe neu.
        @objc private func textViewFrameChanged(_ notification: Notification) {
            guard let tv = textView else { return }
            reportContentHeight(tv)
        }

        /// Wächst der Editor beim Tippen, das umgebende Scrollen nachziehen,
        /// damit er nicht unten aus dem Fenster läuft.
        @objc private func scrollViewFrameChanged(_ notification: Notification) {
            guard let scrollView, let tv = textView else { return }
            let height = scrollView.frame.height
            defer { lastScrollViewHeight = height }
            guard height > lastScrollViewHeight, lastScrollViewHeight > 0,
                  tv.window?.firstResponder === tv else { return }
            scrollView.scrollToVisible(scrollView.bounds)
        }

        func reportContentHeight(_ tv: NSTextView) {
            guard let handler = parent.onContentHeight,
                  let layoutManager = tv.layoutManager,
                  let container = tv.textContainer,
                  container.containerSize.width > 20 // noch nicht eingepasst
            else { return }
            layoutManager.ensureLayout(for: container)
            let height = ceil(layoutManager.usedRect(for: container).height
                              + tv.textContainerInset.height * 2)
            guard abs(height - lastReportedHeight) > 0.5 else { return }
            lastReportedHeight = height
            // Nicht mitten im SwiftUI-Update den State ändern.
            DispatchQueue.main.async { handler(height) }
        }
    }

    /// Findet die aktive Mention-Query vor dem Cursor: ein "@" an Wortgrenze,
    /// gefolgt von Namenszeichen (max. 30) bis zum Cursor. Bereits fertige
    /// Tokens (`@[…](…)`) matchen nicht.
    static func mentionQueryRange(in tv: NSTextView) -> NSRange? {
        let selection = tv.selectedRange()
        guard selection.length == 0 else { return nil }
        let string = tv.string as NSString
        let caret = selection.location
        let start = max(0, caret - 31)
        func character(at location: Int) -> Character {
            guard let scalar = UnicodeScalar(string.character(at: location)) else { return " " }
            return Character(scalar)
        }
        var atLocation: Int?
        var index = caret - 1
        while index >= start {
            let ch = character(at: index)
            if ch == "@" {
                atLocation = index
                break
            }
            // Nur Namenszeichen zwischen @ und Cursor zulassen.
            if !(ch.isLetter || ch.isNumber || ch == " " || ch == "-" || ch == ".") {
                return nil
            }
            index -= 1
        }
        guard let at = atLocation else { return nil }
        // "@" muss am Anfang oder nach einem Nicht-Wortzeichen stehen.
        if at > 0 {
            let before = character(at: at - 1)
            if before.isLetter || before.isNumber { return nil }
        }
        // Fertiges Token? ("@[" direkt nach dem @)
        if at + 1 < string.length, string.character(at: at + 1) == UInt16(UInt8(ascii: "[")) {
            return nil
        }
        return NSRange(location: at, length: caret - at)
    }
}

// MARK: - Styling

private enum MDPattern {
    static let codeBlock = try! NSRegularExpression(
        pattern: "```[\\s\\S]*?```", options: .dotMatchesLineSeparators)
    static let inlineCode = try! NSRegularExpression(pattern: "`[^`\n]+`")
    static let bold = try! NSRegularExpression(pattern: "\\*\\*[^\\*\n]+\\*\\*")
    static let italic = try! NSRegularExpression(pattern: "(?<!\\*)\\*(?!\\*)[^\\*\n]+\\*(?!\\*)")
    static let heading = try! NSRegularExpression(pattern: "^#{1,6} .*$", options: .anchorsMatchLines)
    static let listMarker = try! NSRegularExpression(
        pattern: "^[ \\t]*([-*+] (?:\\[[ xX]\\] )?|\\d+[.)] |> )", options: .anchorsMatchLines)
    static let strike = try! NSRegularExpression(pattern: "~~[^~\n]+~~")
    /// Tabellenzeilen (beginnen mit |) — monospaced, damit Spalten fluchten.
    static let tableRow = try! NSRegularExpression(pattern: "^[ \\t]*\\|.*$", options: .anchorsMatchLines)
    static let tableDelimiter = try! NSRegularExpression(
        pattern: "^[ \\t]*\\|?[ \\t]*:?-+:?[ \\t]*(\\|[ \\t]*:?-+:?[ \\t]*)+\\|?[ \\t]*$",
        options: .anchorsMatchLines)
}

private func applyMarkdownStyling(to tv: NSTextView) {
    guard let storage = tv.textStorage else { return }
    let str = storage.string
    let full = NSRange(str.startIndex..., in: str)
    let baseFont = MarkdownStyle.baseFont

    storage.beginEditing()

    // Reset (entfernt auch Pillen-Attribute verschwundener Tokens)
    storage.setAttributes(MarkdownStyle.baseAttributes, range: full)

    // Tabellen: monospaced, Trennzeile dezent
    MDPattern.tableRow.enumerateMatches(in: str, range: full) { m, _, _ in
        guard let r = m?.range else { return }
        storage.addAttribute(.font,
                             value: NSFont.monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .regular),
                             range: r)
    }
    MDPattern.tableDelimiter.enumerateMatches(in: str, range: full) { m, _, _ in
        guard let r = m?.range else { return }
        storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: r)
    }

    // Code blocks
    MDPattern.codeBlock.enumerateMatches(in: str, range: full) { m, _, _ in
        guard let r = m?.range else { return }
        storage.addAttributes([
            .font: NSFont.monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .regular),
            .foregroundColor: NSColor.systemOrange,
            .backgroundColor: NSColor.labelColor.withAlphaComponent(0.05)
        ], range: r)
    }

    // Inline code
    MDPattern.inlineCode.enumerateMatches(in: str, range: full) { m, _, _ in
        guard let r = m?.range else { return }
        storage.addAttributes([
            .font: NSFont.monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .regular),
            .foregroundColor: NSColor.systemOrange,
            .backgroundColor: NSColor.labelColor.withAlphaComponent(0.05)
        ], range: r)
    }

    // Bold
    MDPattern.bold.enumerateMatches(in: str, range: full) { m, _, _ in
        guard let r = m?.range else { return }
        storage.addAttribute(.font, value: NSFont.boldSystemFont(ofSize: NSFont.systemFontSize), range: r)
    }

    // Italic
    MDPattern.italic.enumerateMatches(in: str, range: full) { m, _, _ in
        guard let r = m?.range else { return }
        let italicFont = NSFontManager.shared.convert(baseFont, toHaveTrait: .italicFontMask)
        storage.addAttribute(.font, value: italicFont, range: r)
    }

    // Durchgestrichen
    MDPattern.strike.enumerateMatches(in: str, range: full) { m, _, _ in
        guard let r = m?.range else { return }
        storage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: r)
    }

    // Überschriften
    MDPattern.heading.enumerateMatches(in: str, range: full) { m, _, _ in
        guard let r = m?.range else { return }
        storage.addAttribute(.font, value: NSFont.boldSystemFont(ofSize: NSFont.systemFontSize + 1), range: r)
    }

    // Listen-/Zitat-Marker dezent hervorheben
    MDPattern.listMarker.enumerateMatches(in: str, range: full) { m, _, _ in
        guard let r = m?.range else { return }
        storage.addAttribute(.foregroundColor, value: NSColor.secondaryLabelColor, range: r)
    }

    // Zuletzt: Mentions und Anhänge als Pillen (überschreiben alles darunter).
    for token in EditorToken.find(in: str) {
        token.apply(to: storage)
    }

    storage.endEditing()

    // Ein- und Ausblenden ändert die Glyphen, nicht nur Attribute — Glyphen
    // und Layout deshalb ausdrücklich neu erzeugen lassen.
    if let layoutManager = tv.layoutManager {
        layoutManager.invalidateGlyphs(forCharacterRange: full, changeInLength: 0, actualCharacterRange: nil)
        layoutManager.invalidateLayout(forCharacterRange: full, actualCharacterRange: nil)
    }
}

enum MarkdownStyle {
    static let baseFont = NSFont.systemFont(ofSize: NSFont.systemFontSize)
    static let baseAttributes: [NSAttributedString.Key: Any] = [
        .font: baseFont,
        .foregroundColor: NSColor.labelColor,
    ]
}

// MARK: - Pillen (Mentions, Anhänge)

extension NSAttributedString.Key {
    /// Zeichen wird nicht dargestellt (Token-Syntax wie `[`, `](id)`).
    fileprivate static let tokenHidden = NSAttributedString.Key("de.entrecode.iJIRA.tokenHidden")
    /// Hintergrund-Pille; Wert `TokenPill` (eine Instanz je Token, damit
    /// benachbarte Pillen getrennt bleiben).
    fileprivate static let tokenPill = NSAttributedString.Key("de.entrecode.iJIRA.tokenPill")
    /// Zeichen wird durch ein Symbol ersetzt; Wert `TokenIcon`.
    fileprivate static let tokenIcon = NSAttributedString.Key("de.entrecode.iJIRA.tokenIcon")
}

/// Ein Markdown-Token, das der Editor als Objekt zeigt.
struct EditorToken {
    enum Kind {
        /// `@[Name](accountId)` → „@Name"
        case mention
        /// `![Datei](media:uuid)` → „📎 Datei"
        case media
        /// `[Datei](…/attachment/content/…)` — Upload ohne Media-UUID
        case attachmentLink
        /// `[Beschriftung](ijira-keep:art/N)` — beim Bearbeiten erhaltener
        /// Jira-Inhalt (Bild, Panel, Datum …), siehe `adfToMarkdown`.
        case kept
    }

    let kind: Kind
    /// Ganzer Token im Text.
    let range: NSRange
    /// Sichtbarer Name (Person bzw. Datei).
    let labelRange: NSRange
    /// Bei `.kept`: Art des Inhalts („panel", „date" …) fürs Symbol.
    var keptKind: String? = nil

    private static let mentionRegex = try! NSRegularExpression(
        pattern: "@\\[([^\\]\n]+)\\]\\([^)\n]+\\)")
    private static let mediaRegex = try! NSRegularExpression(
        pattern: "!\\[([^\\]\n]*)\\]\\(media:[^)\n]+\\)")
    private static let attachmentLinkRegex = try! NSRegularExpression(
        pattern: "(?<!!)\\[([^\\]\n]+)\\]\\(https?://[^)\\s]*/attachment/content/[^)\\s]*\\)")
    private static let keptRegex = try! NSRegularExpression(
        pattern: "\\[([^\\]\n]+)\\]\\(ijira-keep:([a-z]+)/[0-9]+\\)")

    static func find(in string: String) -> [EditorToken] {
        let full = NSRange(location: 0, length: (string as NSString).length)
        var tokens: [EditorToken] = []
        func collect(_ regex: NSRegularExpression, _ kind: Kind) {
            for match in regex.matches(in: string, range: full) {
                tokens.append(EditorToken(kind: kind, range: match.range, labelRange: match.range(at: 1)))
            }
        }
        collect(mentionRegex, .mention)
        collect(mediaRegex, .media)
        collect(attachmentLinkRegex, .attachmentLink)
        for match in keptRegex.matches(in: string, range: full) {
            let kind = (string as NSString).substring(with: match.range(at: 2))
            tokens.append(EditorToken(kind: .kept, range: match.range,
                                      labelRange: match.range(at: 1), keptKind: kind))
        }
        return tokens.sorted { $0.range.location < $1.range.location }
    }

    /// Liegt `location` echt innerhalb (nicht an einer Kante)?
    func strictlyContains(_ location: Int) -> Bool {
        range.location < location && location < NSMaxRange(range)
    }

    /// Gestaltung im Editor: Syntax ausblenden, Namen hervorheben, Pille
    /// dahinter, bei Anhängen ein Büroklammer-Symbol vorn.
    fileprivate func apply(to storage: NSTextStorage) {
        let size = NSFont.systemFontSize
        let font = NSFont.systemFont(ofSize: size, weight: .semibold)
        let color: NSColor = switch kind {
        case .mention: .controlAccentColor
        case .media, .attachmentLink: .systemTeal
        case .kept: .secondaryLabelColor
        }
        let text = storage.string as NSString

        storage.addAttributes([
            .tokenPill: TokenPill(color: color.withAlphaComponent(0.15)),
            .toolTip: tooltip(in: text),
        ], range: range)
        storage.addAttributes([.font: font, .foregroundColor: color], range: labelRange)

        let labelEnd = labelRange.location == NSNotFound ? range.location + 2 : NSMaxRange(labelRange)
        hide(NSRange(location: labelEnd, length: NSMaxRange(range) - labelEnd), in: storage)

        switch kind {
        case .mention:
            // „@" bleibt sichtbar, „[" fällt weg.
            storage.addAttributes([.font: font, .foregroundColor: color],
                                  range: NSRange(location: range.location, length: 1))
            hide(NSRange(location: range.location + 1, length: 1), in: storage)
        case .media:
            // „!" wird zum Symbol, „[" fällt weg.
            markIcon(at: range.location, color: color, font: font, in: storage)
            hide(NSRange(location: range.location + 1, length: 1), in: storage)
        case .attachmentLink:
            // „[" wird zum Symbol.
            markIcon(at: range.location, color: color, font: font, in: storage)
        case .kept:
            markIcon(at: range.location, color: color, font: font, in: storage,
                     symbolName: Self.keptSymbol(keptKind))
        }
    }

    private static func keptSymbol(_ kind: String?) -> String {
        switch kind {
        case "media": return "paperclip"
        case "panel": return "info.square"
        case "expand": return "chevron.right.square"
        case "table": return "tablecells"
        case "date": return "calendar"
        case "status": return "tag"
        case "text": return "paintbrush"
        case "card": return "link"
        case "list": return "list.bullet"
        case "quote": return "text.quote"
        case "emoji": return "face.smiling"
        default: return "puzzlepiece"
        }
    }

    private func tooltip(in text: NSString) -> String {
        let label = labelRange.location == NSNotFound ? "" : text.substring(with: labelRange)
        switch kind {
        case .mention: return String(localized: "Erwähnung: \(label)")
        case .media, .attachmentLink:
            return label.isEmpty ? String(localized: "Anhang: Datei") : String(localized: "Anhang: \(label)")
        case .kept:
            return String(localized: "Bleibt unverändert erhalten; ändern nur in Jira: \(label)")
        }
    }

    private func hide(_ hidden: NSRange, in storage: NSTextStorage) {
        guard hidden.length > 0 else { return }
        storage.addAttribute(.tokenHidden, value: true, range: hidden)
    }

    /// Das Zeichen bleibt im Layout, wird aber unsichtbar und per Kerning
    /// auf Symbolbreite gebracht; das Symbol zeichnet `TokenLayoutManager`.
    private func markIcon(at location: Int, color: NSColor, font: NSFont, in storage: NSTextStorage,
                          symbolName: String = "paperclip") {
        let range = NSRange(location: location, length: 1)
        let character = (storage.string as NSString).substring(with: range)
        let glyphWidth = (character as NSString).size(withAttributes: [.font: font]).width
        let iconWidth = ceil(font.pointSize * 1.25)
        storage.addAttributes([
            .font: font,
            .foregroundColor: NSColor.clear,
            .kern: max(0, iconWidth - glyphWidth),
            .tokenIcon: TokenIcon(symbolName: symbolName, color: color, pointSize: font.pointSize - 1),
        ], range: range)
    }
}

/// Hintergrundfarbe einer Pille. Klasse statt Farbe: gleiche Farben
/// benachbarter Tokens würden sonst zu einer Pille verschmelzen.
private final class TokenPill: NSObject {
    let color: NSColor
    init(color: NSColor) { self.color = color }
}

private final class TokenIcon: NSObject {
    let symbolName: String
    let color: NSColor
    let pointSize: CGFloat

    init(symbolName: String, color: NSColor, pointSize: CGFloat) {
        self.symbolName = symbolName
        self.color = color
        self.pointSize = pointSize
    }

    /// Symbol eingefärbt und seitenrichtig (NSTextView ist geflippt) zeichnen.
    func draw(centeredIn rect: NSRect) {
        guard let base = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: pointSize, weight: .semibold)) else { return }
        let color = self.color
        let tinted = NSImage(size: base.size, flipped: false) { bounds in
            base.draw(in: bounds)
            color.set()
            bounds.fill(using: .sourceAtop)
            return true
        }
        let size = base.size
        let target = NSRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2,
                            width: size.width, height: size.height)
        tinted.draw(in: target, from: .zero, operation: .sourceOver, fraction: 1,
                    respectFlipped: true, hints: nil)
    }
}

/// TextKit-1-Layout-Manager des Editors: blendet Token-Syntax aus (Null-
/// Glyphen ohne Breite) und zeichnet Pillen-Hintergründe und Symbole.
final class TokenLayoutManager: NSLayoutManager, NSLayoutManagerDelegate {
    override init() {
        super.init()
        delegate = self
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        delegate = self
    }

    func layoutManager(_ layoutManager: NSLayoutManager,
                       shouldGenerateGlyphs glyphs: UnsafePointer<CGGlyph>,
                       properties props: UnsafePointer<NSLayoutManager.GlyphProperty>,
                       characterIndexes charIndexes: UnsafePointer<Int>,
                       font aFont: NSFont,
                       forGlyphRange glyphRange: NSRange) -> Int {
        guard let storage = textStorage else { return 0 }
        var modified: [NSLayoutManager.GlyphProperty]?
        for index in 0..<glyphRange.length {
            let charIndex = charIndexes[index]
            guard charIndex < storage.length,
                  storage.attribute(.tokenHidden, at: charIndex, effectiveRange: nil) != nil
            else { continue }
            if modified == nil {
                modified = Array(UnsafeBufferPointer(start: props, count: glyphRange.length))
            }
            modified?[index] = .null
        }
        guard let modified else { return 0 }
        modified.withUnsafeBufferPointer { buffer in
            layoutManager.setGlyphs(glyphs, properties: buffer.baseAddress!,
                                    characterIndexes: charIndexes, font: aFont,
                                    forGlyphRange: glyphRange)
        }
        return glyphRange.length
    }

    /// Pillen zuerst, dann der Rest (Auswahl liegt so über der Pille).
    override func drawBackground(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint) {
        if let storage = textStorage, let container = textContainers.first {
            let charRange = characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)
            storage.enumerateAttribute(.tokenPill, in: charRange) { value, range, _ in
                guard let pill = value as? TokenPill else { return }
                let glyphs = glyphRange(forCharacterRange: range, actualCharacterRange: nil)
                enumerateEnclosingRects(forGlyphRange: glyphs,
                                        withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0),
                                        in: container) { rect, _ in
                    let shape = rect.offsetBy(dx: origin.x, dy: origin.y).insetBy(dx: -2, dy: 0.5)
                    pill.color.setFill()
                    NSBezierPath(roundedRect: shape, xRadius: 4, yRadius: 4).fill()
                }
            }
        }
        super.drawBackground(forGlyphRange: glyphsToShow, at: origin)
    }

    override func drawGlyphs(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint) {
        super.drawGlyphs(forGlyphRange: glyphsToShow, at: origin)
        guard let storage = textStorage else { return }
        let charRange = characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)
        storage.enumerateAttribute(.tokenIcon, in: charRange) { value, range, _ in
            guard let icon = value as? TokenIcon else { return }
            let glyphIndex = glyphIndexForCharacter(at: range.location)
            let line = lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: nil)
            let used = lineFragmentUsedRect(forGlyphAt: glyphIndex, effectiveRange: nil)
            let glyphX = line.minX + location(forGlyphAt: glyphIndex).x
            let width = ceil(icon.pointSize * 1.25 + 1)
            let slot = NSRect(x: origin.x + glyphX, y: origin.y + used.minY,
                              width: width, height: used.height)
            icon.draw(centeredIn: slot)
        }
    }
}

// MARK: - Mitwachsender Editor

/// Markdown-Editor, der mit dem Text wächst — von `minHeight` bis
/// `maxHeight`, darüber scrollt er.
struct GrowingMarkdownEditor: View {
    @Binding var text: String
    var controller: MarkdownEditorController? = nil
    var onMentionQuery: ((String?) -> Void)? = nil
    var onFileDrop: (([URL]) -> Void)? = nil
    var minHeight: CGFloat
    var maxHeight: CGFloat

    @State private var contentHeight: CGFloat = 0

    var body: some View {
        MarkdownTextEditor(text: $text,
                           controller: controller,
                           onMentionQuery: onMentionQuery,
                           onFileDrop: onFileDrop,
                           onContentHeight: { contentHeight = $0 })
            .frame(height: min(max(contentHeight, minHeight), maxHeight))
    }
}
