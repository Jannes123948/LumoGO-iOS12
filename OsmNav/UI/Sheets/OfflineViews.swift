import UIKit
import MapLibre

/** Zoom-Presets wie in der Android-Version. */
enum ZoomPreset: String, CaseIterable, Identifiable {
    case overview, standard, detailed, navigation, custom
    var id: String { rawValue }

    var label: String {
        switch self {
        case .overview: return L("Übersicht (6–10)")
        case .standard: return L("Standard (6–12)")
        case .detailed: return L("Sehr detailliert (6–14)")
        case .navigation: return L("Navigation (6–16)")
        case .custom: return L("Benutzerdefiniert …")
        }
    }

    var range: ClosedRange<Int>? {
        switch self {
        case .overview: return 6...10
        case .standard: return 6...12
        case .detailed: return 6...14
        case .navigation: return 6...16
        case .custom: return nil
        }
    }
}

/** Offline-Kartenpakete: Gebiet suchen oder aktuellen Ausschnitt wählen, herunterladen, verwalten. */
final class OfflineMapsViewController: FormViewController {
    private let model: AppModel
    private var settings: AppSettings { model.settings }
    private let manager = OfflineMapsManager.shared

    private var query = ""
    private var results: [SearchResult] = []
    private var searching = false
    private var selectedName = ""
    private var selectedBox: BoundingBox?
    private var preset = ZoomPreset.standard
    private var customMin = 6
    private var customMax = 14
    private var messageShown = false

    private var zoomRange: ClosedRange<Int> { preset.range ?? min(customMin, customMax)...max(customMin, customMax) }

    init(model: AppModel) {
        self.model = model
        super.init(title: L("Offline-Karten"))
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        manager.refresh()
    }

    override func reload() {
        super.reload()
        if let message = manager.lastMessage, !messageShown, view.window != nil {
            messageShown = true
            showAlert(L("Offline-Karten"), message: message) { [weak self] in
                self?.manager.lastMessage = nil
                self?.messageShown = false
            }
        }
    }

    override func makeSections() -> [FormSection] {
        var sections: [FormSection] = []
        if settings.mapEngine == .osm {
            sections.append(FormSection(id: "osm", [
                FormRow.plain(L("Offline-Kartenpakete werden nur in der Vektorkarte (MapLibre) angezeigt — der OpenStreetMap-Server erlaubt keine Massen-Downloads. Suche und Routing funktionieren offline aber auch mit der OSM-Karte."), id: "osmInfo")
                    .labelIcon("info.circle").with { $0.titleFont = Theme.font(.footnote) },
            ]))
        }

        let searchRow = FormRow.custom(id: "search", make: { [weak self] in
            let field = UITextField()
            field.placeholder = L("Stadt, Landkreis, Bundesland …")
            field.returnKeyType = .search
            field.font = Theme.font(.body)
            field.clearButtonMode = .whileEditing
            field.addAction(for: .editingChanged) { self?.query = field.text ?? ""; self?.reload() }
            field.addAction(for: .editingDidEndOnExit) { self?.search() }
            let spinner = UIActivityIndicatorView(style: .gray)
            spinner.hidesWhenStopped = true
            let button = ActionButton(L("Suchen")) { self?.view.endEditing(true); self?.search() }
            button.setContentHuggingPriority(.required, for: .horizontal)
            return HStack([field, spinner, button], spacing: 8)
        }, update: { [weak self] view in
            guard let self = self, let stack = view as? UIStackView else { return }
            let field = stack.arrangedSubviews[0] as? UITextField
            field?.textColor = Theme.label
            field?.keyboardAppearance = Theme.isDark ? .dark : .light
            if field?.isFirstResponder == false { field?.text = self.query }
            let spinner = stack.arrangedSubviews[1] as? UIActivityIndicatorView
            // Nur starten/stoppen: `hidesWhenStopped` blendet ihn aus (ein sichtbarer, stehender Kreisel sah eingefroren aus).
            if self.searching { spinner?.startAnimating() } else { spinner?.stopAnimating() }
            let button = stack.arrangedSubviews[2] as? UIButton
            button?.isHidden = self.searching
            button?.isEnabled = !self.query.trimmingCharacters(in: .whitespaces).isEmpty
        })
        searchRow.trailingKey = "\(searching)"
        var areaRows = [searchRow]
        for result in results where result.boundingBox != nil {
            areaRows.append(FormRow.button(result.displayName, id: "result:" + result.id, role: .plain) { [weak self] in
                self?.selectedName = result.displayName.components(separatedBy: ",").first ?? result.displayName
                self?.selectedBox = result.boundingBox
                self?.results = []
                self?.reload()
            }.with { $0.titleFont = Theme.font(.subheadline) })
        }
        areaRows.append(FormRow.button(L("Eigenen Bereich auf der Karte wählen")) { [weak self] in self?.showAreaPicker() }.labelIcon("square.dashed"))
        sections.append(FormSection(id: "area", header: L("Gebiet wählen"), areaRows))

        if let box = selectedBox {
            var rows: [FormRow] = [
                FormRow.textField(L("Name"), id: "name", text: Bind(get: { [weak self] in self?.selectedName ?? "" }, set: { [weak self] in self?.selectedName = $0 })),
                FormRow.button(L("Bereich auf der Karte anpassen")) { [weak self] in self?.showAreaPicker() }.labelIcon("square.dashed"),
                FormRow.picker(L("Zoomstufen"), options: ZoomPreset.allCases.map { ($0.label, $0) },
                               selection: Bind(get: { [weak self] in self?.preset ?? .standard }, set: { [weak self] in self?.preset = $0; self?.reload() })),
            ]
            if preset == .custom {
                rows.append(FormRow.intStepper(L("Min. Zoom: %lld", customMin), id: "minZoom",
                                               value: Bind(get: { [weak self] in self?.customMin ?? 6 }, set: { [weak self] in self?.customMin = $0; self?.reload() }), in: 1...16))
                rows.append(FormRow.intStepper(L("Max. Zoom: %lld", customMax), id: "maxZoom",
                                               value: Bind(get: { [weak self] in self?.customMax ?? 14 }, set: { [weak self] in self?.customMax = $0; self?.reload() }), in: 1...16))
            }
            let tiles = TileMath.tileCount(box, minZoom: zoomRange.lowerBound, maxZoom: zoomRange.upperBound)
            rows.append(FormRow.plain(L("≈ %@ Kacheln", Fmt.number(tiles)), id: "tiles").with { $0.titleColor = tiles > 300_000 ? Theme.red : Theme.secondaryLabel })
            if tiles > 300_000 {
                rows.append(FormRow.plain(L("Sehr großes Paket — der kostenlose Kachelserver kann dabei hängen bleiben. Für Bundesländer besser max. Zoom 14 wählen."), id: "warn").with {
                    $0.titleFont = Theme.font(.footnote)
                    $0.titleColor = Theme.secondaryLabel
                })
            }
            rows.append(FormRow.button(L("Herunterladen")) { [weak self] in
                guard let self = self else { return }
                self.manager.download(
                    name: self.selectedName.isEmpty ? L("Kartenpaket") : self.selectedName,
                    bbox: box,
                    minZoom: self.zoomRange.lowerBound,
                    maxZoom: self.zoomRange.upperBound,
                    styleURL: Theme.isDark ? MapController.darkStyleURL : MapController.lightStyleURL
                )
                self.selectedBox = nil
                self.query = ""
                self.reload()
            }.labelIcon("arrow.down.circle.fill"))
            rows.append(FormRow.plain(L("Danach werden Suchdaten und das Straßennetz fürs Offline-Routing geladen. Die App muss währenddessen geöffnet bleiben — sonst pausiert iOS den Download."), id: "after").with {
                $0.titleFont = Theme.font(.footnote)
                $0.titleColor = Theme.secondaryLabel
            })
            sections.append(FormSection(id: "download", header: L("Download"), rows))
        }

        var packRows: [FormRow] = []
        if manager.packs.isEmpty {
            packRows.append(FormRow.plain(L("Noch keine Offline-Karten."), id: "noPacks").with { $0.titleColor = Theme.secondaryLabel })
        }
        for pack in manager.packs {
            packRows.append(packRow(pack))
        }
        sections.append(FormSection(id: "packs", header: L("Heruntergeladene Pakete"), packRows))
        return sections
    }

    private func packRow(_ pack: OfflinePackInfo) -> FormRow {
        let manager = self.manager
        let summary = L("Zoom %lld–%lld · %@ · %@ Orte & Adressen offline suchbar", pack.context.minZoom, pack.context.maxZoom,
                        ByteCountFormatter.string(fromByteCount: Int64(pack.bytes), countStyle: .file), Fmt.number(pack.placesCount))
        var lines: [(text: String, fraction: Double?, color: UIColor, icon: String?)] = [(summary, nil, Theme.secondaryLabel, nil)]
        if manager.waitingData.contains(pack.id) {
            lines.append((L("Suche & Routing: wartet, bis das vorige Paket fertig ist"), nil, Theme.secondaryLabel, "clock"))
        } else if let fraction = manager.searchFraction[pack.id] {
            lines.append((L("%@ · %lld %%", L("Adressen & Orte werden geladen"), Int((fraction * 100).rounded(.down))), fraction, Theme.secondaryLabel, nil))
        }
        if manager.waitingData.contains(pack.id) {
            // oben schon „wartet“
        } else if let progress = manager.routingProgress[pack.id] {
            let fraction = manager.routingFraction[pack.id] ?? 0
            lines.append((L("%@ · %lld %%", L("Straßennetz fürs Offline-Routing: %@", progress), Int((fraction * 100).rounded(.down))), fraction, Theme.secondaryLabel, nil))
        } else if pack.isComplete {
            lines.append((pack.hasRouting ? L("Offline-Routing verfügbar") : L("Kein Offline-Routing (Menü → Routing-Daten laden)"), nil,
                          pack.hasRouting ? Theme.green : Theme.secondaryLabel, pack.hasRouting ? "checkmark.circle.fill" : "exclamationmark.circle"))
        }
        for detail in manager.buildDetailLines(pack.id) {
            lines.append((detail, nil, Theme.secondaryLabel, "stopwatch"))
        }
        let state = pack.isActive ? L("lädt …") : (manager.isQueued(pack.id) ? L("wartet …") : L("pausiert"))
        let progressText = pack.isComplete ? nil : L("%@ / %@ · %@", Fmt.number(Int(pack.completed)), Fmt.number(Int(pack.expected)), state)
        let row = FormRow.custom(id: "pack:" + pack.id, make: { [weak self] in
            let title = makeLabel(pack.context.name, font: Theme.font(.headline))
            let menu = ActionButton(nil)
            menu.setImage(Icon.image("ellipsis.circle", size: 20), for: .normal)
            menu.setContentHuggingPriority(.required, for: .horizontal)
            menu.onTap = { [weak menu] in self?.showPackMenu(pack, from: menu) }
            let lineStack = VStack([], spacing: 4)
            lineStack.tag = 7
            return VStack([HStack([title, Spacer(), menu], spacing: 8), lineStack], spacing: 4)
        }, update: { view in
            guard let stack = view as? UIStackView, let header = stack.arrangedSubviews.first as? UIStackView,
                  let lineStack = stack.arrangedSubviews.last as? UIStackView else { return }
            (header.arrangedSubviews.first as? UILabel)?.textColor = Theme.label
            header.arrangedSubviews.last?.tintColor = Theme.tint
            lineStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
            for line in lines {
                let label = makeLabel(line.text, font: line.icon == nil ? Theme.font(.caption1) : Theme.font(.caption2), color: line.color, lines: 0)
                if let fraction = line.fraction {
                    let ring = MiniProgressRing(fraction: fraction)
                    lineStack.addArrangedSubview(HStack([ring, label], spacing: 8))
                } else if let icon = line.icon {
                    lineStack.addArrangedSubview(HStack([makeIcon(icon, size: 10, color: line.color), label, Spacer()], spacing: 4))
                } else {
                    lineStack.addArrangedSubview(label)
                }
            }
            if let progressText = progressText {
                let bar = UIProgressView(progressViewStyle: .default)
                bar.progress = Float(pack.fraction)
                bar.progressTintColor = Theme.tint
                lineStack.addArrangedSubview(VStack([makeLabel(progressText, font: Theme.font(.caption2), color: Theme.label), bar], spacing: 4))
            }
        })
        row.trailingKey = lines.map(\.text).joined() + (progressText ?? "")
        row.swipeActions = [.delete { manager.delete(pack) }]
        return row
    }

    private func showPackMenu(_ pack: OfflinePackInfo, from source: UIView?) {
        var actions: [UIAlertAction?] = []
        if !pack.isComplete {
            if pack.isActive {
                actions.append(menuAction(L("Pausieren")) { [weak self] in self?.manager.pause(pack) })
            } else if manager.isQueued(pack.id) {
                actions.append(menuAction(L("Als Nächstes laden")) { [weak self] in self?.manager.prioritize(pack) })
                actions.append(menuAction(L("Aus Warteschlange nehmen")) { [weak self] in self?.manager.pause(pack) })
            } else {
                actions.append(menuAction(L("Fortsetzen")) { [weak self] in self?.manager.resume(pack) })
            }
        }
        actions.append(menuAction(L("Suchdaten aktualisieren")) { [weak self] in self?.manager.refreshSearchData(pack.context, fresh: true) })
        actions.append(menuAction(pack.hasRouting ? L("Routing-Daten aktualisieren") : L("Routing-Daten laden")) { [weak self] in
            self?.manager.refreshRoutingData(pack.context, fresh: true)
        })
        actions.append(menuAction(L("Umbenennen")) { [weak self] in
            self?.askText(L("Paket umbenennen"), message: nil, placeholder: L("Name"), initial: pack.context.name, action: L("Umbenennen")) { name in
                self?.manager.rename(pack, to: name)
            }
        })
        actions.append(menuAction(L("Löschen"), destructive: true) { [weak self] in self?.manager.delete(pack) })
        presentActionSheet(makeMenu(pack.context.name, actions), from: source)
    }

    private func showAreaPicker() {
        view.endEditing(true)
        let picker = OfflineAreaPickerViewController(
            initialBounds: selectedBox ?? model.map.visibleBounds,
            existingPacks: manager.packs.map(\.context.boundingBox),
            preset: Bind(get: { [weak self] in self?.preset ?? .standard }, set: { [weak self] in self?.preset = $0 }),
            customRange: min(customMin, customMax)...max(customMin, customMax)
        ) { [weak self] box in
            guard let self = self else { return }
            if self.selectedBox == nil || self.selectedName.isEmpty {
                self.selectedName = L("Eigener Bereich %@", Fmt.numericDate(Date()))
            }
            self.selectedBox = box
            self.results = []
            self.reload()
        }
        picker.modalPresentationStyle = .fullScreen
        present(picker, animated: true)
    }

    private func search() {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        searching = true
        reload()
        Job.run { [weak self] in
            let found = (try? NominatimClient.search(q)) ?? []
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.results = found
                self.searching = false
                if found.allSatisfy({ $0.boundingBox == nil }) { self.manager.lastMessage = L("Kein passendes Gebiet gefunden.") }
                self.reload()
            }
        }
    }
}

/** Kleiner Fortschrittskreis für Suchdaten/Straßennetz in der Paketliste. */
final class MiniProgressRing: UIView {
    private let track = CAShapeLayer()
    private let ring = CAShapeLayer()

    init(fraction: Double) {
        super.init(frame: .zero)
        for shape in [track, ring] {
            shape.fillColor = UIColor.clear.cgColor
            shape.lineWidth = 3
            shape.lineCap = .round
            layer.addSublayer(shape)
        }
        track.strokeColor = Theme.secondaryLabel.withAlphaComponent(0.25).cgColor
        ring.strokeColor = Theme.tint.cgColor
        ring.strokeEnd = CGFloat(max(fraction, 0.02))
        size(width: 18, height: 18)
    }

    required init?(coder: NSCoder) { fatalError() }

    /** Anteil und Farbe ändern (ohne Animation — wird mehrmals pro Sekunde aufgerufen). */
    func set(fraction: Double, color: UIColor) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ring.strokeEnd = CGFloat(min(max(fraction, 0.02), 1))
        ring.strokeColor = color.cgColor
        track.strokeColor = color.withAlphaComponent(0.25).cgColor
        CATransaction.commit()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let rect = bounds.insetBy(dx: 1.5, dy: 1.5)
        let path = UIBezierPath(arcCenter: CGPoint(x: rect.midX, y: rect.midY), radius: rect.width / 2,
                                startAngle: -.pi / 2, endAngle: .pi * 1.5, clockwise: true).cgPath
        track.path = path
        ring.path = path
    }
}

// MARK: - Bereich auf der Karte wählen

/**
 * Vollbild-Karte zum Festlegen eines eigenen Offline-Bereichs: Karte verschieben/zoomen, Rahmen
 * an den vier Ecken aufziehen. Zeigt live Kachelzahl + grobe Größe für die gewählten Zoomstufen
 * und die Umrisse schon geladener Pakete. Drehen/Neigen ist aus (Rahmen = achsparalleles Rechteck).
 */
final class OfflineAreaPickerViewController: UIViewController, MLNMapViewDelegate {
    private let initialBounds: BoundingBox?
    private let existingPacks: [BoundingBox]
    private let preset: Bind<ZoomPreset>
    private let customRange: ClosedRange<Int>
    private let onPick: (BoundingBox) -> Void

    private var mapView: MLNMapView!
    private let frameLayer = CAShapeLayer()
    private let dimLayer = CAShapeLayer()
    private var handles: [UIView] = []
    private var rect: CGRect = .zero
    private var dragStart: CGRect?

    private let panel = CardView()
    private let presetButton = ActionButton(nil)
    private let infoLabel = IconLabel("", icon: "square.dashed", font: Theme.font(.subheadline, .semibold))
    private let warningLabel = makeLabel(L("Sehr großer Bereich — der kostenlose Kachelserver kann dabei hängen bleiben. Bereich verkleinern oder weniger Zoomstufen wählen."),
                                         font: Theme.font(.caption1), lines: 0)
    private lazy var useButton = FilledButton(L("Diesen Bereich verwenden"), icon: "checkmark.circle.fill", large: true) { [weak self] in self?.use() }

    private static let minSide: CGFloat = 70
    private static let tileWarning = 300_000
    private static let outlineSourceId = "offline-outlines"

    init(initialBounds: BoundingBox?, existingPacks: [BoundingBox], preset: Bind<ZoomPreset>, customRange: ClosedRange<Int>,
         onPick: @escaping (BoundingBox) -> Void) {
        self.initialBounds = initialBounds
        self.existingPacks = existingPacks
        self.preset = preset
        self.customRange = customRange
        self.onPick = onPick
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var preferredStatusBarStyle: UIStatusBarStyle { Theme.isDark ? .lightContent : .default }

    private var zoomRange: ClosedRange<Int> { preset.get().range ?? customRange }

    override func viewDidLoad() {
        super.viewDidLoad()
        let styleURL = Theme.isDark ? MapController.darkStyleURL : MapController.lightStyleURL
        mapView = MLNMapView(frame: view.bounds, styleURL: styleURL)
        mapView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        mapView.isRotateEnabled = false
        mapView.isPitchEnabled = false
        mapView.compassView.compassVisibility = .hidden
        mapView.showsUserLocation = true
        mapView.delegate = self
        if let box = initialBounds {
            let bounds = MLNCoordinateBounds(sw: CLLocationCoordinate2D(latitude: box.south, longitude: box.west),
                                             ne: CLLocationCoordinate2D(latitude: box.north, longitude: box.east))
            mapView.setVisibleCoordinateBounds(bounds, animated: false)
        } else {
            mapView.setCenter(CLLocationCoordinate2D(latitude: 51.1657, longitude: 10.4515), zoomLevel: 5, animated: false)
        }
        view.addSubview(mapView)

        dimLayer.fillRule = .evenOdd
        dimLayer.fillColor = UIColor.black.withAlphaComponent(0.35).cgColor
        view.layer.addSublayer(dimLayer)
        frameLayer.fillColor = UIColor.clear.cgColor
        frameLayer.strokeColor = Theme.tint.cgColor
        frameLayer.lineWidth = 3
        view.layer.addSublayer(frameLayer)

        for index in 0..<4 {
            let handle = UIView(frame: CGRect(x: 0, y: 0, width: 48, height: 48))
            let dot = UIView(frame: CGRect(x: 11, y: 11, width: 26, height: 26))
            dot.backgroundColor = .white
            dot.layer.cornerRadius = 13
            dot.layer.borderColor = Theme.tint.cgColor
            dot.layer.borderWidth = 4
            dot.layer.shadowColor = UIColor.black.cgColor
            dot.layer.shadowOpacity = 0.3
            dot.layer.shadowRadius = 1.5
            dot.isUserInteractionEnabled = false
            handle.addSubview(dot)
            handle.tag = index
            handle.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(dragHandle(_:))))
            view.addSubview(handle)
            handles.append(handle)
        }

        // Leisten
        let cancel = FilledButton(L("Abbrechen"), style: .bordered) { [weak self] in self?.dismiss(animated: true) }
        let titleLabel = makeLabel(L("Bereich wählen"), font: Theme.font(.headline))
        let titlePill = BlurView()
        titlePill.capsule = true
        titlePill.contentView.addSubview(titleLabel)
        titleLabel.pin(to: titlePill.contentView, insets: UIEdgeInsets(top: 8, left: 14, bottom: 8, right: 14))
        let top = UIView()
        top.addSubview(cancel)
        top.addSubview(titlePill)
        cancel.translatesAutoresizingMaskIntoConstraints = false
        titlePill.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            cancel.leadingAnchor.constraint(equalTo: top.leadingAnchor),
            cancel.topAnchor.constraint(equalTo: top.topAnchor),
            cancel.bottomAnchor.constraint(equalTo: top.bottomAnchor),
            titlePill.centerXAnchor.constraint(equalTo: top.centerXAnchor),
            titlePill.centerYAnchor.constraint(equalTo: top.centerYAnchor),
        ])
        view.addSubview(top)
        top.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            top.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 12),
            top.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -12),
            top.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
        ])

        presetButton.onTap = { [weak self] in self?.choosePreset() }
        presetButton.setContentHuggingPriority(.required, for: .horizontal)
        let zoomRow = HStack([makeLabel(L("Zoomstufen")), Spacer(), presetButton], spacing: 8)
        let hint = makeLabel(L("Karte verschieben und zoomen, Ecken ziehen, um den Bereich anzupassen."), font: Theme.font(.footnote), color: Theme.secondaryLabel, lines: 0)
        warningLabel.textColor = Theme.secondaryLabel
        infoLabel.label.numberOfLines = 0
        let stack = VStack([hint, zoomRow, infoLabel, warningLabel, useButton], spacing: 10)
        panel.content.addSubview(stack)
        stack.pin(to: panel.content, insets: UIEdgeInsets(top: 14, left: 14, bottom: 14, right: 14))
        view.addSubview(panel)
        panel.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            panel.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 12),
            panel.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -12),
            panel.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -8),
        ])
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if rect == .zero {
            let size = view.bounds.size
            rect = CGRect(x: 28, y: size.height * 0.2, width: size.width - 56, height: size.height * 0.48)
        }
        layoutFrame()
        updateInfo()
    }

    private func layoutFrame() {
        let full = UIBezierPath(rect: view.bounds)
        full.append(UIBezierPath(rect: rect))
        dimLayer.path = full.cgPath
        frameLayer.path = UIBezierPath(rect: rect).cgPath
        let points = [CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY),
                      CGPoint(x: rect.minX, y: rect.maxY), CGPoint(x: rect.maxX, y: rect.maxY)]
        for (handle, point) in zip(handles, points) { handle.center = point }
    }

    @objc private func dragHandle(_ recognizer: UIPanGestureRecognizer) {
        guard let corner = recognizer.view?.tag else { return }
        switch recognizer.state {
        case .began:
            dragStart = rect
        case .changed:
            let t = recognizer.translation(in: view)
            rect = Self.resized(dragStart ?? rect, corner: corner, by: t, bounds: view.bounds.size)
            layoutFrame()
            updateInfo()
        default:
            dragStart = nil
        }
    }

    /** Neuer Rahmen beim Ziehen einer Ecke (0 = oben links, 1 = oben rechts, 2 = unten links, 3 = unten rechts). */
    private static func resized(_ start: CGRect, corner: Int, by t: CGPoint, bounds: CGSize) -> CGRect {
        var minX = start.minX, maxX = start.maxX, minY = start.minY, maxY = start.maxY
        switch corner {
        case 0: minX += t.x; minY += t.y
        case 1: maxX += t.x; minY += t.y
        case 2: minX += t.x; maxY += t.y
        default: maxX += t.x; maxY += t.y
        }
        minX = min(max(minX, 4), maxX - minSide)
        maxX = max(min(maxX, bounds.width - 4), minX + minSide)
        minY = min(max(minY, 4), maxY - minSide)
        maxY = max(min(maxY, bounds.height - 4), minY + minSide)
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    private func bbox() -> BoundingBox? {
        guard let mapView = mapView, rect.width > 0, rect.height > 0 else { return nil }
        let corners = [CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY),
                       CGPoint(x: rect.minX, y: rect.maxY), CGPoint(x: rect.maxX, y: rect.maxY)]
            .map { mapView.convert(view.convert($0, to: mapView), toCoordinateFrom: mapView) }
        let lats = corners.map(\.latitude)
        let lons = corners.map(\.longitude)
        guard let south = lats.min(), let north = lats.max(), let west = lons.min(), let east = lons.max(),
              north > south, east > west else { return nil }
        return BoundingBox(south: max(south, -85), north: min(north, 85), west: max(west, -180), east: min(east, 180))
    }

    private func updateInfo() {
        presetButton.setTitle(preset.get().label, for: .normal)
        let box = bbox()
        useButton.isEnabled = box != nil
        guard let area = box else {
            infoLabel.isHidden = true
            warningLabel.isHidden = true
            return
        }
        let tiles = TileMath.tileCount(area, minZoom: zoomRange.lowerBound, maxZoom: zoomRange.upperBound)
        let bytes = Double(tiles) * OfflineMapsManager.shared.averageBytesPerTile
        infoLabel.isHidden = false
        infoLabel.set(L("%@ · ≈ %@ Kacheln · ca. %@", Self.areaText(area), Fmt.number(tiles),
                        ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)), icon: "square.dashed")
        infoLabel.setColor(tiles > Self.tileWarning ? Theme.red : Theme.label)
        warningLabel.isHidden = tiles <= Self.tileWarning
    }

    /** "ca. 12 × 8 km" aus der Bounding Box. */
    private static func areaText(_ box: BoundingBox) -> String {
        let midLat = (box.north + box.south) / 2
        let width = GeoUtils.distanceMeters(LatLon(midLat, box.west), LatLon(midLat, box.east)) / 1000
        let height = GeoUtils.distanceMeters(LatLon(box.south, box.west), LatLon(box.north, box.west)) / 1000
        func f(_ km: Double) -> String { km < 10 ? FormatUtils.decimal(km, digits: 1) : "\(Int(km.rounded()))" }
        return "\(f(width)) × \(f(height)) km"
    }

    private func choosePreset() {
        let menu = makeMenu(L("Zoomstufen"), ZoomPreset.allCases.map { item in
            menuAction((item == preset.get() ? "✓ " : "") + item.label) { [weak self] in
                self?.preset.set(item)
                self?.updateInfo()
            }
        })
        presentActionSheet(menu, from: presetButton)
    }

    private func use() {
        guard let box = bbox() else { return }
        onPick(box)
        dismiss(animated: true)
    }

    // MARK: Karte

    func mapViewRegionIsChanging(_ mapView: MLNMapView) { updateInfo() }
    func mapView(_ mapView: MLNMapView, regionDidChangeAnimated animated: Bool) { updateInfo() }

    func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) {
        guard !existingPacks.isEmpty else { return }
        let lines: [MLNPolylineFeature] = existingPacks.map { box in
            var coords = [
                CLLocationCoordinate2D(latitude: box.south, longitude: box.west),
                CLLocationCoordinate2D(latitude: box.south, longitude: box.east),
                CLLocationCoordinate2D(latitude: box.north, longitude: box.east),
                CLLocationCoordinate2D(latitude: box.north, longitude: box.west),
                CLLocationCoordinate2D(latitude: box.south, longitude: box.west),
            ]
            return MLNPolylineFeature(coordinates: &coords, count: UInt(coords.count))
        }
        let source = MLNShapeSource(identifier: Self.outlineSourceId, shape: MLNShapeCollectionFeature(shapes: lines), options: nil)
        style.addSource(source)
        let layer = MLNLineStyleLayer(identifier: Self.outlineSourceId + "-layer", source: source)
        layer.lineColor = NSExpression(forConstantValue: Theme.orange)
        layer.lineWidth = NSExpression(forConstantValue: 2.5)
        layer.lineDashPattern = NSExpression(forConstantValue: [2, 1.5])
        style.addLayer(layer)
    }
}
