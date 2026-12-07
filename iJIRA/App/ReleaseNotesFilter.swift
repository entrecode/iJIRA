import AppKit

/// Kürzt die Release-Notes im Sparkle-Update-Dialog auf das, was seit der
/// installierten Version neu ist.
///
/// Sparkle zeigt im Dialog nur die Notes des angebotenen appcast-Eintrags.
/// `scripts/appcast-notes.sh` bettet dort deshalb die Notes aller Versionen
/// ein, neueste zuerst, jede unter der Überschrift „iJIRA X.Y.Z". Hier wird
/// ab der ersten Überschrift abgeschnitten, deren Version schon installiert
/// ist: Von 1.6.0 aus sieht man 1.6.1, von 1.4.0 aus 1.6.1, 1.6.0 und 1.5.0.
///
/// Sparkle reicht den Text bereits gesetzt herein. Jeder Markdown-Block,
/// also auch jede Überschrift, ist darin eine eigene Zeile (siehe
/// `formatMarkdownAttributedString` in Sparkles `SUTextViewReleaseNotesView.m`).
enum ReleaseNotesFilter {
    /// `nil` heißt: unverändert anzeigen — keine Versionsüberschriften (alter
    /// appcast), unlesbare Version oder nichts abzuschneiden.
    static func notes(_ notes: NSAttributedString, newerThan installed: String) -> NSAttributedString? {
        guard let installedVersion = version(installed) else { return nil }
        let text = notes.string as NSString
        var cut: Int?
        text.enumerateSubstrings(in: NSRange(location: 0, length: text.length),
                                 options: .byLines) { line, range, _, stop in
            guard let line, let heading = headingVersion(line),
                  !installedVersion.lexicographicallyPrecedes(heading) else { return }
            cut = range.location
            stop.pointee = true
        }
        // Schon die erste Überschrift ist installiert (etwa ein Neubau mit
        // gleicher Versionsnummer): lieber alles zeigen als nichts.
        guard let cut, cut > 0 else { return nil }
        var end = cut
        while end > 0, isWhitespace(text.character(at: end - 1)) { end -= 1 }
        guard end > 0 else { return nil }
        return notes.attributedSubstring(from: NSRange(location: 0, length: end))
    }

    /// „iJIRA 1.6.1" → [1, 6, 1]; andere Zeilen → nil.
    static func headingVersion(_ line: String) -> [Int]? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("iJIRA ") else { return nil }
        return version(String(trimmed.dropFirst("iJIRA ".count)))
    }

    /// „1.6" und „1.6.0" sind gleich; alles außer Ziffern und Punkten → nil.
    static func version(_ string: String) -> [Int]? {
        let parts = string.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...3).contains(parts.count) else { return nil }
        let numbers = parts.compactMap { Int($0) }
        guard numbers.count == parts.count else { return nil }
        return numbers + Array(repeating: 0, count: 3 - numbers.count)
    }

    private static func isWhitespace(_ unit: unichar) -> Bool {
        guard let scalar = Unicode.Scalar(unit) else { return false }
        return CharacterSet.whitespacesAndNewlines.contains(scalar)
    }
}
