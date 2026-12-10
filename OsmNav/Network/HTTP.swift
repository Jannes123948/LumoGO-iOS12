import Foundation

enum AppError: LocalizedError {
    case http(Int)
    case server(String)
    case parse
    case noResults
    case offlineMode

    var errorDescription: String? {
        switch self {
        case .http(let code): return "HTTP \(code)"
        case .server(let message): return message
        case .parse: return L("Antwort konnte nicht verarbeitet werden")
        case .noResults: return L("Keine Ergebnisse")
        case .offlineMode: return L("Offline-Modus ist an")
        }
    }
}

/** Gemeinsame Netzwerk-Helfer (Ersatz für OkHttp in der Android-Version). */
enum HTTP {

    /** OSM-Dienste (Nominatim, Overpass) verlangen einen eindeutigen User-Agent — Overpass
     *  antwortet ohne ihn sogar mit HTTP 406 (siehe CLAUDE.md, Fallstricke). */
    static let userAgent: String = {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        return "com.jannehorst.osmnav-ios/\(version)"
    }()

    static func session(requestTimeout: TimeInterval) -> URLSession {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = requestTimeout
        config.httpAdditionalHeaders = ["User-Agent": userAgent]
        return URLSession(configuration: config)
    }

    /**
     * Blockierender Abruf (nur im Hintergrund, in einer [Job] aufrufen). Abbrechen der Job bricht
     * die Anfrage sofort ab und wirft `CancellationError`.
     */
    static func data(_ session: URLSession, for request: URLRequest) throws -> Data {
        // „Komplett offline“: gar nicht erst ins Netz — Aufrufer fallen auf Offline-Daten zurück.
        guard NetworkPolicy.allowsAppRequests else { throw AppError.offlineMode }
        try Job.checkCancellation()
        let semaphore = DispatchSemaphore(value: 0)
        var result: (Data?, URLResponse?, Error?) = (nil, nil, nil)
        let task = session.dataTask(with: request) { data, response, error in
            result = (data, response, error)
            semaphore.signal()
        }
        let job = Job.current
        let handler = job?.onCancel { task.cancel() }
        task.resume()
        semaphore.wait()
        if let handler { job?.removeHandler(handler) }
        try Job.checkCancellation()
        if let error = result.2 { throw error }
        if let http = result.1 as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw AppError.http(http.statusCode)
        }
        return result.0 ?? Data()
    }

    static func url(_ base: String, _ query: [(String, String)]) -> URL {
        var components = URLComponents(string: base)!
        components.queryItems = query.map { URLQueryItem(name: $0.0, value: $0.1) }
        return components.url!
    }
}

/** Führt [operation] mit Zeitlimit aus; liefert nil bei Zeitüberschreitung (bricht die Operation
 *  dann per Job-Abbruch ab — laufende Anfragen enden sofort). */
func withTimeout<T>(seconds: Double, _ operation: @escaping () -> T) -> T? {
    try? Job.withTimeout(seconds: max(seconds, 0), operation)
}
