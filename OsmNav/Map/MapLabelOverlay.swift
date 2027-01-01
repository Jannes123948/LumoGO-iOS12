import MapLibre
import UIKit

/**
 * Orts- und Straßennamen als eigene Bilder über der Vektorkarte — nur unter iOS 12. Dort zeichnet MapLibre 6.31 die
 * Schrift der Karte nicht (wie schon den Standort-Pfeil, siehe `MapController.layoutPuck`). Die Namen stehen aber in
 * den geladenen Kacheln (auch offline): [refresh] sucht sie heraus und wählt freie Plätze, [layout] schiebt die
 * Schilder bei jeder Kamerabewegung mit.
 */
final class MapLabelOverlay: UIView {

    private enum Kind: Int {
        case country, city, town, village, suburb, street

        func fontSize(large: Bool) -> CGFloat {
            switch self {
            case .country: return 16
            case .city: return 18
            case .town: return 15
            case .village: return 14
            case .suburb: return 12
            case .street: return large ? 14 : 12
            }
        }
    }

    private final class Label {
        let key: String
        let kind: Kind
        let center: CLLocationCoordinate2D
        /** Straße: Anfang und Ende der Schrift auf der Linie, daraus folgt die Richtung auf dem Bildschirm. */
        let ends: (CLLocationCoordinate2D, CLLocationCoordinate2D)?
        let zoom: Double
        let view: UIImageView

        init(key: String, kind: Kind, center: CLLocationCoordinate2D, ends: (CLLocationCoordinate2D, CLLocationCoordinate2D)?, zoom: Double, image: UIImage) {
            self.key = key
            self.kind = kind
            self.center = center
            self.ends = ends
            self.zoom = zoom
            view = UIImageView(image: image)
        }
    }

    private struct Place {
        let name: String
        let kind: Kind
        let rank: Int
        let coordinate: CLLocationCoordinate2D
    }

    /** Sichtbares Stück einer Straße in Bildschirmpunkten. */
    private struct Run {
        let points: [CGPoint]
        let length: CGFloat
    }

    private weak var mapView: MLNMapView?
    private var source: MLNVectorTileSource?
    private var dark = false
    private var largeStreets = true
    private var labels: [String: Label] = [:]
    private var images: [String: UIImage] = [:]
    /** Hier steht der Standort-Pfeil: nicht überdecken. */
    var puckCenter: CGPoint?

    private var dirty = false
    private var scheduled = false
    private var lastRefresh: CFTimeInterval = 0
    private var interval: CFTimeInterval = 0.8
    private var tilesComplete = false

    private static let maxLabels = 36

    // MARK: - Anschluss an die Karte

    /** Stil fertig geladen: MapLibres eigene (unsichtbare) Namen abschalten und selbst übernehmen. Rasterkarte: nichts tun. */
    func attach(to mapView: MLNMapView, style: MLNStyle, dark: Bool, largeStreets: Bool) {
        clear()
        self.mapView = mapView
        self.dark = dark
        self.largeStreets = largeStreets
        images.removeAll()
        source = style.sources.compactMap { $0 as? MLNVectorTileSource }.first
        guard source != nil else { return }
        for case let symbol as MLNSymbolStyleLayer in style.layers {
            let layer = symbol.sourceLayerIdentifier
            // Straßenschilder („highway-shield-…“) bleiben.
            if layer == "place" || (layer == "transportation_name" && !symbol.identifier.contains("shield")) { symbol.isVisible = false }
        }
        if superview !== mapView {
            isUserInteractionEnabled = false
            clipsToBounds = true
            frame = mapView.bounds
            autoresizingMask = [.flexibleWidth, .flexibleHeight]
            // Direkt über dem Kartenbild, unter Logo, Quellenangabe und Standort-Pfeil.
            mapView.insertSubview(self, at: min(1, mapView.subviews.count))
        }
        setNeedsRefresh()
    }

    func clear() {
        source = nil
        labels.values.forEach { $0.view.removeFromSuperview() }
        labels.removeAll()
    }

    func cameraMoved() {
        layout()
        setNeedsRefresh()
    }

    /** Bild gezeichnet: Sobald nachgeladene Kacheln vollständig sind, noch einmal suchen. */
    func rendered(complete: Bool) {
        if complete, !tilesComplete { setNeedsRefresh() }
        tilesComplete = complete
    }

    /** Gedrosselt: Das Suchen kostet auf dem iPhone 6 spürbar Zeit, das Mitschieben fast nichts. */
    private func setNeedsRefresh() {
        guard source != nil else { return }
        dirty = true
        guard !scheduled else { return }
        scheduled = true
        let delay = max(0.15, lastRefresh + interval - CACurrentMediaTime())
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self = self else { return }
            self.scheduled = false
            guard self.dirty else { return }
            self.dirty = false
            let start = CACurrentMediaTime()
            self.refresh()
            self.lastRefresh = CACurrentMediaTime()
            self.interval = min(max(0.8, (self.lastRefresh - start) * 12), 4)
        }
    }

    // MARK: - Mitschieben

    func layout() {
        guard !labels.isEmpty, let mapView = mapView else { return }
        for label in labels.values { place(label, in: mapView) }
    }

    private func place(_ label: Label, in mapView: MLNMapView) {
        let point = mapView.convert(label.center, toPointTo: mapView)
        let visible = point.x.isFinite && point.y.isFinite && bounds.insetBy(dx: -150, dy: -150).contains(point)
        label.view.isHidden = !visible
        guard visible else { return }
        label.view.center = point
        if let angle = self.angle(label, in: mapView) { label.view.transform = CGAffineTransform(rotationAngle: angle) }
    }

    /** Richtung der Straße auf dem Bildschirm, immer so, dass die Schrift nicht auf dem Kopf steht. */
    private func angle(_ label: Label, in mapView: MLNMapView) -> CGFloat? {
        guard let ends = label.ends else { return nil }
        let a = mapView.convert(ends.0, toPointTo: mapView), b = mapView.convert(ends.1, toPointTo: mapView)
        let angle = atan2(b.y - a.y, b.x - a.x)
        guard angle.isFinite else { return nil }
        if angle > .pi / 2 { return angle - .pi }
        if angle < -.pi / 2 { return angle + .pi }
        return angle
    }

    // MARK: - Aussuchen

    private func refresh() {
        guard let mapView = mapView, let source = source, mapView.window != nil, bounds.width > 50, bounds.height > 50 else { return }
        let zoom = mapView.zoomLevel
        var used: [CGRect] = []
        if let puck = puckCenter { used.append(CGRect(x: puck.x - 24, y: puck.y - 24, width: 48, height: 48)) }
        var next: [String: Label] = [:]

        func add(_ label: Label, boxes: [CGRect]) {
            used.append(contentsOf: boxes)
            next[label.key] = label
        }
        func isFree(_ boxes: [CGRect]) -> Bool {
            !boxes.contains { box in used.contains { $0.intersects(box) } }
        }

        let all = places(source, zoom: zoom)
        func addPlaces(_ kinds: [Kind]) {
            for item in all where kinds.contains(item.kind) && next.count < Self.maxLabels {
                let point = mapView.convert(item.coordinate, toPointTo: mapView)
                guard point.x.isFinite, point.y.isFinite, bounds.contains(point) else { continue }
                let image = self.image(item.name, item.kind)
                let box = CGRect(x: point.x - image.size.width / 2, y: point.y - image.size.height / 2,
                                 width: image.size.width, height: image.size.height).insetBy(dx: -4, dy: -2)
                let key = String(format: "%@|%.3f|%.3f", item.name, item.coordinate.latitude, item.coordinate.longitude)
                guard next[key] == nil, isFree([box]) else { continue }
                add(labels[key] ?? Label(key: key, kind: item.kind, center: item.coordinate, ends: nil, zoom: zoom, image: image), boxes: [box])
            }
        }

        addPlaces([.country, .city, .town, .village])
        for (name, runs) in streets(source, zoom: zoom, in: mapView) where next.count < Self.maxLabels {
            let key = "street|" + name
            // Schild steht schon gut: stehen lassen, sonst spränge es beim Fahren jede Sekunde weiter.
            if let old = labels[key], abs(old.zoom - zoom) < 0.5, let angle = self.angle(old, in: mapView) {
                let point = mapView.convert(old.center, toPointTo: mapView)
                let boxes = Self.boxes(center: point, angle: angle, size: old.view.bounds.size)
                if bounds.insetBy(dx: 30, dy: 30).contains(point), isFree(boxes) {
                    add(old, boxes: boxes)
                    continue
                }
            }
            let image = self.image(name, .street)
            search: for run in runs {
                for share in [0.5, 0.35, 0.65, 0.2, 0.8] as [CGFloat] {
                    guard let spot = Self.spot(run, at: run.length * share, width: image.size.width) else { continue }
                    let boxes = Self.boxes(center: spot.center, angle: atan2(spot.end.y - spot.start.y, spot.end.x - spot.start.x), size: image.size)
                    guard isFree(boxes) else { continue }
                    let ends = (mapView.convert(spot.start, toCoordinateFrom: mapView), mapView.convert(spot.end, toCoordinateFrom: mapView))
                    add(Label(key: key, kind: .street, center: mapView.convert(spot.center, toCoordinateFrom: mapView), ends: ends,
                              zoom: zoom, image: image), boxes: boxes)
                    break search
                }
            }
        }
        addPlaces([.suburb])
        show(next, in: mapView)
    }

    private func show(_ next: [String: Label], in mapView: MLNMapView) {
        for (key, old) in labels where next[key] !== old {
            UIView.animate(withDuration: 0.15, animations: { old.view.alpha = 0 }, completion: { _ in old.view.removeFromSuperview() })
        }
        for (key, label) in next where labels[key] !== label {
            label.view.alpha = 0
            addSubview(label.view)
            place(label, in: mapView)
            UIView.animate(withDuration: 0.2) { label.view.alpha = 1 }
        }
        labels = next
        layout()
    }

    // MARK: - Namen aus den Kacheln

    private func places(_ source: MLNVectorTileSource, zoom: Double) -> [Place] {
        var kinds: [String: Kind] = [:]
        if zoom < 6.5 { kinds["country"] = .country }
        if zoom >= 4, zoom < 15 { kinds["city"] = .city }
        if zoom >= 7.5, zoom < 16 { kinds["town"] = .town }
        if zoom >= 10.5 { kinds["village"] = .village }
        if zoom >= 12 { for name in ["suburb", "hamlet", "quarter", "neighbourhood", "isolated_dwelling"] { kinds[name] = .suburb } }
        guard !kinds.isEmpty else { return [] }
        let predicate = NSPredicate(format: "%K IN %@", "class", Array(kinds.keys) as NSArray)
        let found = source.features(sourceLayerIdentifiers: ["place"], predicate: predicate).compactMap { feature -> Place? in
            guard let name = Self.name(feature), let kind = (feature.attribute(forKey: "class") as? String).flatMap({ kinds[$0] }) else { return nil }
            return Place(name: name, kind: kind, rank: (feature.attribute(forKey: "rank") as? NSNumber)?.intValue ?? 99, coordinate: feature.coordinate)
        }
        return found.sorted { a, b in
            if a.kind != b.kind { return a.kind.rawValue < b.kind.rawValue }
            return a.rank != b.rank ? a.rank < b.rank : a.name < b.name
        }
    }

    /** Sichtbare Straßen mit ihren Stücken (längstes zuerst), wichtige Straßen zuerst. */
    private func streets(_ source: MLNVectorTileSource, zoom: Double, in mapView: MLNMapView) -> [(name: String, runs: [Run])] {
        guard zoom >= 12 else { return [] }
        var ranks = ["motorway": 0, "trunk": 1, "primary": 2, "secondary": 3]
        if zoom >= 13 { ranks["tertiary"] = 4 }
        if zoom >= 14.3 { ranks["minor"] = 5 }
        if zoom >= 15.5 { for name in ["service", "track", "path"] { ranks[name] = 6 } }
        let predicate = NSPredicate(format: "%K IN %@", "class", Array(ranks.keys) as NSArray)
        let box = mapView.visibleCoordinateBounds
        let area = bounds.insetBy(dx: 10, dy: 10)
        var byName: [String: (rank: Int, runs: [Run])] = [:]
        for feature in source.features(sourceLayerIdentifiers: ["transportation_name"], predicate: predicate) {
            guard let name = Self.name(feature), let rank = (feature.attribute(forKey: "class") as? String).flatMap({ ranks[$0] }) else { continue }
            let lines: [MLNPolyline]
            if let line = feature as? MLNPolylineFeature {
                lines = [line]
            } else if let multi = feature as? MLNMultiPolylineFeature {
                lines = multi.polylines
            } else {
                continue
            }
            for line in lines {
                let coordinates = Array(UnsafeBufferPointer(start: line.coordinates, count: Int(line.pointCount)))
                guard Self.touches(coordinates, box) else { continue }
                let runs = Self.runs(coordinates.map { mapView.convert($0, toPointTo: mapView) }, in: area)
                guard !runs.isEmpty else { continue }
                let old = byName[name]
                byName[name] = (min(old?.rank ?? rank, rank), (old?.runs ?? []) + runs)
            }
        }
        var streets: [(name: String, rank: Int, runs: [Run])] = []
        for (name, street) in byName {
            let longest = street.runs.sorted { $0.length > $1.length }
            streets.append((name: name, rank: street.rank, runs: Array(longest.prefix(3))))
        }
        streets.sort { a, b in
            if a.rank != b.rank { return a.rank < b.rank }
            return a.runs[0].length != b.runs[0].length ? a.runs[0].length > b.runs[0].length : a.name < b.name
        }
        return streets.map { (name: $0.name, runs: $0.runs) }
    }

    private static func name(_ feature: MLNFeature) -> String? {
        for key in ["name:" + AppLanguage.code, "name:latin", "name"] {
            if let name = feature.attribute(forKey: key) as? String, !name.isEmpty { return name }
        }
        return nil
    }

    // MARK: - Geometrie

    private static func touches(_ line: [CLLocationCoordinate2D], _ box: MLNCoordinateBounds) -> Bool {
        guard line.count >= 2 else { return false }
        var south = 90.0, north = -90.0, west = 180.0, east = -180.0
        for point in line {
            south = min(south, point.latitude)
            north = max(north, point.latitude)
            west = min(west, point.longitude)
            east = max(east, point.longitude)
        }
        return south <= box.ne.latitude && north >= box.sw.latitude && west <= box.ne.longitude && east >= box.sw.longitude
    }

    /** Zusammenhängende Stücke der Linie innerhalb von [area]. */
    private static func runs(_ line: [CGPoint], in area: CGRect) -> [Run] {
        var result: [Run] = [], current: [CGPoint] = []
        func finish() {
            let length = zip(current, current.dropFirst()).reduce(CGFloat(0)) { $0 + distance($1.0, $1.1) }
            if length > 30 { result.append(Run(points: current, length: length)) }
            current = []
        }
        for (a, b) in zip(line, line.dropFirst()) {
            guard a.x.isFinite, a.y.isFinite, b.x.isFinite, b.y.isFinite, let part = clip(a, b, area) else {
                finish()
                continue
            }
            if part.from > 0 { finish() }
            if current.isEmpty { current = [mix(a, b, part.from)] }
            current.append(mix(a, b, part.to))
            if part.to < 1 { finish() }
        }
        finish()
        return result
    }

    /** Anteil der Strecke a→b innerhalb des Rechtecks (Liang-Barsky), nil = ganz außerhalb. */
    private static func clip(_ a: CGPoint, _ b: CGPoint, _ area: CGRect) -> (from: CGFloat, to: CGFloat)? {
        var from: CGFloat = 0, to: CGFloat = 1
        let dx = b.x - a.x, dy = b.y - a.y
        for (p, q) in [(-dx, a.x - area.minX), (dx, area.maxX - a.x), (-dy, a.y - area.minY), (dy, area.maxY - a.y)] {
            if p == 0 {
                if q < 0 { return nil }
            } else if p < 0 {
                from = max(from, q / p)
            } else {
                to = min(to, q / p)
            }
        }
        return from < to ? (from, to) : nil
    }

    /** Platz für eine Schrift der Breite [width] um [position] auf dem Stück; nil = zu kurz oder zu kurvig. */
    private static func spot(_ run: Run, at position: CGFloat, width: CGFloat) -> (center: CGPoint, start: CGPoint, end: CGPoint)? {
        guard position - width / 2 >= 0, position + width / 2 <= run.length,
              let start = point(run, at: position - width / 2), let end = point(run, at: position + width / 2),
              let center = point(run, at: position), distance(start, end) >= width * 0.94 else { return nil }
        return (center, start, end)
    }

    private static func point(_ run: Run, at position: CGFloat) -> CGPoint? {
        var rest = position
        for (a, b) in zip(run.points, run.points.dropFirst()) {
            let length = distance(a, b)
            if rest <= length { return length > 0 ? mix(a, b, rest / length) : a }
            rest -= length
        }
        return run.points.last
    }

    /** Schräge Schrift als Kette kleiner Kästchen — ein einziges Rechteck darum sperrte zu viel Karte. */
    private static func boxes(center: CGPoint, angle: CGFloat, size: CGSize) -> [CGRect] {
        let side = size.height
        let count = max(1, Int((size.width / side).rounded(.up)))
        let step = count > 1 ? (size.width - side) / CGFloat(count - 1) : 0
        return (0..<count).map { index in
            let offset = CGFloat(index) * step - (size.width - side) / 2
            return CGRect(x: center.x + cos(angle) * offset - side / 2, y: center.y + sin(angle) * offset - side / 2, width: side, height: side)
        }
    }

    private static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(b.x - a.x, b.y - a.y) }

    private static func mix(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint {
        CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
    }

    // MARK: - Schrift mit Rand

    private func image(_ text: String, _ kind: Kind) -> UIImage {
        let key = "\(kind.rawValue)|\(text)"
        if let cached = images[key] { return cached }
        if images.count > 300 { images.removeAll() }
        let font = UIFont.systemFont(ofSize: kind.fontSize(large: largeStreets), weight: kind == .street || kind == .suburb ? .medium : .semibold)
        let color = dark ? UIColor(white: kind == .street ? 0.82 : 0.95, alpha: 1) : UIColor(white: kind == .street ? 0.25 : 0.1, alpha: 1)
        let halo = dark ? UIColor(white: 0.08, alpha: 1) : UIColor.white
        let string = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
        let margin: CGFloat = 3
        let size = string.size()
        let image = UIGraphicsImageRenderer(size: CGSize(width: ceil(size.width) + 2 * margin, height: ceil(size.height) + 2 * margin)).image { context in
            context.cgContext.setShadow(offset: .zero, blur: 2.5, color: halo.cgColor)
            // Mehrmals übereinander: der weiche Schatten wird zum deckenden Rand.
            for _ in 0..<4 { string.draw(at: CGPoint(x: margin, y: margin)) }
        }
        images[key] = image
        return image
    }
}
