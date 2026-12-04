import Foundation

/// Rückrichtung zu `markdownToADFDoc`: wandelt ein ADF-Dokument in unser
/// Markdown-Subset, damit Beschreibungen im selben Editor bearbeitet werden
/// können wie Kommentare.
///
/// Was Markdown nicht abbilden kann (Bilder, Panels, Ausklappbereiche,
/// Datum, Status, farbiger Text …), steht als Pille an seiner Stelle:
/// `[Beschriftung](ijira-keep:art/N)`. Beim Speichern setzt
/// `markdownToADFDoc` dort den Originalknoten mit allen Attributen ein.
/// Pillen lassen sich verschieben und löschen, ihr Inhalt nur in Jira ändern.
struct ADFMarkdownConversion {
    let markdown: String
    let kept: KeptADF
}

/// Was beim Bearbeiten unverändert erhalten bleibt.
struct KeptADF: @unchecked Sendable {
    /// Originalknoten der Pillen; der Index steht im Token.
    var nodes: [[String: Any]] = []
    /// Original-Tabellen, die als Markdown-Tabelle im Text stehen, in
    /// Reihenfolge. Bleibt die Spaltenzahl gleich, bekommen sie beim
    /// Speichern Spaltenbreiten und Layout zurück.
    var tables: [[String: Any]] = []
    /// Attribute der Code-Blöcke in Reihenfolge (z. B. Zeilenumbruch `wrap`).
    var codeBlocks: [[String: Any]] = []

    var isEmpty: Bool { nodes.isEmpty && tables.isEmpty && codeBlocks.isEmpty }
}

/// Präfix des Pillen-Links; der Editor und `markdownToADFDoc` erkennen ihn.
let keptTokenScheme = "ijira-keep:"

/// Unsichtbarer Word Joiner, beim Speichern entfernt (`markdownToADFDoc`):
/// - In einem Issue-Key vor dem Bindestrich bzw. in einer URL vor „://"
///   erkennt der Parser keine Ticket-Karte und keinen Link — Keys und URLs,
///   die in Jira reiner Text sind, bleiben so Text.
/// - Allein auf einer Zeile hält er Leerzeilen innerhalb eines Absatzes
///   und leere Absätze (Abstände in Jira), die Markdown sonst verschluckt.
let plainTextGuard: Character = "\u{2060}"

private let plainKeyRegex = try! NSRegularExpression(pattern: "(?<![A-Za-z0-9_])([A-Z][A-Z0-9_]*)(-[0-9]+)")
private let plainURLRegex = try! NSRegularExpression(pattern: "(?<![A-Za-z0-9])(https?|mailto)(:)")

/// Setzt den Word Joiner in Keys und URLs, die sonst zu Karte/Link würden.
private func guardAutoLinks(_ text: String) -> String {
    var result = text
    for regex in [plainURLRegex, plainKeyRegex] {
        let ns = result as NSString
        let matches = regex.matches(in: result, range: NSRange(location: 0, length: ns.length))
        // Von hinten einsetzen, damit die Positionen gültig bleiben.
        for match in matches.reversed() {
            let insertAt = match.range(at: 2).location
            result = (result as NSString).replacingCharacters(
                in: NSRange(location: insertAt, length: 0), with: String(plainTextGuard))
        }
    }
    return result
}

func adfToMarkdown(_ document: ADFNode, siteBase: URL?) -> ADFMarkdownConversion {
    var lines: [String] = []
    var kept = KeptADF()

    for node in document.content ?? [] {
        convertBlock(node, siteBase: siteBase, into: &lines, kept: &kept, topLevel: true)
    }

    // Doppelte Leerzeilen am Ende vermeiden.
    while lines.last?.isEmpty == true { lines.removeLast() }
    return ADFMarkdownConversion(markdown: lines.joined(separator: "\n"), kept: kept)
}

// MARK: - Pillen

/// Legt den Originalknoten ab und liefert den Token dafür.
private func keepToken(_ node: ADFNode, kind: String, label: String,
                       kept: inout KeptADF, padding: (String, String) = ("", "")) -> String {
    guard let dict = node.jsonDictionary() else { return "" }
    kept.nodes.append(dict)
    let text = padding.0 + pillLabel(label) + padding.1
    return "[\(text)](\(keptTokenScheme)\(kind)/\(kept.nodes.count - 1))"
}

/// Beschriftung ohne Zeichen, die als Markdown gelesen würden, und kurz.
private func pillLabel(_ raw: String) -> String {
    let forbidden = Set("[]\\`*_~|<>")
    var text = String(raw.map { $0.isNewline ? " " : $0 }.filter { !forbidden.contains($0) })
    text = text.replacingOccurrences(of: "  +", with: " ", options: .regularExpression)
        .trimmingCharacters(in: .whitespaces)
    if text.count > 60 { text = String(text.prefix(57)).trimmingCharacters(in: .whitespaces) + "…" }
    return text.isEmpty ? "…" : text
}

/// Erste Worte des Inhalts, für Beschriftungen.
private func excerpt(_ node: ADFNode) -> String {
    node.plainText().replacingOccurrences(of: "\n", with: " ")
}

private func blockPill(_ node: ADFNode, kept: inout KeptADF) -> String {
    let text = excerpt(node)
    let (kind, label): (String, String)
    switch node.type {
    case "mediaSingle", "mediaGroup", "media":
        let names = mediaNames(node)
        kind = "media"
        label = names.isEmpty ? String(localized: "Anhang") : names.joined(separator: ", ")
    case "panel":
        kind = "panel"
        label = text.isEmpty ? String(localized: "Panel") : String(localized: "Panel: \(text)")
    case "expand", "nestedExpand":
        let title = node.rawAttrs?["title"]?.stringValue ?? ""
        kind = "expand"
        label = String(localized: "Ausklappbereich: \(title.isEmpty ? text : title)")
    case "table":
        kind = "table"
        label = text.isEmpty ? String(localized: "Tabelle") : String(localized: "Tabelle: \(text)")
    case "extension", "bodiedExtension":
        let key = node.rawAttrs?["extensionKey"]?.stringValue ?? ""
        kind = "macro"
        label = String(localized: "Makro: \(key.isEmpty ? text : key)")
    case "blockCard", "embedCard":
        kind = "card"
        label = node.attrs?.url ?? String(localized: "Link-Karte")
    case "bulletList", "orderedList", "taskList", "decisionList":
        kind = "list"
        label = String(localized: "Liste: \(text)")
    case "blockquote":
        kind = "quote"
        label = String(localized: "Zitat: \(text)")
    default:
        kind = "block"
        label = text.isEmpty ? (node.type ?? "?") : text
    }
    return keepToken(node, kind: kind, label: label, kept: &kept)
}

private func mediaNames(_ node: ADFNode) -> [String] {
    if node.type == "media" || node.type == "mediaInline" {
        return [node.attrs?.alt].compactMap { $0 }.filter { !$0.isEmpty }
    }
    return (node.content ?? []).flatMap(mediaNames)
}

/// Absatz-/Block-Marks (Ausrichtung, Einrückung, Breite) kann Markdown nicht.
private func hasBlockMarks(_ node: ADFNode) -> Bool {
    !(node.marks ?? []).isEmpty
}

// MARK: - Blöcke

private func convertBlock(_ node: ADFNode, siteBase: URL?,
                          into lines: inout [String], kept: inout KeptADF,
                          topLevel: Bool = false) {
    switch node.type {
    case "paragraph" where !hasBlockMarks(node):
        let text = inlineMarkdown(node.content ?? [], siteBase: siteBase, kept: &kept)
        lines.append(contentsOf: text.components(separatedBy: "\n").map(paragraphLine))
        lines.append("")

    case "heading" where !hasBlockMarks(node):
        let level = min(max(node.attrs?.level ?? 1, 1), 6)
        // hardBreaks in Überschriften kann Markdown nicht — zu Leerzeichen.
        let text = inlineMarkdown(node.content ?? [], siteBase: siteBase, kept: &kept)
            .replacingOccurrences(of: "\n", with: " ")
        lines.append(String(repeating: "#", count: level) + " " + text)
        lines.append("")

    case "codeBlock" where !hasBlockMarks(node):
        kept.codeBlocks.append(node.jsonDictionary()?["attrs"] as? [String: Any] ?? [:])
        let lang = node.attrs?.language ?? ""
        let code = node.content?.map { $0.text ?? "" }.joined() ?? ""
        // Enthält der Code selbst ```, wird mit ~~~ eingezäunt.
        let fence = code.contains("```") ? "~~~" : "```"
        lines.append(fence + lang)
        lines.append(contentsOf: code.components(separatedBy: "\n"))
        lines.append(fence)
        lines.append("")

    // (`where` gälte bei mehreren Mustern nur für das letzte — daher so.)
    case let type? where ["bulletList", "orderedList", "taskList"].contains(type) && isMarkdownList(node):
        lines.append(contentsOf: listLines(node, indent: 0, siteBase: siteBase, kept: &kept))
        lines.append("")

    case "blockquote" where isMarkdownQuote(node):
        var inner: [String] = []
        for child in node.content ?? [] {
            convertBlock(child, siteBase: siteBase, into: &inner, kept: &kept)
        }
        while inner.last?.isEmpty == true { inner.removeLast() }
        lines.append(contentsOf: inner.map { $0.isEmpty ? ">" : "> " + $0 })
        lines.append("")

    case "rule":
        lines.append("---")
        lines.append("")

    case "table" where topLevel:
        if let table = tableMarkdown(node, siteBase: siteBase, kept: &kept),
           let dict = node.jsonDictionary() {
            kept.tables.append(dict)
            lines.append(contentsOf: table)
        } else {
            lines.append(blockPill(node, kept: &kept))
        }
        lines.append("")

    default:
        // Alles andere bleibt als Pille an seiner Stelle erhalten.
        lines.append(blockPill(node, kept: &kept))
        lines.append("")
    }
}

/// Lässt sich die Liste verlustfrei als Markdown schreiben? Punkte mit
/// einem Absatz, danach höchstens Unterlisten; Aufgaben nur mit Inline-Text.
private func isMarkdownList(_ list: ADFNode) -> Bool {
    if list.type == "taskList" {
        return (list.content ?? []).allSatisfy { child in
            child.type == "taskItem"
                ? (child.content ?? []).allSatisfy { !isBlockType($0.type) }
                : child.type == "taskList" && isMarkdownList(child)
        }
    }
    return (list.content ?? []).allSatisfy { item in
        guard item.type == "listItem", !hasBlockMarks(item) else { return false }
        let children = item.content ?? []
        guard let first = children.first, first.type == "paragraph", !hasBlockMarks(first) else {
            return children.isEmpty
        }
        return children.dropFirst().allSatisfy { child in
            ["bulletList", "orderedList", "taskList"].contains(child.type ?? "") && isMarkdownList(child)
        }
    }
}

/// Zitate mit Absätzen, Listen und Code lassen sich als `>`-Zeilen schreiben.
private func isMarkdownQuote(_ quote: ADFNode) -> Bool {
    (quote.content ?? []).allSatisfy { child in
        guard !hasBlockMarks(child) else { return false }
        switch child.type {
        case "paragraph", "codeBlock": return true
        case "bulletList", "orderedList", "taskList": return isMarkdownList(child)
        default: return false
        }
    }
}

private func isBlockType(_ type: String?) -> Bool {
    ["paragraph", "heading", "codeBlock", "bulletList", "orderedList", "taskList",
     "blockquote", "mediaSingle", "mediaGroup", "panel", "table", "expand", "rule"]
        .contains(type ?? "")
}

// MARK: Listen

/// Liste → Markdown-Zeilen. Unterlisten werden um die Breite des Markers
/// eingerückt, hardBreaks eines Punkts als eingerückte Fortsetzungszeilen
/// geschrieben. Nur für Listen, die `isMarkdownList` erfüllen.
private func listLines(_ list: ADFNode, indent: Int, siteBase: URL?,
                       kept: inout KeptADF) -> [String] {
    let pad = String(repeating: " ", count: indent)
    var out: [String] = []

    /// Text eines Punkts: erste Zeile mit Marker, Rest als Fortsetzung.
    func appendItem(marker: String, text: String) {
        let continuation = pad + String(repeating: " ", count: marker.count)
        for (index, line) in text.components(separatedBy: "\n").enumerated() {
            out.append(index == 0 ? pad + marker + line : continuation + paragraphLine(line))
        }
    }

    if list.type == "taskList" {
        for child in list.content ?? [] {
            if child.type == "taskList" {
                out += listLines(child, indent: indent + 2, siteBase: siteBase, kept: &kept)
            } else {
                let marker = child.attrs?.state == "DONE" ? "- [x] " : "- [ ] "
                appendItem(marker: marker,
                           text: inlineMarkdown(child.content ?? [], siteBase: siteBase, kept: &kept))
            }
        }
        return out
    }

    let ordered = list.type == "orderedList"
    let start = list.attrs?.order ?? 1
    for (index, item) in (list.content ?? []).enumerated() {
        let marker = ordered ? "\(start + index). " : "- "
        let children = item.content ?? []
        if let first = children.first {
            var text = inlineMarkdown(first.content ?? [], siteBase: siteBase, kept: &kept)
            // „[ ] …" als Text würde sonst zur Aufgabe.
            if text.range(of: "^\\[[ xX]\\]( |$)", options: .regularExpression) != nil {
                text = "\\" + text
            }
            appendItem(marker: marker, text: text)
        } else {
            out.append(pad + marker)
        }
        for nested in children.dropFirst() {
            out += listLines(nested, indent: indent + marker.count, siteBase: siteBase, kept: &kept)
        }
    }
    return out
}

// MARK: Tabellen

/// Tabelle → GFM-Tabelle, sofern Markdown sie verlustarm abbilden kann:
/// rechteckig, keine verbundenen oder eingefärbten Zellen, nur Absätze in
/// den Zellen, Kopfzellen höchstens in der ersten Zeile. Sonst nil — dann
/// bleibt der Original-Knoten erhalten. Spaltenbreiten gehen verloren.
///
/// Eine Tabelle ohne Kopfzeile bekommt eine leere Kopfzeile, die der Parser
/// wieder weglässt (siehe `parseTable`).
private func tableMarkdown(_ table: ADFNode, siteBase: URL?, kept: inout KeptADF) -> [String]? {
    guard table.attrs?.isNumberColumnEnabled != true else { return nil }
    let rows = table.content ?? []
    guard !rows.isEmpty, rows.allSatisfy({ $0.type == "tableRow" }) else { return nil }
    let grid = rows.map { $0.content ?? [] }
    let columns = grid[0].count
    guard columns > 0, grid.allSatisfy({ $0.count == columns }) else { return nil }

    for cell in grid.joined() {
        guard cell.type == "tableHeader" || cell.type == "tableCell",
              (cell.attrs?.colspan ?? 1) == 1, (cell.attrs?.rowspan ?? 1) == 1,
              cell.attrs?.background == nil,
              (cell.content ?? []).allSatisfy({ $0.type == "paragraph" && !hasBlockMarks($0) })
        else { return nil }
    }
    let hasHeader = grid[0].allSatisfy { $0.type == "tableHeader" }
    guard hasHeader || grid[0].allSatisfy({ $0.type == "tableCell" }),
          grid.dropFirst().joined().allSatisfy({ $0.type == "tableCell" }) else { return nil }

    func cellText(_ cell: ADFNode) -> String {
        (cell.content ?? [])
            .map { inlineMarkdown($0.content ?? [], siteBase: siteBase, kept: &kept) }
            .joined(separator: "\n")
            .replacingOccurrences(of: "|", with: "\\|")
            .replacingOccurrences(of: "\n", with: "<br>")
    }

    var texts: [[String]] = []
    for row in grid { texts.append(row.map { cellText($0) }) }
    if !hasHeader { texts.insert(Array(repeating: "", count: columns), at: 0) }

    // Spalten auf gleiche Breite auffüllen — im (monospaced) Editor lesbar.
    let widths = (0..<columns).map { column in
        max(3, texts.map { $0[column].count }.max() ?? 0)
    }
    func line(_ cells: [String]) -> String {
        let padded = cells.enumerated().map { column, text in
            text + String(repeating: " ", count: widths[column] - text.count)
        }
        return "| " + padded.joined(separator: " | ") + " |"
    }

    var out = [line(texts[0])]
    out.append("| " + widths.map { String(repeating: "-", count: $0) }.joined(separator: " | ") + " |")
    out += texts.dropFirst().map(line)
    return out
}

// MARK: - Inline

/// Marks, die Markdown abbildet; Text mit anderen (Farbe, Unterstreichung,
/// Hoch-/Tiefstellung, Kommentar-Anker) wird zur Pille.
private let markdownMarks: Set<String> = ["strong", "em", "code", "strike", "link"]

private func inlineMarkdown(_ nodes: [ADFNode], siteBase: URL?, kept: inout KeptADF) -> String {
    var out = ""
    for node in mergedTextRuns(nodes) {
        // „!" direkt vor einem Link oder einer Pille läse der Parser als
        // Bild-Syntax `![…](…)` — dann escapen.
        defer {
            if let range = out.range(of: "(?<!\\\\)!\\[[^\\]\n]*\\]\\([^)\n]*\\)$", options: .regularExpression) {
                out.replaceSubrange(range.lowerBound..<out.index(after: range.lowerBound), with: "\\!")
            }
        }
        switch node.type {
        case "text":
            if (node.marks ?? []).allSatisfy({ markdownMarks.contains($0.type ?? "") }) {
                out += markedText(node)
            } else {
                // Leerzeichen am Rand gehören zum Originalknoten — in der
                // Beschriftung behalten, sonst klebt die Pille am Nachbarwort.
                let raw = node.text ?? ""
                let lead = raw.prefix(while: { $0 == " " }), trail = raw.reversed().prefix(while: { $0 == " " })
                out += keepToken(node, kind: "text", label: raw, kept: &kept,
                                 padding: (String(lead), String(trail)))
            }
        case "mention":
            let name = (node.attrs?.text ?? "@?").trimmingCharacters(in: CharacterSet(charactersIn: "@"))
            if let id = node.attrs?.id {
                out += "@[\(name)](\(id))"
            } else {
                out += "@" + name
            }
        case "emoji":
            // Unicode-Emoji als Zeichen, eigene Emojis (nur Kurzname) als Pille.
            if let text = node.attrs?.text, !text.isEmpty, !text.hasPrefix(":") {
                out += text
            } else {
                out += keepToken(node, kind: "emoji", label: node.attrs?.shortName ?? "", kept: &kept)
            }
        case "hardBreak":
            out += "\n"
        case "inlineCard":
            // Genau der Browse-Link derselben Site → nackter Key (wird beim
            // Parsen wieder zu genau dieser Karte), alle anderen Karten —
            // auch mit Anker oder Parametern — bleiben Pillen.
            if let url = node.attrs?.url, let siteBase, let key = JiraKeyParser.key(from: url),
               url == siteBase.absoluteString + "/browse/" + key {
                out += key
            } else {
                out += keepToken(node, kind: "card", label: node.attrs?.url ?? "", kept: &kept)
            }
        case "status":
            out += keepToken(node, kind: "status", label: node.attrs?.text ?? "", kept: &kept)
        case "date":
            let label = node.rawAttrs?["timestamp"]?.stringValue.flatMap(AppTime.adfDateLabel) ?? ""
            out += keepToken(node, kind: "date", label: label, kept: &kept)
        case "mediaInline":
            out += keepToken(node, kind: "media", label: mediaNames(node).first ?? "", kept: &kept)
        default:
            out += keepToken(node, kind: "inline", label: excerpt(node), kept: &kept)
        }
    }
    return out
}

/// Fasst benachbarte Textknoten mit gleichen Marks zusammen — sonst entstünde
/// aus „**a**" + „**b**" ein kaputtes `**a****b**`.
private func mergedTextRuns(_ nodes: [ADFNode]) -> [ADFNode] {
    var result: [ADFNode] = []
    for node in nodes {
        if node.type == "text", let last = result.last, last.type == "text",
           markSignature(last) == markSignature(node) {
            result[result.count - 1] = ADFNode(type: "text",
                                               text: (last.text ?? "") + (node.text ?? ""),
                                               content: nil, marks: last.marks, attrs: last.attrs)
        } else {
            result.append(node)
        }
    }
    return result
}

private func markSignature(_ node: ADFNode) -> String {
    (node.marks ?? [])
        .map { ($0.type ?? "") + ($0.attrs?.href ?? $0.attrs?.url ?? "") }
        .sorted()
        .joined(separator: "|")
}

private func markedText(_ node: ADFNode) -> String {
    let original = node.text ?? ""
    var isBold = false, isItalic = false, isCode = false, isStrike = false
    var linkHref: String?
    for mark in node.marks ?? [] {
        switch mark.type {
        case "strong": isBold = true
        case "em": isItalic = true
        case "code": isCode = true
        case "strike": isStrike = true
        case "link": linkHref = mark.attrs?.href ?? mark.attrs?.url
        default: break
        }
    }

    if isCode {
        let code = codeSpan(original)
        return linkHref.map { "[\(code)](\($0))" } ?? code
    }
    // Nackte URL bleibt nackt (und unescaped) — außer Browse-Links, die der
    // Parser sonst zur Ticket-Karte machen würde.
    if let linkHref, linkHref == original, !isBold, !isItalic, !isStrike,
       !linkHref.contains("/browse/") {
        // Satzzeichen am Ende schnitte der Parser ab — dann als <URL>.
        if let last = linkHref.last, ".,;:!?*_~'\")".contains(last) { return "<\(linkHref)>" }
        return linkHref
    }
    let raw = guardAutoLinks(original)

    // Leerzeichen an den Rändern gehören vor/hinter die Marker — „**fett **"
    // wäre kein gültiges Markdown mehr. Auch geschützte Leerzeichen, die
    // Jiras Editor gern neben Links setzt, bleiben erhalten.
    let isEdgeSpace: (Character) -> Bool = { $0.isWhitespace && !$0.isNewline }
    let leading = String(raw.prefix(while: isEdgeSpace))
    let trailing = String(raw.reversed().prefix(while: isEdgeSpace).reversed())
    let core = String(raw.dropFirst(leading.count).dropLast(trailing.count))
    guard !core.isEmpty else { return raw }

    var text = escapeInline(core, inLinkLabel: linkHref != nil)
    if isBold && isItalic { text = "***\(text)***" }
    else if isBold { text = "**\(text)**" }
    else if isItalic { text = "*\(text)*" }
    if isStrike { text = "~~\(text)~~" }
    if let linkHref { text = "[\(text)](\(linkHref))" }
    return leading + text + trailing
}

/// Inline-Code mit so vielen Backticks, dass enthaltene Backticks nicht stören.
private func codeSpan(_ code: String) -> String {
    var longest = 0, current = 0
    for ch in code {
        current = ch == "`" ? current + 1 : 0
        longest = max(longest, current)
    }
    let fence = String(repeating: "`", count: longest + 1)
    let padded = code.hasPrefix("`") || code.hasSuffix("`") ? " \(code) " : code
    return fence + padded + fence
}

private let escapablePunctuation = Set("\\`*_{}[]()<>#+-.!|~")

/// Escaped Zeichen, die der Parser sonst als Formatierung lesen würde.
/// `_` nur an Wortgrenzen (snake_case bleibt lesbar), `~` nur doppelt,
/// `[` nur, wenn sonst ein Link entstünde (in Link-Texten `[` und `]` immer).
private func escapeInline(_ text: String, inLinkLabel: Bool = false) -> String {
    let chars = Array(text)
    let escapeBrackets = inLinkLabel || text.contains("](")
    var out = ""
    for (i, ch) in chars.enumerated() {
        let prev: Character? = i > 0 ? chars[i - 1] : nil
        let next: Character? = i + 1 < chars.count ? chars[i + 1] : nil
        let isWord: (Character?) -> Bool = { $0.map { $0.isLetter || $0.isNumber } ?? false }
        switch ch {
        case "\\":
            // Am Ende auch: dahinter kann ein Link oder eine Pille folgen.
            if next == nil || escapablePunctuation.contains(next!) { out += "\\" }
        case "*", "`":
            out += "\\"
        case "_":
            if !(isWord(prev) && isWord(next)) { out += "\\" }
        case "~":
            if prev == "~" || next == "~" { out += "\\" }
        case "[":
            if escapeBrackets { out += "\\" }
        case "]":
            if inLinkLabel { out += "\\" }
        default:
            break
        }
        out.append(ch)
    }
    return out
}

/// Zeile eines Absatzes: Block-Syntax am Anfang escapen, Leerzeilen mit dem
/// Word Joiner festhalten (sonst trennten sie den Absatz).
private func paragraphLine(_ line: String) -> String {
    line.trimmingCharacters(in: .whitespaces).isEmpty ? String(plainTextGuard) : escapeLineStart(line)
}

private let blockStartRegex = try! NSRegularExpression(
    pattern: "^(?:#{1,6}(?: |$)|>|[-+*] |[-*_]{3,}|```|~~~|[0-9]{1,9}[.)] )")

/// Escaped den Zeilenanfang, wenn der Text sonst als Block-Syntax gelesen
/// würde („# nicht Überschrift", „1. nicht Liste", „- nicht Punkt").
private func escapeLineStart(_ line: String) -> String {
    let range = NSRange(line.startIndex..., in: line)
    guard blockStartRegex.firstMatch(in: line, range: range) != nil else { return line }
    if let first = line.first, first.isNumber,
       let marker = line.firstIndex(where: { $0 == "." || $0 == ")" }) {
        return String(line[..<marker]) + "\\" + String(line[marker...])
    }
    return "\\" + line
}

// MARK: - Helpers

extension ADFNode {
    /// Knoten als JSON-Dictionary (für Request-Bodies / Erhalt beim Editieren).
    func jsonDictionary() -> [String: Any]? {
        guard let data = try? JSONEncoder().encode(self) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }
}
