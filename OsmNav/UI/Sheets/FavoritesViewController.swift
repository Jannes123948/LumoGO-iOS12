import UIKit

/** Runde Plakette eines Favoriten (Symbol in seiner Farbe) — wie auf der Karte. */
final class FavoriteBadgeView: UIView {
    private let icon = UIImageView()
    private let side: CGFloat
    private var symbol = ""

    init(symbol: String, colorHex: Int, size: CGFloat = 30) {
        side = size
        super.init(frame: .zero)
        icon.contentMode = .center
        icon.tintColor = .white
        addSubview(icon)
        icon.pin(to: self)
        layer.cornerRadius = size / 2
        self.size(width: size, height: size)
        set(symbol: symbol, colorHex: colorHex)
    }

    required init?(coder: NSCoder) { fatalError() }

    func set(symbol: String, colorHex: Int) {
        if symbol != self.symbol {
            self.symbol = symbol
            icon.image = Icon.image(Icon.exists(symbol) ? symbol : "star.fill", size: side * 0.45, weight: .bold)
        }
        backgroundColor = UIColor(hex: UInt32(max(colorHex, 0)))
    }
}

/** Symbol, Farbe und Gruppe eines Favoriten — beim Speichern und Bearbeiten. */
final class FavoriteStyleState {
    var name = ""
    var symbol = "star.fill"
    var colorHex = FavoriteStyle.colors[0]
    var group = ""
    let groups = FavoritesStore.groups()

    /** Abschnitte „Symbol“, „Farbe“, „Gruppe“; [changed] baut das Formular neu. */
    func sections(changed: @escaping () -> Void) -> [FormSection] {
        let symbolGrid = FormRow.custom(id: "symbols", make: { SymbolGridView() }, update: { [weak self] view in
            guard let self = self, let grid = view as? SymbolGridView else { return }
            grid.update(selected: self.symbol, colorHex: self.colorHex) { name in
                self.symbol = name
                changed()
            }
        })
        let colors = FormRow.custom(id: "colors", make: { ColorDotRowView() }, update: { [weak self] view in
            guard let self = self, let row = view as? ColorDotRowView else { return }
            row.update(selected: self.colorHex) { hex in
                self.colorHex = hex
                changed()
            }
        })
        var groupRows: [FormRow] = [FormRow.textField(L("Gruppe (z. B. Arbeit, Familie)"), id: "group",
                                                      text: Bind(get: { [weak self] in self?.group ?? "" }, set: { [weak self] in self?.group = $0 }))]
        if !groups.isEmpty {
            groupRows.append(FormRow.custom(id: "groupChips", make: { [groups] in
                ChipsView(titles: groups)
            }, update: { [weak self] view in
                (view as? ChipsView)?.onSelect = { name in
                    self?.group = name
                    changed()
                }
            }))
        }
        return [
            FormSection(id: "symbol", header: L("Symbol"), [symbolGrid]),
            FormSection(id: "color", header: L("Farbe"), [colors]),
            FormSection(id: "group", header: L("Gruppe"), footer: L("Favoriten mit derselben Gruppe stehen in der Liste zusammen."), groupRows),
        ]
    }
}

/** Raster der Favoriten-Symbole (6 Spalten). */
final class SymbolGridView: UIView {
    private var buttons: [(String, UIButton, FavoriteBadgeView)] = []
    private var onSelect: ((String) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        let rows = stride(from: 0, to: FavoriteStyle.symbols.count, by: 6).map { start -> UIStackView in
            let names = FavoriteStyle.symbols[start..<min(start + 6, FavoriteStyle.symbols.count)]
            let views: [UIView] = names.map { name in
                let badge = FavoriteBadgeView(symbol: name, colorHex: 0x9E9E9E, size: 38)
                badge.isUserInteractionEnabled = false
                let button = ActionButton(nil)
                button.accessibilityLabel = name
                button.addSubview(badge)
                badge.translatesAutoresizingMaskIntoConstraints = false
                NSLayoutConstraint.activate([badge.centerXAnchor.constraint(equalTo: button.centerXAnchor),
                                             badge.centerYAnchor.constraint(equalTo: button.centerYAnchor)])
                button.size(height: 46)
                button.layer.cornerRadius = 22
                button.onTap = { [weak self] in self?.onSelect?(name) }
                buttons.append((name, button, badge))
                return button
            }
            let row = UIStackView(arrangedSubviews: views + (0..<(6 - views.count)).map { _ in UIView() })
            row.distribution = .fillEqually
            row.spacing = 8
            return row
        }
        let stack = UIStackView(arrangedSubviews: rows)
        stack.axis = .vertical
        stack.spacing = 10
        addSubview(stack)
        stack.pin(to: self, insets: UIEdgeInsets(top: 6, left: 0, bottom: 6, right: 0))
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(selected: String, colorHex: Int, onSelect: @escaping (String) -> Void) {
        self.onSelect = onSelect
        for (name, _, badge) in buttons {
            let isSelected = name == selected
            badge.set(symbol: name, colorHex: isSelected ? colorHex : 0x9E9E9E)
            badge.layer.borderWidth = 0
            badge.superview?.layer.borderWidth = 0
            badge.layer.shadowOpacity = 0
            if isSelected {
                badge.layer.borderColor = Theme.label.cgColor
                badge.layer.borderWidth = 2.5
            }
        }
    }
}

/** Farbkreise zur Auswahl. */
final class ColorDotRowView: UIView {
    private var dots: [(Int, UIButton)] = []
    private var onSelect: ((Int) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        let views: [UIView] = FavoriteStyle.colors.map { hex in
            let button = ActionButton(nil)
            button.backgroundColor = UIColor(hex: UInt32(hex))
            button.size(width: 28, height: 28)
            button.layer.cornerRadius = 14
            button.onTap = { [weak self] in self?.onSelect?(hex) }
            dots.append((hex, button))
            return button
        }
        let stack = UIStackView(arrangedSubviews: views)
        stack.spacing = 10
        addSubview(stack)
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(selected: Int, onSelect: @escaping (Int) -> Void) {
        self.onSelect = onSelect
        for (hex, button) in dots {
            button.layer.borderWidth = hex == selected ? 2.5 : 0
            button.layer.borderColor = Theme.label.cgColor
        }
    }
}

/** Waagerechte Reihe kleiner Knöpfe (z.B. vorhandene Gruppen). */
final class ChipsView: UIScrollView {
    var onSelect: ((String) -> Void)?

    init(titles: [String]) {
        super.init(frame: .zero)
        showsHorizontalScrollIndicator = false
        let stack = UIStackView(arrangedSubviews: titles.map { title in
            FilledButton(title, style: .bordered, font: Theme.font(.footnote)) { [weak self] in self?.onSelect?(title) }
        })
        stack.spacing = 8
        addSubview(stack)
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: contentLayoutGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: contentLayoutGuide.trailingAnchor),
            stack.topAnchor.constraint(equalTo: contentLayoutGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo: contentLayoutGuide.bottomAnchor),
            stack.heightAnchor.constraint(equalTo: frameLayoutGuide.heightAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }
}

/** Kopfzeile mit Plakette und Namensfeld. */
private func badgeNameRow(state: FavoriteStyleState, symbol: @escaping () -> String) -> FormRow {
    FormRow.custom(id: "badgeName", make: {
        let badge = FavoriteBadgeView(symbol: symbol(), colorHex: state.colorHex, size: 40)
        let field = UITextField()
        field.placeholder = L("Name")
        field.text = state.name
        field.font = Theme.font(.body)
        field.clearButtonMode = .whileEditing
        field.addAction { state.name = field.text ?? "" }
        return HStack([badge, field], spacing: 12)
    }, update: { view in
        guard let stack = view as? UIStackView else { return }
        (stack.arrangedSubviews.first as? FavoriteBadgeView)?.set(symbol: symbol(), colorHex: state.colorHex)
        (stack.arrangedSubviews.last as? UITextField)?.textColor = Theme.label
    })
}

extension UIControl {
    /** Handler für `.editingChanged`/`.valueChanged` ohne Target/Action-Methode. */
    func addAction(for events: UIControl.Event = [.editingChanged, .valueChanged], _ handler: @escaping () -> Void) {
        let target = ClosureTarget(handler)
        addTarget(target, action: #selector(ClosureTarget.fire), for: events)
        objc_setAssociatedObject(self, Unmanaged.passUnretained(target).toOpaque(), target, .OBJC_ASSOCIATION_RETAIN)
    }
}

private final class ClosureTarget: NSObject {
    let handler: () -> Void
    init(_ handler: @escaping () -> Void) { self.handler = handler }
    @objc func fire() { handler() }
}

// MARK: - Favorit speichern / bearbeiten

final class FavoriteNameViewController: FormViewController, SheetSizing {
    private let model: AppModel
    private let pending: AppModel.PendingFavorite
    private let state = FavoriteStyleState()
    private var asHome = false
    var preferredDetents: [SheetDetent] { [.medium, .large] }

    init(model: AppModel, pending: AppModel.PendingFavorite) {
        self.model = model
        self.pending = pending
        super.init(title: L("Favorit speichern"))
        state.name = pending.name
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: L("Abbrechen"), style: .plain, target: self, action: #selector(cancel))
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: L("Speichern"), style: .done, target: self, action: #selector(save))
        super.viewDidLoad()
    }

    private var effectiveSymbol: String { asHome && state.symbol == "star.fill" ? "house.fill" : state.symbol }

    override func makeSections() -> [FormSection] {
        [FormSection(id: "name", [
            badgeNameRow(state: state) { [weak self] in self?.effectiveSymbol ?? "star.fill" },
            FormRow.toggle(L("Als Zuhause festlegen"), isOn: Bind(get: { [weak self] in self?.asHome ?? false },
                                                                    set: { [weak self] in self?.asHome = $0; self?.reload() })),
        ])] + state.sections { [weak self] in self?.reload() }
    }

    @objc private func cancel() { dismiss(animated: true) }

    @objc private func save() {
        view.endEditing(true)
        model.confirmFavorite(name: state.name, point: pending.point, asHome: asHome, symbol: effectiveSymbol,
                              colorHex: state.colorHex, group: state.group)
        dismiss(animated: true)
    }
}

final class FavoriteEditViewController: FormViewController {
    private let favorite: Favorite
    private let state = FavoriteStyleState()
    private let onSave: () -> Void

    init(favorite: Favorite, onSave: @escaping () -> Void) {
        self.favorite = favorite
        self.onSave = onSave
        super.init(title: L("Favorit bearbeiten"))
        state.name = favorite.name
        state.symbol = favorite.displaySymbol
        state.colorHex = favorite.displayColorHex
        state.group = favorite.groupName ?? ""
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: L("Abbrechen"), style: .plain, target: self, action: #selector(cancel))
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: L("Speichern"), style: .done, target: self, action: #selector(save))
        super.viewDidLoad()
    }

    override func makeSections() -> [FormSection] {
        [FormSection(id: "name", [badgeNameRow(state: state) { [weak self] in self?.state.symbol ?? "star.fill" }])]
            + state.sections { [weak self] in self?.reload() }
    }

    @objc private func cancel() { dismiss(animated: true) }

    @objc private func save() {
        view.endEditing(true)
        var updated = favorite
        let trimmed = state.name.trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty { updated.name = trimmed }
        updated.symbol = state.symbol
        updated.colorHex = state.colorHex
        updated.group = state.group.trimmingCharacters(in: .whitespaces)
        FavoritesStore.update(updated)
        dismiss(animated: true)
        onSave()
    }
}

// MARK: - Favoriten & Routen

final class FavoritesViewController: FormViewController {
    private let model: AppModel
    private var favorites = FavoritesStore.list()
    private var savedRoutes = SavedRoutesStore.list()
    private lazy var calendar = CalendarTripsProvider(model: model) { [weak self] in self?.reload() }

    init(model: AppModel) {
        self.model = model
        super.init(title: L("Favoriten & Routen"))
    }

    required init?(coder: NSCoder) { fatalError() }

    /** Zuhause oben, dann Gruppen alphabetisch, zuletzt Favoriten ohne Gruppe. */
    private var favoriteSections: [(title: String?, items: [Favorite])] {
        let home = favorites.filter(\.isHome)
        let rest = favorites.filter { !$0.isHome }
        let grouped = Dictionary(grouping: rest.filter { $0.groupName != nil }) { $0.groupName! }
        var sections: [(String?, [Favorite])] = home.isEmpty ? [] : [(nil, home)]
        for name in grouped.keys.sorted(by: { $0.localizedCompare($1) == .orderedAscending }) {
            sections.append((name, grouped[name]!))
        }
        let ungrouped = rest.filter { $0.groupName == nil }
        if !ungrouped.isEmpty { sections.append((grouped.isEmpty ? nil : L("Ohne Gruppe"), ungrouped)) }
        return sections
    }

    private func edit(_ favorite: Favorite) {
        presentSheet(FavoriteEditViewController(favorite: favorite) { [weak self] in
            self?.favorites = FavoritesStore.list()
            self?.reload()
        })
    }

    override func makeSections() -> [FormSection] {
        var sections: [FormSection] = []
        if favorites.isEmpty {
            sections.append(FormSection(id: "empty", [FormRow.plain(L("Noch keine Favoriten gespeichert."), id: "noFav").with { $0.titleColor = Theme.secondaryLabel }]))
        }
        for (index, section) in favoriteSections.enumerated() {
            sections.append(FormSection(id: "fav\(index):\(section.title ?? "")", header: section.title, section.items.map { favorite in
                FormRow.custom(id: "fav:" + favorite.id, make: {
                    let badge = FavoriteBadgeView(symbol: favorite.displaySymbol, colorHex: favorite.displayColorHex)
                    return HStack([badge, makeLabel(favorite.name, lines: 0)], spacing: 12)
                }, update: { view in
                    ((view as? UIStackView)?.arrangedSubviews.last as? UILabel)?.textColor = Theme.label
                }).with { row in
                    row.onTap = { [weak self] in
                        self?.model.navigateToFavorite(favorite)
                        self?.dismiss(animated: true)
                    }
                    row.swipeActions = [.delete { [weak self] in
                        FavoritesStore.remove(id: favorite.id)
                        self?.favorites = FavoritesStore.list()
                        self?.reload()
                    }]
                    row.leadingSwipeActions = [FormSwipeAction(title: L("Bearbeiten"), color: Theme.blue, destructive: false) { [weak self] in self?.edit(favorite) }]
                    row.onLongPress = { [weak self] in self?.edit(favorite) }
                }
            }))
        }

        if model.settings.placeListsEnabled {
            sections.append(FormSection(id: "placeLists", [
                FormRow.link(L("Listen"), icon: FormIcon("list.bullet.rectangle.fill", SysColor.teal)) { [weak self] in
                    self.map { PlaceListsViewController(model: $0.model) }
                },
            ]))
        }
        if model.settings.calendarTrips {
            sections.append(calendar.section())
        }

        sections.append(FormSection(id: "new", header: L("Neuen Favoriten speichern"), [
            FormRow.button(L("Aktuelle Position")) { [weak self] in
                self?.dismiss(animated: true)
                self?.model.saveCurrentPositionAsFavorite()
            }.labelIcon("location"),
            FormRow.button(L("Auf der Karte wählen")) { [weak self] in
                self?.model.pickingFavoriteLocation = true
                self?.dismiss(animated: true)
            }.labelIcon("hand.tap"),
            FormRow.plain(L("Tipp: Über den Stern neben einem Suchergebnis lässt sich auch eine Adresse speichern."), id: "tip").with {
                $0.titleFont = Theme.font(.footnote)
                $0.titleColor = Theme.secondaryLabel
            },
        ]))

        var routeRows: [FormRow] = []
        if savedRoutes.isEmpty {
            routeRows.append(FormRow.plain(L("Noch keine Routen gespeichert."), id: "noRoutes").with { $0.titleColor = Theme.secondaryLabel })
        }
        for saved in savedRoutes {
            let detail = saved.isTour ? L("GPX-Tour") : saved.stops.count == 1 ? L("1 Ziel") : L("%lld Ziele", saved.stops.count)
            routeRows.append(FormRow.custom(id: "route:" + saved.id, make: {
                let label = IconLabel(saved.name, icon: saved.isTour ? "point.topleft.down.curvedto.point.bottomright.up" : "signpost.right.fill", spacing: 12)
                label.icon.size(width: 20)
                let sub = makeLabel(detail, font: Theme.font(.caption1), color: Theme.secondaryLabel)
                return VStack([label, sub.padded(UIEdgeInsets(top: 0, left: 32, bottom: 0, right: 0))], spacing: 2)
            }, update: { view in
                ((view as? UIStackView)?.arrangedSubviews.first as? IconLabel)?.setColor(Theme.label)
                (view as? UIStackView)?.arrangedSubviews.first?.subviews.first?.subviews.first?.tintColor = Theme.tint
            }).with { row in
                row.onTap = { [weak self] in
                    self?.model.loadSavedRoute(saved)
                    self?.dismiss(animated: true)
                }
                row.swipeActions = [.delete { [weak self] in
                    SavedRoutesStore.remove(id: saved.id)
                    self?.savedRoutes = SavedRoutesStore.list()
                    self?.reload()
                }]
            })
        }
        if !model.waypoints.isEmpty {
            routeRows.append(FormRow.button(L("Aktuelle Route speichern")) { [weak self] in self?.saveRoute() }.labelIcon("bookmark"))
        }
        routeRows.append(FormRow.button(L("GPX-Tour importieren")) { [weak self] in self?.importGPX() }.labelIcon("doc.badge.plus"))
        sections.append(FormSection(id: "routes", header: L("Gespeicherte Routen & Touren"),
                                    footer: L("GPX-Touren aus Komoot, Strava, Outdooractive & Co. werden mit Ansagen abgefahren; die Originalspur erscheint gestrichelt auf der Karte."),
                                    routeRows))
        sections.append(FormSection(id: "backup", header: L("Favoriten sichern"), [
            FormRow.button(L("Exportieren")) { [weak self] in self?.exportFavorites() }.labelIcon("square.and.arrow.up"),
            FormRow.button(L("Importieren")) { [weak self] in self?.importFavorites() }.labelIcon("square.and.arrow.down"),
        ]))
        return sections
    }

    private func saveRoute() {
        let name = model.activeTour?.name ?? (model.waypoints.last?.label.components(separatedBy: ",").first ?? "")
        askText(L("Route speichern"), message: nil, placeholder: L("Name"), initial: name, action: L("Speichern")) { [weak self] text in
            self?.model.saveCurrentRoute(name: text)
            self?.savedRoutes = SavedRoutesStore.list()
            self?.reload()
        }
    }

    private func importGPX() {
        FilePicker.open(types: FilePicker.Types.gpx, from: self) { [weak self] data, fileName in
            guard let self = self else { return }
            guard let data = data else {
                self.model.showToast(L("Datei konnte nicht gelesen werden."))
                return
            }
            if self.model.importGPX(data, fileName: fileName) {
                self.dismiss(animated: true)
            } else {
                self.model.showToast(L("Keine GPX-Tour mit Wegpunkten gefunden."))
            }
        }
    }

    private func exportFavorites() {
        FilePicker.export(FavoritesStore.exportJson(), fileName: "osmnav_favoriten.json", from: self) { [weak self] ok in
            if ok { self?.model.showToast(L("Favoriten exportiert.")) }
        }
    }

    private func importFavorites() {
        FilePicker.open(types: FilePicker.Types.json, from: self) { [weak self] data, _ in
            guard let self = self else { return }
            guard let data = data else {
                self.model.showToast(L("Datei konnte nicht gelesen werden."))
                return
            }
            if let count = try? FavoritesStore.importJson(data) {
                self.favorites = FavoritesStore.list()
                self.reload()
                self.model.showToast(L("%lld Favoriten importiert.", count))
            } else {
                self.model.showToast(L("Import fehlgeschlagen."))
            }
        }
    }
}

extension FormRow {
    /** Symbol vor dem Titel in der Textfarbe (`Label(…, systemImage:)` in einer Liste). */
    @discardableResult
    func labelIcon(_ symbol: String) -> FormRow {
        icon = FormIcon(symbol, .clear, foreground: Theme.tint)
        return self
    }
}

/** Termine der nächsten 48 Stunden mit Ort — Tippen setzt das Ziel und plant die Ankunft zum Terminbeginn. */
final class CalendarTripsProvider {
    private let model: AppModel
    private let changed: () -> Void
    private var trips: [CalendarTrip] = []
    private var access = DeparturePlanner.hasCalendarAccess
    private var loaded = false

    init(model: AppModel, changed: @escaping () -> Void) {
        self.model = model
        self.changed = changed
    }

    func section() -> FormSection {
        if access && !loaded {
            loaded = true
            trips = DeparturePlanner.upcomingTrips()
        }
        var rows: [FormRow] = []
        if !access {
            rows.append(FormRow.button(L("Kalender-Termine anzeigen")) { [weak self] in
                Job.run {
                    let granted = DeparturePlanner.requestCalendarAccess()
                    let trips = DeparturePlanner.upcomingTrips()
                    DispatchQueue.main.async {
                        self?.access = granted
                        self?.trips = trips
                        self?.loaded = true
                        self?.changed()
                    }
                }
            }.labelIcon("calendar"))
        } else if trips.isEmpty {
            rows.append(FormRow.plain(L("Keine Termine mit Ort in den nächsten 48 Stunden."), id: "noTrips").with { $0.titleColor = Theme.secondaryLabel })
        }
        for trip in trips {
            let row = FormRow.button(trip.title, id: "trip:" + trip.id, role: .plain) { [weak self] in self?.model.planTrip(trip) }
            row.titleFont = Theme.font(.subheadline, .semibold)
            row.subtitle = Fmt.smart(trip.start) + "\n" + trip.location
            row.subtitleLines = 2
            row.subtitleColor = Theme.secondaryLabel
            rows.append(row)
        }
        return FormSection(id: "calendar", header: L("Aus dem Kalender"),
                           footer: L("Termine mit Ort: Tippen setzt das Ziel und plant die Ankunft zum Terminbeginn."), rows)
    }
}

// MARK: - In der Nähe

final class NearbyViewController: FormViewController {
    private let model: AppModel

    init(model: AppModel) {
        self.model = model
        super.init(title: L("In der Nähe suchen"))
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: L("Abbrechen"), style: .plain, target: self, action: #selector(cancel))
        doneButtonAllowed = false
        super.viewDidLoad()
    }

    @objc private func cancel() { dismiss(animated: true) }

    override func makeSections() -> [FormSection] {
        [FormSection(id: "categories", NearbyCategory.allCases.map { category in
            FormRow.button(category.label, id: category.rawValue, role: .plain) { [weak self] in
                self?.model.searchNearby(category)
                self?.dismiss(animated: true)
            }.labelIcon(category.symbol)
        })]
    }
}

// MARK: - Fahrtenbuch

final class TripHistoryViewController: FormViewController {
    private let model: AppModel
    private var trips = TripHistoryStore.list()
    private lazy var stats = TripStatsState()

    init(model: AppModel) {
        self.model = model
        super.init(title: L("Fahrtenbuch"))
    }

    required init?(coder: NSCoder) { fatalError() }

    /** „8. Okt. 2026, 17:42 · 12,3 km · 18 Min. · Ø 41 km/h“ */
    static func summary(_ trip: Trip) -> String {
        var parts = [Fmt.dateTime(trip.timestamp),
                     FormatUtils.formatDistance(trip.drivenMeters ?? trip.distanceMeters),
                     FormatUtils.formatDuration(trip.durationSeconds)]
        if let avg = trip.averageKmh { parts.append("Ø \(Int(avg.rounded())) km/h") }
        return parts.joined(separator: " · ")
    }

    override func viewDidLoad() {
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: L("Alle löschen"), style: .plain, target: self, action: #selector(clearAll))
        super.viewDidLoad()
    }

    override func reload() {
        navigationItem.leftBarButtonItem?.isEnabled = !trips.isEmpty
        navigationItem.leftBarButtonItem?.tintColor = Theme.red
        super.reload()
    }

    @objc private func clearAll() {
        confirm(L("Alle Fahrten löschen?"), action: L("Alle löschen")) { [weak self] in
            TripHistoryStore.clear()
            self?.trips = []
            self?.reload()
        }
    }

    override func makeSections() -> [FormSection] {
        var sections: [FormSection] = []
        if !trips.isEmpty {
            sections += stats.sections(trips: trips) { [weak self] in self?.reload() }
            if model.settings.yearReview {
                sections.append(FormSection(id: "yearReview", [
                    FormRow.link(L("Jahresrückblick"), icon: FormIcon("sparkles", SysColor.purple)) { [weak self] in
                        self.map { YearReviewViewController(trips: $0.trips) }
                    },
                ]))
            }
        }
        let s = model.settings
        var extras: [FormRow] = []
        if !trips.isEmpty, s.badges { extras.append(FormRow.link(L("Reise-Abzeichen"), icon: FormIcon("rosette", SysColor.orange)) { BadgesViewController() }) }
        if !trips.isEmpty, s.drivingStyle, s.drivingStyleWeeks {
            extras.append(FormRow.link(L("Fahrstil"), icon: FormIcon("gauge.medium", SysColor.green)) { [weak self] in
                self.map { DrivingStyleWeeksViewController(trips: $0.trips) }
            })
        }
        if s.plateGame {
            extras.append(FormRow.link(L("Kennzeichen-Spiel"), icon: FormIcon("rectangle.and.text.magnifyingglass", SysColor.blue)) { [weak self] in
                self.map { PlateGameViewController(model: $0.model) }
            })
        }
        if !extras.isEmpty { sections.append(FormSection(id: "extras", extras)) }
        if trips.isEmpty {
            sections.append(FormSection(id: "empty", [FormRow.plain(L("Noch keine Fahrten. Fahrten werden nur bei tatsächlicher Ankunft gespeichert — mit Strecke, wenn „Strecke aufzeichnen“ an ist (Einstellungen → Navigation)."), id: "none").with { $0.titleColor = Theme.secondaryLabel }]))
            return sections
        }
        sections.append(FormSection(id: "trips", header: L("Fahrten"), trips.map { trip in
            let row = FormRow.link(trip.destinationName, id: "trip:" + trip.id) { [weak self] in
                guard let self = self else { return nil }
                return TripDetailViewController(trip: trip, model: self.model)
            }
            row.titleFont = Theme.font(.headline)
            row.subtitle = Self.summary(trip)
            row.subtitleColor = Theme.secondaryLabel
            if trip.hasTrack == true {
                row.trailingView(key: "track") {
                    makeIcon("point.topleft.down.curvedto.point.bottomright.up", size: 11, color: Theme.secondaryLabel)
                }
            }
            row.swipeActions = [.delete { [weak self] in
                TripHistoryStore.remove(id: trip.id)
                self?.trips = TripHistoryStore.list()
                self?.reload()
            }]
            return row
        }))
        return sections
    }
}
