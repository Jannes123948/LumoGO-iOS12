import Foundation

/** Blätter, die der Hauptbildschirm öffnen kann (auch per Deep Link/Kurzbefehl). */
enum ActiveSheet: String, Identifiable {
    case settings, favorites, nearby, trips, offline, alongRoute, weather, parking, arrivalPlanner, markers, music, traffic, osm
    var id: String { rawValue }
}
