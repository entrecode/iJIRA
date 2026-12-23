import Foundation

extension ADFNode {
    /// Ohne sichtbaren Inhalt (z. B. nur leere Absätze).
    var isBlank: Bool {
        if let text { return text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        if let content, !content.isEmpty { return content.allSatisfy(\.isBlank) }
        // Blätter ohne Text: Medien, Karten, Mentions … sind sichtbar.
        return ["doc", "paragraph", "heading", "hardBreak"].contains(type)
    }
}

/// Dekodiert gespeichertes Roh-ADF (JSON).
func decodeADF(_ json: String?) -> ADFNode? {
    guard let json, let data = json.data(using: .utf8) else { return nil }
    return try? JSONDecoder().decode(ADFNode.self, from: data)
}
