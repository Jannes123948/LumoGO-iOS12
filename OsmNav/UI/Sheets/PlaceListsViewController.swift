import UIKit

/** Eigene Listen („Urlaub 2027“): Orte sammeln, ordnen, Route durch alle. */
final class PlaceListsViewController: FormViewController {
    private let model: AppModel

    init(model: AppModel) {
        self.model = model
        super.init(title: L("Listen"))
    }

    required init?(coder: NSCoder) { fatalError() }

    override func makeSections() -> [FormSection] {
        let lists = PlaceListStore.list()
        var rows: [FormRow] = []
        if lists.isEmpty {
            rows.append(FormRow.plain(L("Noch keine Listen. Sammle hier Orte, zum Beispiel für den Urlaub, und fahre sie mit einer Route ab."), id: "none").with {
                $0.titleColor = Theme.secondaryLabel
            })
        }
        for list in lists {
            let row = FormRow.link(list.name, id: "list:" + list.id, subtitle: L("%lld Orte", list.places.count)) { [weak self] in
                guard let self = self else { return nil }
                return PlaceListDetailViewController(list: list, model: self.model)
            }
            row.swipeActions = [.delete { [weak self] in
                PlaceListStore.remove(id: list.id)
                self?.reload()
            }]
            rows.append(row)
        }
        return [
            FormSection(id: "lists", rows),
            FormSection(id: "new", [FormRow.button(L("Neue Liste")) { [weak self] in self?.create() }.labelIcon("plus")]),
        ]
    }

    private func create() {
        askText(L("Neue Liste"), message: nil, placeholder: L("Name"), action: L("Anlegen")) { [weak self] text in
            let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
            PlaceListStore.save(PlaceList(id: UUID().uuidString, name: name.isEmpty ? L("Neue Liste") : name, places: [], createdAt: Date()))
            self?.reload()
        }
    }
}

final class PlaceListDetailViewController: FormViewController {
    private let model: AppModel
    private var list: PlaceList

    init(list: PlaceList, model: AppModel) {
        self.list = list
        self.model = model
        super.init(title: list.name)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func makeSections() -> [FormSection] {
        var sections: [FormSection] = []
        if !list.places.isEmpty {
            sections.append(FormSection(id: "route", [FormRow.button(L("Route durch alle Orte")) { [weak self] in
                guard let self = self else { return }
                let list = self.list
                self.dismiss(animated: true)
                self.model.loadPlaceList(list)
            }.labelIcon("arrow.triangle.turn.up.right.diamond.fill")]))
        }
        var rows: [FormRow] = list.places.enumerated().map { index, place in
            FormRow.button(place.label, id: "place:\(index)", role: .plain) { [weak self] in self?.placeMenu(index) }.with { row in
                row.swipeActions = [.delete { [weak self] in self?.change { $0.places.remove(at: index) } }]
            }
        }
        if rows.isEmpty { rows.append(FormRow.plain(L("Noch keine Orte."), id: "none").with { $0.titleColor = Theme.secondaryLabel }) }
        sections.append(FormSection(id: "places", header: L("Orte"), rows))

        var add: [FormRow] = []
        if !model.waypoints.isEmpty {
            add.append(FormRow.button(L("Aktuelle Ziele hinzufügen")) { [weak self] in
                guard let self = self else { return }
                self.add(self.model.waypoints.map { SavedStop(label: $0.label, lat: $0.point.latitude, lon: $0.point.longitude) })
            }.labelIcon("mappin.circle.fill"))
        }
        if model.currentPosition != nil {
            add.append(FormRow.button(L("Aktueller Standort")) { [weak self] in
                guard let self = self, let here = self.model.currentPosition else { return }
                self.add([SavedStop(label: L("Standort vom %@", Fmt.dateTime(Date())), lat: here.latitude, lon: here.longitude)])
            }.labelIcon("location.fill"))
        }
        if !FavoritesStore.list().isEmpty {
            add.append(FormRow.button(L("Aus Favoriten")) { [weak self] in self?.pickFavorite() }.labelIcon("star.fill"))
        }
        sections.append(FormSection(id: "add", header: L("Hinzufügen"),
                                    footer: L("Andere Orte: in der Suche oder auf der Karte als Ziel wählen, dann hier „Aktuelle Ziele hinzufügen“."), add))
        sections.append(FormSection(id: "rename", [FormRow.button(L("Liste umbenennen")) { [weak self] in self?.rename() }.labelIcon("pencil")]))
        return sections
    }

    /** Verschieben über das Menü: Ziehgriffe würden das Antippen der Zeilen sperren. */
    private func placeMenu(_ index: Int) {
        guard list.places.indices.contains(index) else { return }
        let place = list.places[index]
        presentActionSheet(makeMenu(place.label, [
            menuAction(L("Auf der Karte zeigen")) { [weak self] in
                self?.dismiss(animated: true)
                self?.model.showPlace(place)
            },
            index > 0 ? menuAction(L("Nach oben")) { [weak self] in self?.change { $0.places.swapAt(index, index - 1) } } : nil,
            index < list.places.count - 1 ? menuAction(L("Nach unten")) { [weak self] in self?.change { $0.places.swapAt(index, index + 1) } } : nil,
            menuAction(L("Löschen"), destructive: true) { [weak self] in self?.change { $0.places.remove(at: index) } },
        ]))
    }

    private func pickFavorite() {
        presentActionSheet(makeMenu(FavoritesStore.list().map { favorite in
            menuAction(favorite.name) { [weak self] in
                self?.add([SavedStop(label: favorite.name, lat: favorite.point.latitude, lon: favorite.point.longitude)])
            }
        }))
    }

    private func rename() {
        askText(L("Liste umbenennen"), message: nil, placeholder: L("Name"), initial: list.name, action: L("Speichern")) { [weak self] text in
            let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return }
            self?.change { $0.name = name }
            self?.title = name
        }
    }

    private func add(_ places: [SavedStop]) {
        let known = Set(list.places)
        change { $0.places.append(contentsOf: places.filter { !known.contains($0) }) }
    }

    private func change(_ edit: (inout PlaceList) -> Void) {
        edit(&list)
        PlaceListStore.save(list)
        reload()
    }
}
