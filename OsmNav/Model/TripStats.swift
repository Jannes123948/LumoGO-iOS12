import Foundation

/** Auswertung (ohne UI, per macOS-Test prüfbar). */
struct TripStats {
    enum Period: String, CaseIterable, Identifiable {
        case weeks, months
        var id: String { rawValue }
        var label: String { self == .weeks ? L("Wochen") : L("Monate") }
        var component: Calendar.Component { self == .weeks ? .weekOfYear : .month }
        var count: Int { self == .weeks ? 8 : 12 }
    }

    enum Metric: String, CaseIterable, Identifiable {
        case km, trips, cost, speed
        var id: String { rawValue }
        var label: String {
            switch self {
            case .km: return L("Kilometer")
            case .trips: return L("Fahrten")
            case .cost: return L("Kosten")
            case .speed: return L("Ø Tempo")
            }
        }
        var unitNote: String {
            switch self {
            case .km: return L("Gefahrene Kilometer")
            case .trips: return L("Anzahl Fahrten")
            case .cost: return L("Geschätzte Spritkosten in Euro")
            case .speed: return L("Durchschnittsgeschwindigkeit in km/h")
            }
        }
    }

    struct Bucket: Identifiable {
        let start: Date
        let km: Double
        let count: Int
        let cost: Double
        let averageKmh: Double
        var id: Date { start }

        func value(_ metric: Metric) -> Double {
            switch metric {
            case .km: return km
            case .trips: return Double(count)
            case .cost: return cost
            case .speed: return averageKmh
            }
        }
    }

    let count: Int
    let totalMeters: Double
    let totalSeconds: Double
    private let trips: [Trip]
    private let now: Date
    private let calendar: Calendar
    let averageMeters: Double
    let averageSeconds: Double
    /** Ø aller Fahrten mit gemessenem Tempo; nil = keine Messung. */
    let averageKmh: Double?
    let longest: Trip?
    let fastest: Trip?
    let topDestinations: [(name: String, count: Int)]
    /** Summe der geschätzten Spritkosten (Euro). */
    let fuelCost: Double

    init(trips: [Trip], now: Date = Date(), calendar: Calendar = .current) {
        count = trips.count
        totalMeters = trips.reduce(0) { $0 + ($1.drivenMeters ?? $1.distanceMeters) }
        totalSeconds = trips.reduce(0) { $0 + $1.durationSeconds }
        fuelCost = trips.reduce(0) { $0 + ($1.fuelCost ?? 0) }
        longest = trips.max { ($0.drivenMeters ?? $0.distanceMeters) < ($1.drivenMeters ?? $1.distanceMeters) }
        fastest = trips.filter { $0.maxKmh != nil }.max { ($0.maxKmh ?? 0) < ($1.maxKmh ?? 0) }

        self.trips = trips
        self.now = now
        var cal = calendar
        cal.firstWeekday = 2 // Montag als Wochenbeginn
        self.calendar = cal
        averageMeters = trips.isEmpty ? 0 : totalMeters / Double(trips.count)
        averageSeconds = trips.isEmpty ? 0 : totalSeconds / Double(trips.count)
        let speeds = trips.compactMap(\.averageKmh)
        averageKmh = speeds.isEmpty ? nil : speeds.reduce(0, +) / Double(speeds.count)

        // Ziele nach dem ersten Teil des Namens zählen („Zuhause“, „Hauptstraße 3“).
        var counts: [String: Int] = [:]
        for trip in trips {
            let name = trip.destinationName.components(separatedBy: ",").first?.trimmingCharacters(in: .whitespaces) ?? trip.destinationName
            counts[name, default: 0] += 1
        }
        topDestinations = counts.filter { $0.value > 1 }.sorted { $0.value > $1.value || ($0.value == $1.value && $0.key < $1.key) }
            .prefix(3).map { ($0.key, $0.value) }
    }

    /** Die letzten Wochen bzw. Monate (auch leere), älteste zuerst. */
    func buckets(_ period: Period) -> [Bucket] {
        let component = period.component
        guard let current = calendar.dateInterval(of: component, for: now)?.start else { return [] }
        return (0..<period.count).reversed().compactMap { offset -> Bucket? in
            guard let start = calendar.date(byAdding: component, value: -offset, to: current),
                  let end = calendar.date(byAdding: component, value: 1, to: start) else { return nil }
            let inside = trips.filter { $0.timestamp >= start && $0.timestamp < end }
            let meters = inside.reduce(0) { $0 + ($1.drivenMeters ?? $1.distanceMeters) }
            let speeds = inside.compactMap(\.averageKmh)
            return Bucket(start: start, km: meters / 1000, count: inside.count,
                          cost: inside.reduce(0) { $0 + ($1.fuelCost ?? 0) },
                          averageKmh: speeds.isEmpty ? 0 : speeds.reduce(0, +) / Double(speeds.count))
        }
    }

    /** CSV mit Semikolon und Komma-Dezimalen (öffnet in deutschem Excel/Numbers direkt richtig). */
    static func csv(_ trips: [Trip]) -> String {
        let date = DateFormatter()
        date.dateFormat = "dd.MM.yyyy HH:mm"
        func number(_ value: Double?, _ digits: Int = 1) -> String {
            guard let value = value else { return "" }
            return String(format: "%.\(digits)f", value).replacingOccurrences(of: ".", with: ",")
        }
        func field(_ text: String) -> String { "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        var lines = [L("Datum;Ziel;Geplant (km);Gefahren (km);Dauer (min);Ø (km/h);Max (km/h)")]
        for trip in trips.sorted(by: { $0.timestamp < $1.timestamp }) {
            lines.append([
                date.string(from: trip.timestamp),
                field(trip.destinationName),
                number(trip.distanceMeters / 1000),
                number(trip.drivenMeters.map { $0 / 1000 }),
                number(trip.durationSeconds / 60, 0),
                number(trip.averageKmh, 0),
                number(trip.maxKmh, 0)
            ].joined(separator: ";"))
        }
        return lines.joined(separator: "\r\n") + "\r\n"
    }

    /** UTF-8 mit BOM — sonst zeigt Excel Umlaute falsch. */
    static func writeCSV(_ trips: [Trip]) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("LumoGo_Fahrtenbuch.csv")
        try (Data([0xEF, 0xBB, 0xBF]) + Data(csv(trips).utf8)).write(to: url, options: .atomic)
        return url
    }
}
