import SwiftUI

/// SwiftUI-seitige ADF-Darstellung: erzeugt eine `AttributedString` mit
/// Formatierung, Mentions und klickbaren Links. Bewusst von den Foundation-DTOs
/// getrennt (braucht den SwiftUI-Attribut-Scope).
extension ADFNode {
    func attributedText() -> AttributedString {
        var result = AttributedString()
        build(into: &result)
        // Durch die Absatz-Logik entstandene Trailing-Newlines entfernen.
        while let last = result.characters.last, last == "\n" {
            let lastIndex = result.index(result.endIndex, offsetByCharacters: -1)
            result.removeSubrange(lastIndex..<result.endIndex)
        }
        return result
    }

    private func build(into result: inout AttributedString) {
        var skipContent = false
        switch type {
        case "text":
            if let text {
                result += styledText(text)
            }
        case "mention":
            var piece = AttributedString(attrs?.text ?? "")
            piece.foregroundColor = .accentColor
            piece.inlinePresentationIntent = .stronglyEmphasized
            result += piece
        case "emoji":
            result += AttributedString(attrs?.text ?? attrs?.shortName ?? "")
        case "hardBreak":
            result += AttributedString("\n")
        case "codeBlock":
            let code = content?.map { $0.plainText() }.joined(separator: "\n") ?? ""
            var piece = AttributedString(code)
            piece.inlinePresentationIntent = .code
            result += piece
            result += AttributedString("\n")
            skipContent = true
        case "tableRow":
            // Kompakt: eine Zeile pro Tabellenzeile, Zellen mit │ getrennt.
            for (index, cell) in (content ?? []).enumerated() {
                if index > 0 {
                    var separator = AttributedString("  │  ")
                    separator.foregroundColor = .secondary
                    result += separator
                }
                var cellText = AttributedString()
                cell.build(into: &cellText)
                while cellText.characters.last == "\n" {
                    let lastIndex = cellText.index(cellText.endIndex, offsetByCharacters: -1)
                    cellText.removeSubrange(lastIndex..<cellText.endIndex)
                }
                if cell.type == "tableHeader" {
                    cellText.inlinePresentationIntent = .stronglyEmphasized
                }
                result += cellText
            }
            result += AttributedString("\n")
            skipContent = true
        case "taskItem":
            result += AttributedString(attrs?.state == "DONE" ? "☑ " : "☐ ")
        default:
            break
        }
        if !skipContent {
            content?.forEach { $0.build(into: &result) }
        }
        if type == "paragraph" || type == "taskItem" {
            result += AttributedString("\n")
        }
    }

    /// Bold/kursiv/Code als Präsentations-Intent statt fester Schrift: so
    /// erben sie die Schriftgröße der Umgebung (`.subheadline` in den
    /// Sprechblasen) — wie die AppKit-Variante `ADFAttributedBuilder`.
    private func styledText(_ text: String) -> AttributedString {
        var piece = AttributedString(text)
        var intent: InlinePresentationIntent = []
        for mark in marks ?? [] {
            switch mark.type {
            case "strong":
                intent.insert(.stronglyEmphasized)
            case "em":
                intent.insert(.emphasized)
            case "code":
                intent.insert(.code)
            case "strike":
                piece.strikethroughStyle = .single
            case "link":
                if let href = mark.attrs?.href ?? mark.attrs?.url, let url = URL(string: href) {
                    piece.link = url
                    piece.foregroundColor = .accentColor
                    piece.underlineStyle = .single
                }
            default:
                break
            }
        }
        if !intent.isEmpty { piece.inlinePresentationIntent = intent }
        return piece
    }
}

/// Dekodiert gespeichertes Roh-ADF (JSON).
func decodeADF(_ json: String?) -> ADFNode? {
    guard let json, let data = json.data(using: .utf8) else { return nil }
    return try? JSONDecoder().decode(ADFNode.self, from: data)
}

/// Dekodiert gespeichertes Roh-ADF (JSON) zu einer `AttributedString`.
func renderADF(_ json: String?) -> AttributedString? {
    guard let node = decodeADF(json) else { return nil }
    let text = node.attributedText()
    return text.characters.isEmpty ? nil : text
}
