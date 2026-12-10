import Foundation

// Ersatz für APIs, die es erst ab iOS 13–16 gibt (App UND Teilen-Erweiterung).

/** Wie `Swift.Identifiable` (erst ab iOS 13) — verdeckt den Standard-Typ innerhalb des Moduls. */
protocol Identifiable {
    associatedtype ID: Hashable
    var id: ID { get }
}

/** Übersetzung aus dem String-Katalog (Ersatz für `String(localized:)`, gleiche Schlüssel). */
func L(_ key: String) -> String {
    NSLocalizedString(key, comment: "")
}

/** Übersetzung mit Platzhaltern (`%@`, `%lld`) — wie `String(localized: "… \(wert) …")`. */
func L(_ key: String, _ arguments: CVarArg...) -> String {
    String(format: NSLocalizedString(key, comment: ""), locale: Locale.current, arguments: arguments)
}

/** Ersatz für `Date.formatted(…)` und `Int.formatted()`. */
enum Fmt {
    private static func formatter(_ configure: (DateFormatter) -> Void) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        configure(formatter)
        return formatter
    }

    private static let timeFormatter = formatter { $0.dateStyle = .none; $0.timeStyle = .short }
    private static let abbreviatedDate = formatter { $0.setLocalizedDateFormatFromTemplate("yMMMd") }
    private static let abbreviatedDateTime = formatter { $0.setLocalizedDateFormatFromTemplate("yMMMdjmm") }
    private static let numericDateFormatter = formatter { $0.setLocalizedDateFormatFromTemplate("yMd") }
    private static let completeFormatter = formatter { $0.dateStyle = .full; $0.timeStyle = .short }
    private static let numberFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale.current
        return formatter
    }()

    /** `.formatted(date: .omitted, time: .shortened)` */
    static func time(_ date: Date) -> String { timeFormatter.string(from: date) }
    /** `.formatted(date: .abbreviated, time: .omitted)` */
    static func date(_ date: Date) -> String { abbreviatedDate.string(from: date) }
    /** `.formatted(date: .abbreviated, time: .shortened)` */
    static func dateTime(_ date: Date) -> String { abbreviatedDateTime.string(from: date) }
    /** `.formatted(date: .numeric, time: .omitted)` */
    static func numericDate(_ date: Date) -> String { numericDateFormatter.string(from: date) }
    /** `.formatted(date: .complete, time: .shortened)` */
    static func completeDateTime(_ date: Date) -> String { completeFormatter.string(from: date) }
    /** Heute nur Uhrzeit, sonst Datum + Uhrzeit (häufiges Muster der App). */
    static func smart(_ date: Date) -> String {
        Calendar.current.isDateInToday(date) ? time(date) : dateTime(date)
    }
    /** `Fmt.number(Int)` — mit Tausenderpunkten. */
    static func number(_ value: Int) -> String {
        numberFormatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }
}
