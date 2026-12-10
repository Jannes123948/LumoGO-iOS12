import Foundation

/** Infos zu einem angetippten Ort (aus den OSM-Tags), angezeigt im Detail-Blatt. */
struct PoiDetails {
    let name: String
    let point: LatLon
    let category: String?
    let address: String?
    let openingHoursRaw: String?
    let phone: String?
    let website: URL?

    var openingHours: OpeningHours? { openingHoursRaw.flatMap(OpeningHours.parse) }

    init(name: String, point: LatLon, tags: [String: String]) {
        func tag(_ key: String) -> String? {
            guard let v = tags[key]?.trimmingCharacters(in: .whitespaces), !v.isEmpty else { return nil }
            return v
        }
        self.name = name
        self.point = point
        category = PoiCategoryNames.label(tags)
        let street = tag("addr:street").map { s in tag("addr:housenumber").map { "\(s) \($0)" } ?? s }
        let city = tag("addr:city") ?? tag("addr:town") ?? tag("addr:village") ?? tag("addr:suburb")
        let place = [tag("addr:postcode"), city].compactMap { $0 }.joined(separator: " ")
        let joined = [street, place.isEmpty ? nil : place].compactMap { $0 }.joined(separator: ", ")
        address = joined.isEmpty ? nil : joined
        openingHoursRaw = tag("opening_hours")
        // Mehrere Nummern sind per ";" getrennt — die erste reicht zum Anrufen.
        phone = (tag("phone") ?? tag("contact:phone"))?.split(separator: ";").first.map { $0.trimmingCharacters(in: .whitespaces) }
        website = (tag("website") ?? tag("contact:website") ?? tag("url")).flatMap { raw in
            URL(string: raw.hasPrefix("http") ? raw : "https://\(raw)")
        }
    }
}

/**
 * Lädt die OSM-Tags eines angetippten Orts per Overpass: entweder per Name rund um die
 * Antippstelle (Vektorkarte liefert den Namen des POI-Symbols mit) oder — Rasterkarte/dunkler
 * Stil ohne POI-Symbole — den nächstgelegenen benannten Ort im Umkreis.
 */
enum PoiDetailsClient {

    private static let timeoutSeconds = 20.0
    private static let poiKeys = "amenity|shop|tourism|leisure|healthcare|office|craft|historic|railway|public_transport|aeroway"

    /** Sucht den Ort mit genau diesem Namen nahe [near]; nil, wenn Overpass nichts findet. */
    static func fetch(name: String, near: LatLon) throws -> PoiDetails? {
        let escaped = name.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        let around = "around:80,\(near.latitude),\(near.longitude)"
        return try query("nwr[\"name\"=\"\(escaped)\"](\(around));", near: near)
    }

    /** Nächster benannter POI im Umkreis von [radiusMeters] um [near]. */
    static func fetchNearest(_ near: LatLon, radiusMeters: Int) throws -> PoiDetails? {
        let around = "around:\(radiusMeters),\(near.latitude),\(near.longitude)"
        return try query("nwr[\"name\"][~\"^(\(poiKeys))$\"~\".\"](\(around));", near: near)
    }

    private static func query(_ statement: String, near: LatLon) throws -> PoiDetails? {
        let q = "[out:json][timeout:12];\n\(statement)\nout tags center 20;"
        let result: Result<Data, Error>? = withTimeout(seconds: timeoutSeconds) {
            do { return .success(try OverpassClient.rawQuery(q, retryCount: 2)) } catch { return .failure(error) }
        }
        guard let result else { throw AppError.server(L("Zeitüberschreitung")) }
        let data = try result.get()

        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let elements = root["elements"] as? [[String: Any]] else { throw AppError.parse }
        let candidates: [PoiDetails] = elements.compactMap { el in
            guard let tags = el["tags"] as? [String: String], let name = tags["name"] else { return nil }
            let lat = (el["lat"] as? Double) ?? ((el["center"] as? [String: Any])?["lat"] as? Double)
            let lon = (el["lon"] as? Double) ?? ((el["center"] as? [String: Any])?["lon"] as? Double)
            guard let lat, let lon else { return nil }
            return PoiDetails(name: name, point: LatLon(lat, lon), tags: tags)
        }
        // Nächster Treffer; bei Gleichstand der mit mehr Infos (Gebäude-Umriss vs. Eingangs-Knoten).
        return candidates.min { a, b in
            let da = GeoUtils.distanceMeters(near, a.point) - (a.openingHoursRaw != nil ? 15 : 0)
            let db = GeoUtils.distanceMeters(near, b.point) - (b.openingHoursRaw != nil ? 15 : 0)
            return da < db
        }
    }
}

/** Deutsche Bezeichnungen für häufige OSM-Kategorien; sonst der Rohwert lesbar gemacht. */
enum PoiCategoryNames {

    private static let names: [String: String] = [
        "restaurant": L("Restaurant"), "fast_food": L("Fast Food"), "cafe": L("Café"), "bar": L("Bar"), "pub": L("Kneipe"),
        "biergarten": L("Biergarten"), "ice_cream": L("Eisdiele"), "fuel": L("Tankstelle"), "parking": L("Parkplatz"),
        "charging_station": L("Ladesäule"), "pharmacy": L("Apotheke"), "hospital": L("Krankenhaus"), "doctors": L("Arztpraxis"),
        "dentist": L("Zahnarzt"), "bank": L("Bank"), "atm": L("Geldautomat"), "post_office": L("Post"), "school": L("Schule"),
        "kindergarten": L("Kindergarten"), "university": L("Universität"), "library": L("Bibliothek"), "police": L("Polizei"),
        "townhall": L("Rathaus"), "theatre": L("Theater"), "cinema": L("Kino"), "place_of_worship": L("Gotteshaus"),
        "toilets": L("Toiletten"), "car_wash": L("Autowäsche"), "car_rental": L("Autovermietung"), "fire_station": L("Feuerwehr"),
        "supermarket": L("Supermarkt"), "bakery": L("Bäckerei"), "butcher": L("Metzgerei"), "convenience": L("Lebensmittel"),
        "kiosk": L("Kiosk"), "clothes": L("Bekleidung"), "shoes": L("Schuhe"), "hairdresser": L("Friseur"), "chemist": L("Drogerie"),
        "doityourself": L("Baumarkt"), "hardware": L("Eisenwaren"), "electronics": L("Elektronik"), "furniture": L("Möbel"),
        "car": L("Autohaus"), "car_repair": L("Autowerkstatt"), "bicycle": L("Fahrradladen"), "florist": L("Blumen"),
        "optician": L("Optiker"), "beverages": L("Getränkemarkt"), "department_store": L("Kaufhaus"), "mall": L("Einkaufszentrum"),
        "books": L("Buchhandlung"), "gift": L("Geschenke"), "jewelry": L("Schmuck"), "mobile_phone": L("Handyladen"),
        "hotel": L("Hotel"), "guest_house": L("Pension"), "hostel": L("Hostel"), "camp_site": L("Campingplatz"),
        "museum": L("Museum"), "attraction": L("Sehenswürdigkeit"), "viewpoint": L("Aussichtspunkt"),
        "information": L("Touristeninformation"), "zoo": L("Zoo"), "theme_park": L("Freizeitpark"),
        "park": L("Park"), "playground": L("Spielplatz"), "sports_centre": L("Sportzentrum"), "swimming_pool": L("Schwimmbad"),
        "fitness_centre": L("Fitnessstudio"), "pitch": L("Sportplatz"), "stadium": L("Stadion"),
        "station": L("Bahnhof"), "halt": L("Haltepunkt"), "tram_stop": L("Straßenbahnhaltestelle"),
        "castle": L("Burg/Schloss"), "monument": L("Denkmal"), "memorial": L("Gedenkstätte"), "ruins": L("Ruine"),
        "aerodrome": L("Flugplatz")
    ]

    static func label(_ tags: [String: String]) -> String? {
        if tags["amenity"] == "place_of_worship" {
            switch tags["religion"] {
            case "christian": return L("Kirche")
            case "muslim": return L("Moschee")
            case "jewish": return L("Synagoge")
            default: break
            }
        }
        for key in ["amenity", "shop", "tourism", "leisure", "healthcare", "office", "craft", "historic", "railway", "aeroway"] {
            guard let value = tags[key], value != "yes" else { continue }
            if let name = names[value] { return name }
            let readable = value.replacingOccurrences(of: "_", with: " ")
            return readable.prefix(1).uppercased() + readable.dropFirst()
        }
        return nil
    }
}
