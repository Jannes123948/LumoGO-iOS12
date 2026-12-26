import UIKit

enum PlannerState: Equatable {
    case idle, loading, done
    case notNeeded(Int)
    case failed(String)

    static func message(_ error: Error) -> String {
        if case AppError.offlineMode = error { return L("Braucht Internet (Offline-Modus ist an).") }
        return L("Suche fehlgeschlagen (Server überlastet?).")
    }
}

/** Gemeinsames der beiden Planer: „Schließen“, laufende Suche beim Schließen abbrechen. */
class PlannerViewController: FormViewController {
    let model: AppModel
    var settings: AppSettings { model.settings }
    var state: PlannerState = .idle
    var job: Job?

    init(model: AppModel, title: String) {
        self.model = model
        super.init(title: title)
        doneButtonAllowed = false
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: L("Schließen"), style: .plain, target: self, action: #selector(close))
        super.viewDidLoad()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isBeingDismissed || navigationController?.isBeingDismissed == true { job?.cancel() }
    }

    @objc private func close() { dismiss(animated: true) }

    /** Suche im Hintergrund; [done] läuft auf dem Main-Thread. */
    func run<T>(_ work: @escaping () throws -> T, _ done: @escaping (T) -> Void) {
        state = .loading
        reload()
        job = Job.run { [weak self] in
            let result = Result { try work() }
            if Job.isCancelled { return }
            DispatchQueue.main.async {
                guard let self = self else { return }
                switch result {
                case .success(let value):
                    self.state = .done
                    done(value)
                case .failure(let error): self.state = .failed(PlannerState.message(error))
                }
                self.reload()
            }
        }
    }

    func failure(_ message: String) -> FormSection {
        FormSection(id: "failed", [FormRow.plain(message, id: "failed").labelIcon("exclamationmark.triangle").with { $0.titleColor = Theme.secondaryLabel }])
    }
}

/** Reichweite eingeben → bester Tankstopp auf der Route, mit Rechnung, ob sich der Umweg lohnt. */
final class FuelPlanViewController: PlannerViewController {
    private var options: [FuelOption] = []

    init(model: AppModel) { super.init(model: model, title: L("Tankplaner")) }

    required init?(coder: NSCoder) { fatalError() }

    override func makeSections() -> [FormSection] {
        let s = settings
        var sections = [FormSection(id: "input", footer: s.tankerkoenigKey.isEmpty
            ? L("Die Reichweite steht im Bordcomputer. Ohne Tankerkönig-Schlüssel (Einstellungen → Navigation → Spritkosten) sind keine Preise bekannt, dann zählt nur der Umweg.")
            : L("Die Reichweite steht im Bordcomputer. Verglichen wird mit der günstigsten Tankstelle direkt an der Strecke, der Sprit für den Umweg ist abgezogen."), [
            FormRow.slider(L("Reichweite jetzt"), value: s.bind(\.fuelRangeKm), in: 20...1200, step: 10, valueText: "\(Int(s.fuelRangeKm)) km"),
            FormRow.stepper(L("Reserve: %lld km", Int(s.fuelReserveKm)), id: "reserve", value: s.bind(\.fuelReserveKm), in: 10...200, step: 10),
            FormRow.stepper(L("Tankmenge: %lld Liter", Int(s.fuelTankLiters)), id: "liters", value: s.bind(\.fuelTankLiters), in: 5...120, step: 5),
            FormRow.button(L("Tankstopp suchen")) { [weak self] in self?.search() }.labelIcon("fuelpump.fill").disabled(state == .loading),
        ])]
        switch state {
        case .idle: break
        case .loading: sections.append(FormSection(id: "loading", [FormRow.loading(L("Tankstellen auf der Route werden gesucht …"))]))
        case .notNeeded(let left):
            sections.append(FormSection(id: "notNeeded", [FormRow.plain(L("Reicht bis zum Ziel, dort bleiben etwa %lld km übrig.", left), id: "notNeeded").labelIcon("checkmark.circle.fill")]))
        case .failed(let message): sections.append(failure(message))
        case .done:
            if options.isEmpty {
                sections.append(FormSection(id: "empty", [FormRow.plain(L("Keine Tankstelle im Suchbereich gefunden. Größerer Suchbereich: Einstellungen → Navigation."), id: "empty")
                    .with { $0.titleColor = Theme.secondaryLabel }]))
            } else {
                sections.append(FormSection(id: "results", footer: L("Antippen fügt die Tankstelle als Zwischenstopp ein."), options.prefix(12).map { row($0) }))
            }
        }
        return sections
    }

    private func row(_ option: FuelOption) -> FormRow {
        let verdict = self.verdict(option)
        return FormRow.custom(id: "fuel:\(option.id)|\(option.recommended)|\(Theme.isDark)", make: {
            let distance = makeLabel(FormatUtils.formatDistance(option.place.alongMeters), font: Theme.font(.subheadline, .bold).monospacedDigits, color: Theme.label)
            let detour = makeLabel(L("+%lld Min.", option.place.detourMinutes), font: Theme.font(.caption2), color: Theme.secondaryLabel)
            let left = VStack([distance, detour], spacing: 2, alignment: .center)
            left.size(width: 66)
            var texts: [UIView] = []
            if option.recommended {
                let label = makeLabel(L("Empfohlen"), font: Theme.font(.caption2, .heavy), color: .white)
                let box = label.padded(UIEdgeInsets(top: 2, left: 7, bottom: 2, right: 7))
                box.backgroundColor = Theme.green
                box.layer.cornerRadius = 8
                texts.append(box.wrappedLeading())
            }
            texts.append(makeLabel(option.place.name, font: Theme.font(.subheadline, .semibold), color: Theme.label, lines: 2))
            if let type = option.place.fuelType { texts.append(FuelPriceView(type: type, price: option.place.price).wrappedLeading()) }
            texts.append(makeLabel(verdict, font: Theme.font(.caption1), color: option.worthIt ? Theme.green : Theme.secondaryLabel, lines: 0))
            texts.append(makeLabel(L("Dort noch etwa %lld km Reichweite", Int(option.rangeLeftKm)), font: Theme.font(.caption2), color: Theme.secondaryLabel, lines: 0))
            return HStack([left, VStack(texts, spacing: 3), makeIcon("plus.circle.fill", size: 20, color: Theme.tint)], spacing: 12, alignment: .top)
        }).with { row in
            row.onTap = { [weak self] in
                self?.model.addStopOnRoute(option.place)
                self?.dismiss(animated: true)
            }
        }
    }

    private func verdict(_ option: FuelOption) -> String {
        guard let saving = option.netSaving else { return option.place.detail ?? L("Preis unbekannt") }
        if option.worthIt { return L("Spart %@ trotz Umweg", FormatUtils.euro(saving)) }
        if option.place.offsetMeters <= 300 { return L("Direkt an der Strecke") }
        return L("Umweg lohnt sich nicht")
    }

    private func search() {
        job?.cancel()
        options = []
        guard let route = model.weatherRoute(), route.line.count >= 2 else {
            state = .failed(L("Bitte zuerst eine Route berechnen."))
            return reload()
        }
        let meters = AlongRouteSearch.cumulativeDistances(route.line).last ?? 0
        let range = settings.fuelRangeKm, reserve = settings.fuelReserveKm, liters = settings.fuelTankLiters
        if FuelPlanner.window(rangeKm: range, reserveKm: reserve, routeMeters: meters) == nil {
            state = .notNeeded(max(0, Int(range - meters / 1000)))
            return reload()
        }
        let key = settings.tankerkoenigKey.trimmingCharacters(in: .whitespaces)
        let fuel = key.isEmpty ? nil : (key: key, type: settings.fuelType)
        let corridor = Double(max(settings.alongRouteCorridor, 2000)), consumption = settings.fuelConsumption
        run({
            try FuelPlanner.search(line: route.line, rangeKm: range, reserveKm: reserve, corridor: corridor, consumption: consumption, liters: liters, fuel: fuel)
        }, { [weak self] in self?.options = $0 })
    }
}

/** Teilt die Fahrt in Etappen und schlägt Rastplätze nach Wunsch vor. */
final class BreakPlanViewController: PlannerViewController {
    private var breaks: [PlannedBreak] = []
    /** Gewählter Platz je Pause; fehlt der Eintrag, wird sie ausgelassen. */
    private var chosen: [Int: String] = [:]

    init(model: AppModel) { super.init(model: model, title: L("Pausenplaner")) }

    required init?(coder: NSCoder) { fatalError() }

    private var wishes: Set<RestAmenity> { Set(settings.breakWishes.compactMap { RestAmenity(rawValue: $0) }) }

    private var selection: [AlongRoutePlace] {
        breaks.compactMap { item in item.spots.first { $0.id == chosen[item.id] }?.place }
    }

    override func makeSections() -> [FormSection] {
        let s = settings
        var rows = [FormRow.picker(L("Pause alle"), options: [60, 90, 120, 150, 180, 240].map { (FormatUtils.formatDuration(Double($0 * 60)), $0) },
                                   selection: s.bind(\.breakPlanMinutes))]
        for amenity in RestAmenity.allCases {
            rows.append(FormRow.toggle(amenity.label, id: "wish:" + amenity.rawValue, icon: FormIcon(amenity.symbol, SysColor.brown),
                                       isOn: Bind(get: { s.breakWishes.contains(amenity.rawValue) }, set: { on in
                                           s.breakWishes = s.breakWishes.filter { $0 != amenity.rawValue } + (on ? [amenity.rawValue] : [])
                                       })))
        }
        rows.append(FormRow.button(L("Pausen planen")) { [weak self] in self?.plan() }.labelIcon("cup.and.saucer.fill").disabled(state == .loading))
        var sections = [FormSection(id: "input", header: L("Was soll es dort geben?"),
                                    footer: L("Gesucht wird ab 30 Minuten vor der gewünschten Zeit, auf der Autobahn nur in deiner Fahrtrichtung. Das Angebot kommt aus OpenStreetMap und ist nicht überall vollständig."), rows)]
        switch state {
        case .idle: break
        case .loading: sections.append(FormSection(id: "loading", [FormRow.loading(L("Rastplätze werden gesucht …"))]))
        case .notNeeded:
            sections.append(FormSection(id: "notNeeded", [FormRow.plain(L("Die Fahrt ist so kurz, dass du keine Pause einplanen musst."), id: "notNeeded").labelIcon("checkmark.circle.fill")]))
        case .failed(let message): sections.append(failure(message))
        case .done:
            for item in breaks {
                var spots: [FormRow] = item.spots.map { spot in
                    let offer = RestAmenity.allCases.filter { spot.amenities.contains($0) }.map(\.label).joined(separator: ", ")
                    return FormRow.check(spot.name, id: "spot:\(item.id):\(spot.id)",
                                         subtitle: [FormatUtils.formatDistance(spot.alongMeters), offer].filter { !$0.isEmpty }.joined(separator: " · "),
                                         checked: chosen[item.id] == spot.id) { [weak self] in
                        guard let self = self else { return }
                        self.chosen[item.id] = self.chosen[item.id] == spot.id ? nil : spot.id
                        self.reload()
                    }
                }
                if spots.isEmpty { spots = [FormRow.plain(L("Kein Rastplatz gefunden."), id: "none:\(item.id)").with { $0.titleColor = Theme.secondaryLabel }] }
                sections.append(FormSection(id: "break:\(item.id)", header: L("Pause %lld nach etwa %@", item.id + 1, FormatUtils.formatDuration(item.afterSeconds)), spots))
            }
            sections.append(FormSection(id: "apply", footer: L("Die Pausen werden Zwischenstopps deiner Route. Ihre Dauer ist in der Ankunftszeit nicht enthalten."), [
                FormRow.button(L("Pausen übernehmen")) { [weak self] in
                    guard let self = self else { return }
                    self.model.addStopsOnRoute(self.selection)
                    self.dismiss(animated: true)
                }.labelIcon("plus.circle.fill").disabled(selection.isEmpty),
            ]))
        }
        return sections
    }

    private func plan() {
        job?.cancel()
        breaks = []
        chosen = [:]
        guard let route = model.weatherRoute(), route.line.count >= 2 else {
            state = .failed(L("Bitte zuerst eine Route berechnen."))
            return reload()
        }
        let interval = Double(settings.breakPlanMinutes * 60), wishes = self.wishes
        if BreakPlanner.targets(duration: route.duration, interval: interval).isEmpty {
            state = .notNeeded(0)
            return reload()
        }
        run({ try BreakPlanner.plan(line: route.line, duration: route.duration, interval: interval, wishes: wishes) }, { [weak self] found in
            self?.breaks = found
            for item in found { self?.chosen[item.id] = item.spots.first?.id }
        })
    }
}

// MARK: - Menüs

enum JourneyMenu {
    /** Einträge für die „Mehr“-Menüs im Routen-Panel. */
    static func planners(_ model: AppModel) -> [UIAlertAction?] {
        let s = model.settings
        return [
            s.fuelPlanner && s.routingProfile == .car ? menuAction(L("Tankplaner")) { model.requestedSheet = .some(.fuelPlan) } : nil,
            s.breakPlanner && model.activeTour == nil ? menuAction(L("Pausenplaner")) { model.requestedSheet = .some(.breakPlan) } : nil,
            s.demoDrive && !model.navigationActive ? menuAction(L("Probefahrt")) { model.startDemoDrive() } : nil,
        ]
    }

    /** Klassisches Design: ein Kartenknopf für alles rund um die lange Fahrt. */
    static func all(_ model: AppModel) -> [UIAlertAction?] {
        let s = model.settings
        var list: [UIAlertAction?] = [
            menuAction(L("Geschichte erzählen")) { model.tellSomething() },
            menuAction(L("Reiseführer")) { model.requestedSheet = .some(.guide) },
        ]
        if model.navigationActive {
            list.append(s.kidsView ? menuAction(L("Wann sind wir da?")) { model.requestedSheet = .some(.kids) } : nil)
            list += planners(model)
        }
        list.append(s.plateGame ? menuAction(L("Kennzeichen-Spiel")) { model.requestedSheet = .some(.plates) } : nil)
        return list
    }
}
