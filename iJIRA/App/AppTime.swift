import Foundation

/// Die eine Stelle für Zeitzone, Kalender und Datumsformate der App.
///
/// Kalendertage und Uhrzeiten zählen in der Zeitzone des Macs
/// (Systemeinstellungen → Allgemein → Datum & Uhrzeit), nicht in einer fest
/// eingebauten. Beide Werte sind „autoupdating": Stellt jemand unterwegs die
/// Zeitzone um, folgen auch schon gebaute Formatter ohne Neustart.
///
/// Sichtbare Datumsangaben folgen außerdem Sprache und Region der App
/// (`Locale.autoupdatingCurrent`); maschinenlesbare Werte (ISO-Tage für
/// Harvest) nutzen `en_US_POSIX`, damit keine Region sie umformatiert.
enum AppTime {
    static var timeZone: TimeZone { .autoupdatingCurrent }
    static var locale: Locale { .autoupdatingCurrent }

    /// Gregorianischer Kalender in der App-Zeitzone — für Tagesgrenzen.
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        calendar.locale = locale
        return calendar
    }

    /// Kalendertag als ISO-Datum (`2026-12-04`), z. B. Harvests `spent_date`.
    static func isoDay(_ date: Date) -> String {
        isoDayFormatter.string(from: date)
    }

    /// Formatter für sichtbare Datumsangaben in Zeitzone und Sprache der App.
    /// `template` ist ein Skeleton wie `"ddMM"`; die Region bestimmt
    /// Reihenfolge und Trennzeichen (de: „22.07.“, en-US: „07/22“).
    static func displayFormatter(template: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter
    }

    /// Formatter mit `dateStyle`/`timeStyle` in Zeitzone und Sprache der App.
    static func displayFormatter(date: DateFormatter.Style,
                                 time: DateFormatter.Style) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.dateStyle = date
        formatter.timeStyle = time
        return formatter
    }

    /// Datumsknoten aus Jira-Texten (ADF `date`) speichern einen Kalendertag
    /// als Mitternacht UTC in Millisekunden. Angezeigt wird genau dieser Tag —
    /// in der Systemzeitzone wäre es westlich von UTC der Vortag.
    static func adfDateLabel(millis: String) -> String? {
        guard let value = Double(millis) else { return nil }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: Date(timeIntervalSince1970: value / 1000))
    }

    private static let isoDayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}
