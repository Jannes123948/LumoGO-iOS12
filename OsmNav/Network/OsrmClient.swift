import Foundation

/**
 * Ruft den öffentlichen OSRM-Demo-Server auf (Auto) bzw. die FOSSGIS-Instanzen (Fahrrad/Fuß).
 * Unauthentifiziert, rate-limited, ohne SLA — nur zum Testen geeignet.
 */
enum OsrmClient {

    private static let session = HTTP.session(requestTimeout: 15)

    /**
     * Die OSRM-Server (FOSSGIS) nehmen nur noch TLS 1.3 an; iOS vor 14 kann nur TLS 1.2 — dort scheiterte
     * schon der Verbindungsaufbau (keine Route, kein Einrasten, kein Straßenname). Deshalb dort
     * unverschlüsselt (Ausnahme `NSAppTransportSecurity` in OsmNav-Info.plist); übertragen werden nur Koordinaten.
     */
    private static let scheme: String = supportsTls13 ? "https" : "http"

    /** TLS 1.3 gibt es erst ab iOS 14 — davor sind die FOSSGIS-Server (OSRM, Valhalla) per https nicht erreichbar. */
    static var supportsTls13: Bool {
        if #available(iOS 14.0, *) { return true }
        return false
    }

    private static func baseUrl(_ profile: RoutingProfile) -> String {
        switch profile {
        case .car: return scheme + "://router.project-osrm.org/route/v1/driving/"
        case .bike: return scheme + "://routing.openstreetmap.de/routed-bike/route/v1/bike/"
        case .foot: return scheme + "://routing.openstreetmap.de/routed-foot/route/v1/foot/"
        }
    }

    /**
     * [points] enthält Start, optionale Zwischenziele und das Endziel. [alternatives] wirkt bei
     * OSRM nur bei genau zwei Punkten (Start + Ziel ohne Zwischenstopps).
     */
    static func getRoutes(_ points: [LatLon], alternatives: Bool, profile: RoutingProfile,
                          startBearing: Double? = nil, keepStraightAtVias: Bool = false) throws -> [OsrmRoute] {
        // Mit Fahrtrichtung: die Route beginnt in Fahrtrichtung (keine Kehrtwende am Start). Findet OSRM
        // so nichts (Sackgasse, GPS-Kurs falsch), noch einmal ohne Vorgabe.
        if let startBearing {
            if let routes = try? request(points, alternatives: alternatives, profile: profile, startBearing: startBearing,
                                         keepStraightAtVias: keepStraightAtVias), !routes.isEmpty {
                return routes
            }
            if Job.isCancelled { throw CancellationError() }
        }
        return try request(points, alternatives: alternatives, profile: profile, startBearing: nil, keepStraightAtVias: keepStraightAtVias)
    }

    private static func request(_ points: [LatLon], alternatives: Bool, profile: RoutingProfile,
                                startBearing: Double?, keepStraightAtVias: Bool) throws -> [OsrmRoute] {
        let coordinates = points.map { "\($0.longitude),\($0.latitude)" }.joined(separator: ";")
        var query = [
            ("overview", "full"),
            ("geometries", "geojson"),
            ("steps", "true"),
            ("alternatives", alternatives ? "true" : "false")
        ]
        // OSM-Knoten der Route → Tempolimits (SpeedLimitMap); `maxspeed` kennt der Demo-Server nicht.
        if profile == .car { query.append(("annotations", "nodes")) }
        if let startBearing, points.count >= 2 {
            // „Richtung,Spielraum“ nur für den Startpunkt, für die übrigen Punkte leer.
            let first = "\(Int(startBearing.rounded()) % 360),70"
            query.append(("bearings", ([first] + Array(repeating: "", count: points.count - 1)).joined(separator: ";")))
        }
        if keepStraightAtVias, points.count > 2 { query.append(("continue_straight", "true")) }
        let url = HTTP.url(baseUrl(profile) + coordinates, query)
        let data = try HTTP.data(session, for: URLRequest(url: url))
        let response: RouteResponse
        do {
            response = try JSONDecoder().decode(RouteResponse.self, from: data)
        } catch {
            throw AppError.parse
        }
        guard response.code == "Ok", let routes = response.routes else {
            throw AppError.server(response.code)
        }
        return routes.map { $0.toModel() }
    }

    /** OSRMs `nearest`-Dienst: nächstgelegener Punkt auf dem Straßennetz ("Snap to road"). */
    static func getNearestRoadPoint(_ point: LatLon) throws -> LatLon {
        try getNearestRoad(point).point
    }

    /** Wie [getNearestRoadPoint], dazu der Straßenname (leer = unbenannt). */
    static func getNearestRoad(_ point: LatLon) throws -> (point: LatLon, name: String) {
        let url = HTTP.url(scheme + "://router.project-osrm.org/nearest/v1/driving/\(point.longitude),\(point.latitude)", [("number", "1")])
        let data = try HTTP.data(session, for: URLRequest(url: url))
        guard let response = try? JSONDecoder().decode(NearestResponse.self, from: data) else { throw AppError.parse }
        guard response.code == "Ok", let waypoint = response.waypoints?.first, waypoint.location.count == 2 else {
            throw AppError.server(response.code)
        }
        return (LatLon(waypoint.location[1], waypoint.location[0]), waypoint.name ?? "")
    }

    // MARK: - DTOs

    private struct NearestResponse: Decodable {
        let code: String
        let waypoints: [NearestWaypoint]?
    }

    private struct NearestWaypoint: Decodable {
        let location: [Double]
        let name: String?
    }

    private struct RouteResponse: Decodable {
        let code: String
        let routes: [RouteDTO]?
    }

    private struct RouteDTO: Decodable {
        let geometry: GeometryDTO
        let legs: [LegDTO]
        let distance: Double
        let duration: Double

        func toModel() -> OsrmRoute {
            OsrmRoute(
                geometry: geometry.coordinates.map { LatLon($0[1], $0[0]) },
                legs: legs.map { OsrmLeg(steps: $0.steps.map { $0.toModel() }) },
                distance: distance,
                duration: duration,
                nodeLegs: legs.map { $0.annotation?.nodes ?? [] }
            )
        }
    }

    private struct GeometryDTO: Decodable {
        let coordinates: [[Double]]
    }

    private struct LegDTO: Decodable {
        let steps: [StepDTO]
        let annotation: AnnotationDTO?
    }

    private struct AnnotationDTO: Decodable {
        let nodes: [Int64]?
    }

    private struct StepDTO: Decodable {
        let maneuver: ManeuverDTO
        let name: String?
        let distance: Double
        let duration: Double
        let destinations: String?
        let exits: String?
        let ref: String?
        let intersections: [IntersectionDTO]?

        func toModel() -> OsrmStep {
            // Fahrstreifen liegen in der ersten `intersections`-Eintragung des Schritts — das ist
            // per Spezifikation der Manöverpunkt dieses Schritts selbst.
            let lanes = intersections?.first?.lanes?.map { OsrmLane(indications: $0.indications, valid: $0.valid ?? false) }
            return OsrmStep(
                maneuver: OsrmManeuver(
                    type: maneuver.type,
                    modifier: maneuver.modifier,
                    exit: maneuver.exit,
                    location: LatLon(maneuver.location[1], maneuver.location[0])
                ),
                name: name ?? "",
                distance: distance,
                duration: duration,
                destinations: destinations,
                exits: exits,
                lanes: lanes,
                ref: ref
            )
        }
    }

    private struct ManeuverDTO: Decodable {
        let type: String
        let modifier: String?
        let exit: Int?
        let location: [Double]
    }

    private struct IntersectionDTO: Decodable {
        let lanes: [LaneDTO]?
    }

    private struct LaneDTO: Decodable {
        let indications: [String]
        let valid: Bool?
    }
}
