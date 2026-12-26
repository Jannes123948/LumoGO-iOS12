import UIKit
import MapLibre

/** Kennzahlen des Fahrtenbuchs: Summen, Diagramm, Rekorde, häufige Ziele, CSV-Export. */
final class TripStatsState {
    var period = TripStats.Period.weeks
    var metric = TripStats.Metric.km
    private var csvFile: URL?
    private var csvCount = -1

    func sections(trips: [Trip], changed: @escaping () -> Void) -> [FormSection] {
        let stats = TripStats(trips: trips)
        if csvCount != trips.count {
            csvCount = trips.count
            csvFile = try? TripStats.writeCSV(trips)
        }
        var rows: [FormRow] = []
        let tiles = [("\(stats.count)", L("Fahrten")),
                     (FormatUtils.formatDistance(stats.totalMeters), L("gesamt")),
                     (FormatUtils.formatDuration(stats.totalSeconds), L("unterwegs"))]
        rows.append(FormRow.custom(id: "tiles", make: {
            let views: [UIView] = tiles.map { value, label in
                let valueLabel = makeLabel(value, font: Theme.font(.headline).monospacedDigits)
                valueLabel.adjustsFontSizeToFitWidth = true
                valueLabel.minimumScaleFactor = 0.7
                valueLabel.textAlignment = .center
                let caption = makeLabel(label, font: Theme.font(.caption2), color: Theme.secondaryLabel)
                caption.textAlignment = .center
                return VStack([valueLabel, caption], spacing: 2)
            }
            let row = UIStackView(arrangedSubviews: views)
            row.distribution = .fillEqually
            return row.padded(UIEdgeInsets(top: 4, left: 0, bottom: 4, right: 0))
        }, update: { view in
            let row = view.subviews.first as? UIStackView
            for (index, tile) in (row?.arrangedSubviews ?? []).enumerated() where index < tiles.count {
                let labels = (tile as? UIStackView)?.arrangedSubviews as? [UILabel]
                labels?.first?.text = tiles[index].0
                labels?.first?.textColor = Theme.label
                labels?.last?.textColor = Theme.secondaryLabel
            }
        }))

        let buckets = stats.buckets(period)
        let period = self.period, metric = self.metric
        let formatter = DateFormatter()
        formatter.locale = AppLanguage.locale
        formatter.setLocalizedDateFormatFromTemplate(period == .weeks ? "dM" : "MMM")
        rows.append(FormRow.custom(id: "chart", make: { [weak self] in
            let periodControl = UISegmentedControl(items: TripStats.Period.allCases.map(\.label))
            let metricControl = UISegmentedControl(items: TripStats.Metric.allCases.map(\.label))
            periodControl.addAction(for: .valueChanged) {
                self?.period = TripStats.Period.allCases[periodControl.selectedSegmentIndex]
                changed()
            }
            metricControl.addAction(for: .valueChanged) {
                self?.metric = TripStats.Metric.allCases[metricControl.selectedSegmentIndex]
                changed()
            }
            let chart = BarChartView()
            chart.size(height: 140)
            let note = makeLabel(nil, font: Theme.font(.caption2), color: Theme.secondaryLabel)
            return VStack([periodControl, metricControl, chart, note], spacing: 8).padded(UIEdgeInsets(top: 4, left: 0, bottom: 4, right: 0))
        }, update: { view in
            guard let stack = view.subviews.first as? UIStackView, stack.arrangedSubviews.count == 4,
                  let periodControl = stack.arrangedSubviews[0] as? UISegmentedControl,
                  let metricControl = stack.arrangedSubviews[1] as? UISegmentedControl,
                  let chart = stack.arrangedSubviews[2] as? BarChartView,
                  let note = stack.arrangedSubviews[3] as? UILabel else { return }
            periodControl.selectedSegmentIndex = TripStats.Period.allCases.firstIndex(of: period) ?? 0
            metricControl.selectedSegmentIndex = TripStats.Metric.allCases.firstIndex(of: metric) ?? 0
            for control in [periodControl, metricControl] { control.tintColor = Theme.tint }
            chart.color = Theme.tint
            chart.labelEvery = period == .weeks ? 1 : 2
            chart.bars = buckets.map { BarChartView.Bar(label: formatter.string(from: $0.start), value: $0.value(metric), highlighted: true) }
            note.text = metric.unitNote
            note.textColor = Theme.secondaryLabel
        }))

        func row(_ title: String, _ value: String) -> FormRow {
            let row = FormRow.plain(value, id: "stat:" + title, subtitle: nil)
            row.custom(caption: title)
            return row
        }
        rows.append(row(L("Ø pro Fahrt"), "\(FormatUtils.formatDistance(stats.averageMeters)) · \(FormatUtils.formatDuration(stats.averageSeconds))"))
        if let speed = stats.averageKmh {
            rows.append(row(L("Ø Geschwindigkeit"), L("%lld km/h", Int(speed.rounded()))))
        }
        if let longest = stats.longest {
            rows.append(row(L("Längste Fahrt"), "\(FormatUtils.formatDistance(longest.drivenMeters ?? longest.distanceMeters)) · \(longest.destinationName.components(separatedBy: ",").first ?? "")"))
        }
        if stats.fuelCost > 0 {
            rows.append(row(L("Spritkosten gesamt"), FormatUtils.euro(stats.fuelCost)))
        }
        if let fastest = stats.fastest, let max = fastest.maxKmh {
            rows.append(row(L("Höchstgeschwindigkeit"), L("%lld km/h", Int(max.rounded()))))
        }
        if !stats.topDestinations.isEmpty {
            rows.append(row(L("Häufigste Ziele"), stats.topDestinations.map { L("%@ (%lld×)", $0.name, $0.count) }.joined(separator: ", ")))
        }
        if let csv = csvFile {
            rows.append(FormRow.button(L("Als CSV exportieren (Excel, Numbers)")) {
                UIApplication.shared.keyWindow?.rootViewController?.share([csv])
            }.labelIcon("tablecells"))
        }
        return [FormSection(id: "stats", header: L("Statistik"), rows)]
    }
}

extension FormRow {
    /** Zweizeilige Kennzahl: kleine graue Überschrift, darunter der Wert. */
    func custom(caption: String) {
        let value = title
        title = caption
        titleFont = Theme.font(.caption1)
        titleColor = Theme.secondaryLabel
        subtitle = value
        subtitleColor = Theme.label
        subtitleLines = 2
        subtitleFont = Theme.font(.subheadline)
    }
}

/** Eine Fahrt aus dem Fahrtenbuch: Strecke auf der Karte, Werte, GPX-Export. */
final class TripDetailViewController: FormViewController {
    private let trip: Trip
    private let model: AppModel
    private var points: [TrackPoint] = []
    private var gpxFile: URL?
    private var loaded = false
    private var profile: SpeedProfile?

    init(trip: Trip, model: AppModel) {
        self.trip = trip
        self.model = model
        super.init(title: L("Fahrt"))
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        guard trip.hasTrack == true else { return }
        let trip = self.trip
        Job.run {
            let points = TripTrackStore.load(tripId: trip.id)
            let profile = SpeedProfile(points)
            let file = points.count >= 2 ? try? GPX.writeTemporaryFile(trip: trip, points: points) : nil
            DispatchQueue.main.async { [weak self] in
                self?.points = points
                self?.gpxFile = file
                self?.profile = profile
                self?.loaded = true
                self?.reload()
            }
        }
    }

    override func makeSections() -> [FormSection] {
        var sections: [FormSection] = []
        if points.count >= 2 {
            let points = self.points
            let lineHex = model.settings.routeHex
            let events = model.settings.drivingStyle && model.settings.drivingStyleMap ? DriveEventOnMap.place(trip.style?.events ?? [], on: points) : []
            sections.append(FormSection(id: "map", [FormRow.custom(id: "map", bare: true, make: {
                let map = TripMapView(points: points, dark: Theme.isDark, lineHex: lineHex, events: events)
                map.size(height: 260)
                return map
            })]))
        }
        func row(_ title: String, _ value: String) -> FormRow {
            FormRow.plain(title, id: "detail:" + title, value: nil).with {
                $0.trailingView(key: value) {
                    let label = makeLabel(value, color: Theme.secondaryLabel, lines: 0)
                    label.textAlignment = .right
                    return label
                }
            }
        }
        var rows = [row(L("Ziel"), trip.destinationName),
                    row(L("Datum"), Fmt.completeDateTime(trip.timestamp)),
                    row(L("Dauer"), FormatUtils.formatDuration(trip.durationSeconds)),
                    row(L("Gefahren"), FormatUtils.formatDistance(trip.drivenMeters ?? trip.distanceMeters))]
        if trip.drivenMeters != nil { rows.append(row(L("Geplant"), FormatUtils.formatDistance(trip.distanceMeters))) }
        if let avg = trip.averageKmh { rows.append(row(L("Ø Geschwindigkeit"), "\(Int(avg.rounded())) km/h")) }
        if let cost = trip.fuelCost { rows.append(row(L("Spritkosten (geschätzt)"), FormatUtils.euro(cost))) }
        if let max = trip.maxKmh, max > 0 { rows.append(row(L("Höchstgeschwindigkeit"), L("%lld km/h", Int(max.rounded())))) }
        sections.append(FormSection(id: "values", rows))

        if model.settings.tripSpeedChart, let profile = profile, profile.samples.count >= 2 {
            let samples = profile.samples
            var chartRows = [FormRow.custom(id: "speedChart", make: {
                let chart = AreaLineChartView()
                chart.size(height: 170)
                chart.color = SysColor.blue
                chart.showsYAxis = true
                chart.yMin = 0
                chart.yMax = max(samples.map(\.kmh).max() ?? 0, Double(samples.compactMap(\.limit).max() ?? 0)) * 1.05 + 1
                chart.points = samples.map { (x: $0.km, y: $0.kmh) }
                chart.highlight = { samples[$0].speeding }
                chart.dots = samples.compactMap { sample in sample.limit.map { (x: sample.km, y: Double($0)) } }
                return chart
            }, update: { ($0 as? AreaLineChartView)?.setNeedsDisplay() })]
            if profile.hasLimits { chartRows.append(row(L("Zu schnell gefahren"), FormatUtils.formatDistance(profile.speedingMeters))) }
            sections.append(FormSection(id: "speed", header: L("Tempo-Verlauf"),
                                        footer: profile.hasLimits
                                            ? L("Rot: mehr als 3 km/h über dem Tempolimit aus OpenStreetMap (nicht überall bekannt, ohne Gewähr).")
                                            : L("Für diese Fahrt sind keine Tempolimits gespeichert. Das geht erst bei neuen Fahrten."), chartRows))
        }

        if model.settings.tripPoster {
            let trip = self.trip
            sections.append(FormSection(id: "poster", [FormRow.link(L("Reise-Poster"), icon: FormIcon("photo.artframe", SysColor.pink)) { PosterViewController(trip: trip) }]))
        }
        if model.settings.drivingStyle, let style = trip.style { sections.append(style.formSection()) }

        if let file = gpxFile {
            sections.append(FormSection(id: "gpx", footer: L("GPX lässt sich in Komoot, Strava, Google Earth & Co. öffnen."), [
                FormRow.button(L("Strecke als GPX teilen")) { [weak self] in self?.share([file]) }.labelIcon("square.and.arrow.up"),
            ]))
        } else {
            let text = trip.hasTrack == true && !loaded ? L("Strecke wird geladen …") : L("Für diese Fahrt wurde keine Strecke aufgezeichnet.")
            sections.append(FormSection(id: "gpx", [FormRow.plain(text, id: "gpxInfo").with { $0.titleColor = Theme.secondaryLabel }]))
        }
        return sections
    }
}

/** Kleine, nicht drehbare Karte mit der gefahrenen Strecke (Start grün, Ziel rot). */
final class TripMapView: UIView, MLNMapViewDelegate {
    private let points: [TrackPoint]
    private let lineHex: UInt32
    private let mapView: MLNMapView
    private let events: [DriveEventOnMap]

    init(points: [TrackPoint], dark: Bool, lineHex: UInt32, events: [DriveEventOnMap] = []) {
        self.events = events
        self.points = points
        self.lineHex = lineHex
        mapView = MLNMapView(frame: .zero, styleURL: MapController.styleURL(engine: .vector, dark: dark))
        super.init(frame: .zero)
        mapView.delegate = self
        mapView.isRotateEnabled = false
        mapView.isPitchEnabled = false
        mapView.compassView.compassVisibility = .hidden
        mapView.logoView.isHidden = true
        addSubview(mapView)
        mapView.pin(to: self)
    }

    required init?(coder: NSCoder) { fatalError() }

    func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) {
        var coords = points.map(\.point.coordinate)
        guard coords.count >= 2 else { return }
        let line = MLNPolylineFeature(coordinates: &coords, count: UInt(coords.count))
        let source = MLNShapeSource(identifier: "trip-track", shape: line, options: nil)
        style.addSource(source)
        let layer = MLNLineStyleLayer(identifier: "trip-track-line", source: source)
        layer.lineColor = NSExpression(forConstantValue: UIColor(hex: lineHex))
        layer.lineWidth = NSExpression(forConstantValue: 5)
        layer.lineCap = NSExpression(forConstantValue: "round")
        layer.lineJoin = NSExpression(forConstantValue: "round")
        style.addLayer(layer)

        if !events.isEmpty {
            let marks = events.map { event -> MLNPointFeature in
                let feature = MLNPointFeature()
                feature.coordinate = event.point.coordinate
                feature.attributes = ["color": UIColor(hex: event.kind.colorHex)]
                return feature
            }
            let eventSource = MLNShapeSource(identifier: "trip-events", shape: MLNShapeCollectionFeature(shapes: marks), options: nil)
            style.addSource(eventSource)
            let eventLayer = MLNCircleStyleLayer(identifier: "trip-events-layer", source: eventSource)
            eventLayer.circleRadius = NSExpression(forConstantValue: 5)
            eventLayer.circleColor = NSExpression(forKeyPath: "color")
            eventLayer.circleStrokeColor = NSExpression(forConstantValue: UIColor.white)
            eventLayer.circleStrokeWidth = NSExpression(forConstantValue: 1.5)
            style.addLayer(eventLayer)
        }

        let ends = [(coords.first!, Theme.green), (coords.last!, Theme.red)].map { coordinate, color -> MLNPointFeature in
            let feature = MLNPointFeature()
            feature.coordinate = coordinate
            feature.attributes = ["color": color]
            return feature
        }
        let endSource = MLNShapeSource(identifier: "trip-ends", shape: MLNShapeCollectionFeature(shapes: ends), options: nil)
        style.addSource(endSource)
        let endLayer = MLNCircleStyleLayer(identifier: "trip-ends-layer", source: endSource)
        endLayer.circleRadius = NSExpression(forConstantValue: 6)
        endLayer.circleColor = NSExpression(forKeyPath: "color")
        endLayer.circleStrokeColor = NSExpression(forConstantValue: UIColor.white)
        endLayer.circleStrokeWidth = NSExpression(forConstantValue: 2)
        style.addLayer(endLayer)

        let camera = mapView.cameraThatFitsShape(line, direction: 0, edgePadding: UIEdgeInsets(top: 30, left: 30, bottom: 30, right: 30))
        mapView.setCamera(camera, animated: false)
    }
}
