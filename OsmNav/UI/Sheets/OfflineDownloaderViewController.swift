import UIKit

/**
 * Offline-Karten im neuen Design (Beta, Einstellungen → Offline → „Neues Design (Beta)“):
 * Speicherübersicht oben, darunter „Neues Gebiet“ (Suche, Karte, aktueller Ausschnitt) mit
 * Detail-Stufen und Größenschätzung, dann je Paket eine Karte mit Fortschritt, Restzeit, Tempo und
 * dem Stand von Karte, Suche und Routing. Gleiche Technik wie [OfflineMapsViewController].
 *
 * Aktualisiert wird in place (Karten bleiben stehen, nur Texte/Balken ändern sich) — der Manager
 * meldet Fortschritt höchstens ≈ 3× pro Sekunde.
 */
final class OfflineDownloaderViewController: UIViewController {
    private let model: AppModel
    private let manager = OfflineMapsManager.shared

    private let scroll = UIScrollView()
    private let stack = VStack([], spacing: 18)

    // Speicher
    private let storageCard = DownloaderCard()
    private let storageValue = makeLabel("", font: Theme.system(30, .bold, rounded: true))
    private let storageCaption = WrapLabel()
    private let storageBar = StorageBarView()
    private let legend = HStack([], spacing: 12)
    private let activeLine = IconLabel("", icon: "arrow.down.circle.fill", font: Theme.font(.footnote, .semibold), spacing: 6)

    // Neues Gebiet
    private let areaCard = DownloaderCard()
    private let field = UITextField()
    private let fieldBox = UIView()
    private let spinner = UIActivityIndicatorView(style: .gray)
    private let resultsStack = VStack([], spacing: 0)
    private lazy var pickTile = ActionTile(L("Auf der Karte wählen"), icon: "square.dashed") { [weak self] in self?.showAreaPicker() }
    private lazy var viewportTile = ActionTile(L("Aktueller Ausschnitt"), icon: "viewfinder") { [weak self] in self?.useViewport() }

    // Auswahl
    private let selectionCard = DownloaderCard()
    private let nameField = UITextField()
    private let nameBox = UIView()
    private let areaLabel = IconLabel("", icon: "square.dashed", font: Theme.font(.subheadline, .semibold), spacing: 6)
    private let zoomControl = UISegmentedControl(items: [L("Übersicht"), L("Standard"), L("Detail"), L("Navi")])
    private let zoomHint = WrapLabel()
    private let estimateLabel = makeLabel("", font: Theme.system(22, .bold, rounded: true))
    private let estimateCaption = WrapLabel()
    private let warningLabel = WrapLabel()
    private lazy var downloadButton = FilledButton(L("Herunterladen"), icon: "arrow.down.circle.fill", large: true) { [weak self] in self?.startDownload() }
    private lazy var adjustButton = ActionButton(L("Bereich anpassen"), icon: "square.dashed", font: Theme.font(.subheadline)) { [weak self] in self?.showAreaPicker() }
    private lazy var clearButton = ActionButton(nil, icon: "xmark.circle.fill", font: Theme.font(.title3)) { [weak self] in self?.clearSelection() }
    private let afterHint = WrapLabel()

    // Pakete
    private let packsHeader = makeLabel(L("Deine Pakete"), font: Theme.font(.title3, .bold))
    private let packsStack = VStack([], spacing: 12)
    private let emptyView = DownloaderCard()
    private let emptyLabel = WrapLabel()
    private var packCards: [String: PackCardView] = [:]
    private var shownOrder: [String] = []
    private var dataSizes: [String: (key: String, search: Int64, routing: Int64)] = [:]

    // Zustand
    private var query = ""
    private var results: [SearchResult] = []
    private var shownResults: [String] = []
    private var searching = false
    private var selectedName = ""
    private var selectedBox: BoundingBox?
    private var preset = ZoomPreset.standard
    private var messageShown = false
    /** Titel und graue Symbole für den Farbwechsel hell/dunkel. */
    private var titleLabels: [UILabel] = []
    private var grayIcons: [UIImageView] = []
    private var tintIcons: [UIImageView] = []

    private static let presets: [ZoomPreset] = [.overview, .standard, .detailed, .navigation]
    private static let tileWarning = 300_000

    init(model: AppModel) {
        self.model = model
        super.init(nibName: nil, bundle: nil)
        title = L("Offline-Karten")
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        if navigationController?.viewControllers.first === self {
            navigationItem.rightBarButtonItem = UIBarButtonItem(title: L("Fertig"), style: .done, target: self, action: #selector(doneTapped))
        }
        scroll.alwaysBounceVertical = true
        scroll.keyboardDismissMode = .onDrag
        view.addSubview(scroll)
        scroll.pin(to: view)
        scroll.addSubview(stack)
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: scroll.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: scroll.bottomAnchor, constant: -24),
            stack.leadingAnchor.constraint(equalTo: scroll.leadingAnchor, constant: 16),
            stack.widthAnchor.constraint(equalTo: scroll.widthAnchor, constant: -32),
        ])
        buildStorage()
        buildArea()
        buildSelection()
        emptyLabel.text = L("Noch keine Offline-Karten. Oben ein Gebiet suchen oder auf der Karte wählen — danach gehen Karte, Suche und Routing auch ohne Internet.")
        emptyLabel.font = Theme.font(.subheadline)
        emptyLabel.textAlignment = .center
        let emptyIcon = makeIcon("map.fill", size: 34, weight: .semibold)
        tintIcons.append(emptyIcon)
        emptyView.content.addArrangedSubview(emptyIcon)
        emptyView.content.addArrangedSubview(emptyLabel)
        emptyView.content.alignment = .center
        stack.addArrangedSubview(storageCard)
        stack.addArrangedSubview(areaCard)
        stack.addArrangedSubview(selectionCard)
        stack.addArrangedSubview(packsHeader)
        stack.addArrangedSubview(emptyView)
        stack.addArrangedSubview(packsStack)
        stack.setCustomSpacing(10, after: packsHeader)

        NotificationCenter.default.addObserver(self, selector: #selector(keyboardChanged(_:)), name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(reload), name: Theme.didChange, object: nil)
        Changes.observe(self) { [weak self] in self?.reload() }
        manager.refresh()
        reload()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reload()
    }

    @objc private func doneTapped() {
        view.endEditing(true)
        dismiss(animated: true)
    }

    // MARK: Aufbau

    private func buildStorage() {
        let title = makeLabel(L("Speicher"), font: Theme.font(.subheadline, .semibold))
        titleLabels.append(title)
        storageCaption.font = Theme.font(.footnote)
        storageBar.size(height: 10)
        activeLine.label.numberOfLines = 0
        activeLine.label.preferredMaxLayoutWidth = UIScreen.main.bounds.width - 32 - 32 - 24
        storageCard.content.addArrangedSubview(title)
        storageCard.content.addArrangedSubview(storageValue)
        storageCard.content.addArrangedSubview(storageCaption)
        storageCard.content.addArrangedSubview(storageBar)
        storageCard.content.addArrangedSubview(legend)
        storageCard.content.addArrangedSubview(activeLine)
        storageCard.content.setCustomSpacing(0, after: title)
        storageCard.content.setCustomSpacing(2, after: storageValue)
        storageCard.content.setCustomSpacing(12, after: storageCaption)
    }

    private func buildArea() {
        let title = makeLabel(L("Neues Gebiet"), font: Theme.font(.title3, .bold))
        titleLabels.append(title)
        field.placeholder = L("Stadt, Landkreis, Bundesland …")
        field.returnKeyType = .search
        field.font = Theme.font(.body)
        field.clearButtonMode = .whileEditing
        field.addAction(for: .editingChanged) { [weak self] in self?.query = self?.field.text ?? "" }
        field.addAction(for: .editingDidEndOnExit) { [weak self] in self?.search() }
        spinner.hidesWhenStopped = true
        let glass = makeIcon("magnifyingglass", size: 16, weight: .semibold)
        grayIcons.append(glass)
        let row = HStack([glass, field, spinner], spacing: 8)
        fieldBox.addSubview(row)
        row.pin(to: fieldBox, insets: UIEdgeInsets(top: 10, left: 12, bottom: 10, right: 12))
        fieldBox.layer.cornerRadius = 12
        let tiles = HStack([pickTile, viewportTile], spacing: 10, alignment: .fill)
        tiles.distribution = .fillEqually
        areaCard.content.addArrangedSubview(title)
        areaCard.content.addArrangedSubview(fieldBox)
        areaCard.content.addArrangedSubview(resultsStack)
        areaCard.content.addArrangedSubview(tiles)
    }

    private func buildSelection() {
        nameField.font = Theme.font(.headline)
        nameField.placeholder = L("Name")
        nameField.clearButtonMode = .whileEditing
        nameField.returnKeyType = .done
        nameField.addAction(for: .editingChanged) { [weak self] in self?.selectedName = self?.nameField.text ?? "" }
        nameField.addAction(for: .editingDidEndOnExit) { [weak self] in self?.nameField.resignFirstResponder() }
        let pencil = makeIcon("pencil", size: 15, weight: .semibold)
        grayIcons.append(pencil)
        let nameRow = HStack([pencil, nameField], spacing: 8)
        nameBox.addSubview(nameRow)
        nameRow.pin(to: nameBox, insets: UIEdgeInsets(top: 10, left: 12, bottom: 10, right: 12))
        nameBox.layer.cornerRadius = 12
        clearButton.setContentHuggingPriority(.required, for: .horizontal)
        let selectionTitle = makeLabel(L("Auswahl"), font: Theme.font(.title3, .bold))
        titleLabels.append(selectionTitle)
        let titleRow = HStack([selectionTitle, Spacer(), clearButton], spacing: 8)
        adjustButton.contentHorizontalAlignment = .leading
        zoomControl.addAction(for: .valueChanged) { [weak self] in
            guard let self = self else { return }
            self.preset = Self.presets[max(0, self.zoomControl.selectedSegmentIndex)]
            self.reload()
        }
        zoomHint.font = Theme.font(.footnote)
        estimateCaption.font = Theme.font(.footnote)
        warningLabel.font = Theme.font(.footnote)
        warningLabel.text = L("Sehr großes Paket — der kostenlose Kachelserver kann dabei hängen bleiben. Bereich verkleinern oder eine kleinere Detail-Stufe wählen.")
        afterHint.font = Theme.font(.caption1)
        afterHint.text = L("Danach werden Suchdaten und Straßennetz automatisch geladen. Mehrere Pakete laden nacheinander. Die App muss offen bleiben — sonst pausiert iOS den Download.")
        let detailTitle = makeLabel(L("Detail-Stufe"), font: Theme.font(.subheadline, .semibold))
        titleLabels.append(detailTitle)
        selectionCard.content.addArrangedSubview(titleRow)
        selectionCard.content.addArrangedSubview(nameBox)
        selectionCard.content.addArrangedSubview(areaLabel)
        selectionCard.content.addArrangedSubview(adjustButton)
        selectionCard.content.addArrangedSubview(detailTitle)
        selectionCard.content.addArrangedSubview(zoomControl)
        selectionCard.content.addArrangedSubview(zoomHint)
        selectionCard.content.addArrangedSubview(estimateLabel)
        selectionCard.content.addArrangedSubview(estimateCaption)
        selectionCard.content.addArrangedSubview(warningLabel)
        selectionCard.content.addArrangedSubview(downloadButton)
        selectionCard.content.addArrangedSubview(afterHint)
        selectionCard.content.setCustomSpacing(2, after: adjustButton)
        selectionCard.content.setCustomSpacing(4, after: detailTitle)
        selectionCard.content.setCustomSpacing(0, after: estimateLabel)
    }

    // MARK: Aktualisieren

    @objc private func reload() {
        guard isViewLoaded else { return }
        applyTheme()
        updateStorage()
        updateArea()
        updateSelection()
        updatePacks()
        if let message = manager.lastMessage, !messageShown, view.window != nil {
            messageShown = true
            showAlert(L("Offline-Karten"), message: message) { [weak self] in
                self?.manager.lastMessage = nil
                self?.messageShown = false
            }
        }
    }

    private func applyTheme() {
        view.backgroundColor = Theme.groupedBackground
        scroll.indicatorStyle = Theme.isDark ? .white : .default
        for card in [storageCard, areaCard, selectionCard, emptyView] { card.applyTheme() }
        for label in [storageValue, packsHeader, estimateLabel] { label.textColor = Theme.label }
        for label in [storageCaption, zoomHint, estimateCaption, afterHint, emptyLabel] { label.textColor = Theme.secondaryLabel }
        warningLabel.textColor = Theme.red
        for box in [fieldBox, nameBox] { box.backgroundColor = Theme.fill }
        for textField in [field, nameField] {
            textField.textColor = Theme.label
            textField.tintColor = Theme.tint
            textField.keyboardAppearance = Theme.isDark ? .dark : .light
        }
        spinner.color = Theme.secondaryLabel
        zoomControl.tintColor = Theme.tint
        adjustButton.tintColor = Theme.tint
        clearButton.tintColor = Theme.secondaryLabel
        titleLabels.forEach { $0.textColor = Theme.label }
        grayIcons.forEach { $0.tintColor = Theme.secondaryLabel }
        tintIcons.forEach { $0.tintColor = Theme.tint }
        pickTile.applyTheme()
        viewportTile.applyTheme()
    }

    private func updateStorage() {
        var mapBytes: Int64 = 0, searchBytes: Int64 = 0, routingBytes: Int64 = 0
        for pack in manager.packs {
            mapBytes += Int64(pack.bytes)
            let sizes = dataSize(pack)
            searchBytes += sizes.search
            routingBytes += sizes.routing
        }
        let total = mapBytes + searchBytes + routingBytes
        storageValue.text = ByteCountFormatter.string(fromByteCount: total, countStyle: .file)
        let freeBytes = Self.freeSpace()
        var caption = manager.packs.count == 1 ? L("1 Paket") : L("%lld Pakete", manager.packs.count)
        if let free = freeBytes {
            caption += " · " + L("%@ frei auf dem iPhone", ByteCountFormatter.string(fromByteCount: free, countStyle: .file))
        }
        storageCaption.text = caption
        let colors = [Theme.blue, SysColor.purple, SysColor.orange]
        let parts = [Double(mapBytes), Double(searchBytes), Double(routingBytes)]
        let free = Double(freeBytes ?? 0)
        storageBar.set(values: parts, colors: colors, total: max(Double(total) + free, 1), track: Theme.fill)
        legend.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (name, color, bytes) in [(L("Karte"), colors[0], mapBytes), (L("Suche"), colors[1], searchBytes), (L("Routing"), colors[2], routingBytes)] {
            let dot = UIView()
            dot.backgroundColor = color
            dot.layer.cornerRadius = 4
            dot.size(width: 8, height: 8)
            let label = makeLabel("\(name) \(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))", font: Theme.font(.caption1), color: Theme.secondaryLabel)
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.7
            legend.addArrangedSubview(HStack([dot, label], spacing: 4))
        }
        legend.addArrangedSubview(Spacer())

        if let active = manager.packs.first(where: { $0.isActive && !$0.isComplete }) {
            var text = L("Lädt „%@“ · %lld %%", active.context.name, Int((active.fraction * 100).rounded(.down)))
            if let eta = manager.remainingSeconds(active) { text += " · " + Self.remainingText(eta) }
            let queued = manager.packs.filter { manager.isQueued($0.id) }.count
            if queued > 0 { text += " · " + L("%lld warten", queued) }
            activeLine.set(text, icon: "arrow.down.circle.fill")
            activeLine.setColor(Theme.tint)
            activeLine.isHidden = false
        } else if let id = manager.routingProgress.keys.first ?? manager.searchFraction.keys.first,
                  let pack = manager.packs.first(where: { $0.id == id }) {
            activeLine.set(L("Suche & Routing für „%@“ werden gebaut …", pack.context.name), icon: "point.3.connected.trianglepath.dotted")
            activeLine.setColor(Theme.tint)
            activeLine.isHidden = false
        } else {
            activeLine.isHidden = true
        }
    }

    private func updateArea() {
        spinner.isHidden = !searching
        if searching { spinner.startAnimating() } else { spinner.stopAnimating() }
        if !field.isFirstResponder, field.text != query { field.text = query }
        let ids = results.filter { $0.boundingBox != nil }.map(\.id)
        guard ids != shownResults else { return }
        shownResults = ids
        resultsStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for result in results where result.boundingBox != nil {
            let parts = result.displayName.components(separatedBy: ",")
            let row = ResultRow(title: parts.first ?? result.displayName,
                                subtitle: parts.dropFirst().map { $0.trimmingCharacters(in: .whitespaces) }.prefix(3).joined(separator: ", ")) { [weak self] in
                self?.select(name: parts.first ?? result.displayName, box: result.boundingBox)
            }
            resultsStack.addArrangedSubview(row)
        }
    }

    private func updateSelection() {
        guard let box = selectedBox else {
            selectionCard.isHidden = true
            return
        }
        selectionCard.isHidden = false
        if !nameField.isFirstResponder, nameField.text != selectedName { nameField.text = selectedName }
        areaLabel.set(Self.areaText(box), icon: "square.dashed")
        areaLabel.setColor(Theme.label)
        zoomControl.selectedSegmentIndex = Self.presets.firstIndex(of: preset) ?? 1
        let range = preset.range ?? 6...12
        zoomHint.text = Self.presetHint(preset, range)
        let tiles = TileMath.tileCount(box, minZoom: range.lowerBound, maxZoom: range.upperBound)
        let bytes = Double(tiles) * manager.averageBytesPerTile
        estimateLabel.text = L("ca. %@", ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file))
        estimateLabel.textColor = tiles > Self.tileWarning ? Theme.red : Theme.label
        estimateCaption.text = L("≈ %@ Kacheln · Zoom %lld–%lld", Fmt.number(tiles), range.lowerBound, range.upperBound)
        warningLabel.isHidden = tiles <= Self.tileWarning
        downloadButton.isEnabled = tiles > 0
    }

    private func updatePacks() {
        let packs = manager.packs
        emptyView.isHidden = !packs.isEmpty
        let order = packs.map(\.id)
        if order != shownOrder {
            shownOrder = order
            packsStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
            packCards = packCards.filter { order.contains($0.key) }
            for pack in packs {
                let card = packCards[pack.id] ?? PackCardView()
                packCards[pack.id] = card
                packsStack.addArrangedSubview(card)
            }
        }
        for pack in packs {
            guard let card = packCards[pack.id] else { continue }
            let sizes = dataSize(pack)
            card.update(pack, manager: manager, searchBytes: sizes.search, routingBytes: sizes.routing,
                        onMenu: { [weak self, weak card] in self?.showPackMenu(pack, from: card?.menuButton) },
                        onPrimary: { [weak self] in self?.primaryAction(pack) },
                        onLoadSearch: { [weak self] in self?.manager.refreshSearchData(pack.context) },
                        onLoadRouting: { [weak self] in self?.manager.refreshRoutingData(pack.context) })
        }
    }

    /** Größe von Such-/Routing-Daten — nur neu ermitteln, wenn sich deren Stand geändert hat. */
    private func dataSize(_ pack: OfflinePackInfo) -> (search: Int64, routing: Int64) {
        let key = "\(pack.placesCount)|\(pack.hasRouting)|\(manager.isLoadingData(pack.id))"
        if let cached = dataSizes[pack.id], cached.key == key { return (cached.search, cached.routing) }
        let sizes = manager.dataBytes(pack.id)
        dataSizes[pack.id] = (key, sizes.search, sizes.routing)
        return sizes
    }

    // MARK: Aktionen

    private func search() {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        view.endEditing(true)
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

    private func select(name: String, box: BoundingBox?) {
        guard let box = box else { return }
        selectedName = name
        selectedBox = box
        results = []
        query = ""
        field.text = ""
        view.endEditing(true)
        reload()
        scrollToSelection()
    }

    private func useViewport() {
        guard let box = model.map.visibleBounds else { return }
        select(name: L("Kartenausschnitt %@", Fmt.numericDate(Date())), box: box)
    }

    private func clearSelection() {
        selectedBox = nil
        selectedName = ""
        view.endEditing(true)
        reload()
    }

    private func scrollToSelection() {
        DispatchQueue.main.async {
            self.view.layoutIfNeeded()
            let rect = self.selectionCard.convert(self.selectionCard.bounds, to: self.scroll)
            self.scroll.scrollRectToVisible(rect.insetBy(dx: 0, dy: -8), animated: true)
        }
    }

    private func showAreaPicker() {
        view.endEditing(true)
        let picker = OfflineAreaPickerViewController(
            initialBounds: selectedBox ?? model.map.visibleBounds,
            existingPacks: manager.packs.map(\.context.boundingBox),
            preset: Bind(get: { [weak self] in self?.preset ?? .standard },
                         set: { [weak self] in self?.preset = Self.presets.contains($0) ? $0 : .detailed }),
            customRange: 6...14
        ) { [weak self] box in
            guard let self = self else { return }
            let name = self.selectedBox == nil || self.selectedName.isEmpty ? L("Eigener Bereich %@", Fmt.numericDate(Date())) : self.selectedName
            self.select(name: name, box: box)
        }
        picker.modalPresentationStyle = .fullScreen
        present(picker, animated: true)
    }

    private func startDownload() {
        guard let box = selectedBox else { return }
        let range = preset.range ?? 6...12
        manager.download(name: selectedName.trimmingCharacters(in: .whitespaces).isEmpty ? L("Kartenpaket") : selectedName,
                         bbox: box, minZoom: range.lowerBound, maxZoom: range.upperBound,
                         styleURL: Theme.isDark ? MapController.darkStyleURL : MapController.lightStyleURL)
        selectedBox = nil
        selectedName = ""
        view.endEditing(true)
        reload()
        DispatchQueue.main.async {
            let rect = self.packsHeader.convert(self.packsHeader.bounds, to: self.scroll)
            self.scroll.scrollRectToVisible(rect.insetBy(dx: 0, dy: -8), animated: true)
        }
    }

    private func primaryAction(_ pack: OfflinePackInfo) {
        if pack.isActive { manager.pause(pack) }
        else if manager.isQueued(pack.id) { manager.prioritize(pack) }
        else { manager.resume(pack) }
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
        if pack.isComplete {
            actions.append(menuAction(L("Suche & Routing aktualisieren")) { [weak self] in self?.manager.refreshAllData(pack.context, fresh: true) })
            actions.append(menuAction(L("Suchdaten aktualisieren")) { [weak self] in self?.manager.refreshSearchData(pack.context, fresh: true) })
            actions.append(menuAction(pack.hasRouting ? L("Routing-Daten aktualisieren") : L("Routing-Daten laden")) { [weak self] in
                self?.manager.refreshRoutingData(pack.context, fresh: true)
            })
        }
        actions.append(menuAction(L("Umbenennen")) { [weak self] in
            self?.askText(L("Paket umbenennen"), message: nil, placeholder: L("Name"), initial: pack.context.name, action: L("Umbenennen")) { name in
                self?.manager.rename(pack, to: name)
            }
        })
        actions.append(menuAction(L("Löschen"), destructive: true) { [weak self] in
            self?.confirm(L("„%@“ löschen?", pack.context.name), message: L("Karte, Suchdaten und Straßennetz dieses Pakets werden entfernt."),
                          action: L("Löschen"), sourceView: source) {
                self?.manager.delete(pack)
            }
        })
        presentActionSheet(makeMenu(pack.context.name, actions), from: source)
    }

    @objc private func keyboardChanged(_ note: Notification) {
        guard let frame = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue else { return }
        let local = view.convert(frame, from: nil)
        let overlap = max(0, view.bounds.maxY - local.minY)
        scroll.contentInset.bottom = overlap
        scroll.scrollIndicatorInsets.bottom = overlap
    }

    // MARK: Texte

    /** Freier Speicher, höchstens alle 15 s neu gefragt: die Abfrage „für wichtige Nutzung" rechnet
     *  löschbare Caches mit ein und kann auf alten Geräten spürbar dauern — die Ansicht aktualisiert
     *  sich während Downloads aber mehrmals pro Sekunde. */
    private static var freeSpaceCache: (value: Int64?, at: Date)?
    private static func freeSpace() -> Int64? {
        if let cache = freeSpaceCache, Date().timeIntervalSince(cache.at) < 15 { return cache.value }
        let value = measureFreeSpace()
        freeSpaceCache = (value: value, at: Date())
        return value
    }

    private static func measureFreeSpace() -> Int64? {
        let url = URL(fileURLWithPath: NSHomeDirectory())
        if let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
           let capacity = values.volumeAvailableCapacityForImportantUsage, capacity > 0 {
            return capacity
        }
        let attributes = try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory())
        return (attributes?[.systemFreeSize] as? NSNumber)?.int64Value
    }

    static func remainingText(_ seconds: TimeInterval) -> String {
        if seconds < 60 { return L("noch < 1 min") }
        let minutes = Int((seconds / 60).rounded())
        if minutes < 60 { return L("noch ca. %lld min", minutes) }
        return L("noch ca. %lld h %lld min", minutes / 60, minutes % 60)
    }

    private static func presetHint(_ preset: ZoomPreset, _ range: ClosedRange<Int>) -> String {
        switch preset {
        case .overview: return L("Grobe Übersicht, sehr klein — beim Hineinzoomen wird die Karte unscharf.")
        case .standard: return L("Gut für Orte und Straßen — die meisten Pakete.")
        case .detailed: return L("Mit Hausnummern und kleinen Wegen; Suche und Routing müssen danach kaum noch etwas laden.")
        default: return L("Größte Detailtiefe zum Navigieren; deutlich größer.")
        }
    }

    /** "ca. 12 × 8 km" aus der Bounding Box. */
    private static func areaText(_ box: BoundingBox) -> String {
        let midLat = (box.north + box.south) / 2
        let width = GeoUtils.distanceMeters(LatLon(midLat, box.west), LatLon(midLat, box.east)) / 1000
        let height = GeoUtils.distanceMeters(LatLon(box.south, box.west), LatLon(box.north, box.west)) / 1000
        func f(_ km: Double) -> String { km < 10 ? FormatUtils.decimal(km, digits: 1) : "\(Int(km.rounded()))" }
        return L("Gebiet ca. %@ × %@ km", f(width), f(height))
    }
}

// MARK: - Bausteine

/** Mehrzeiliges Label, das unter iOS 12 nicht nach jedem Buchstaben umbricht (Breite aus dem Layout). */
final class WrapLabel: UILabel {
    override init(frame: CGRect) {
        super.init(frame: frame)
        numberOfLines = 0
        // Startwert, bis das Layout die echte Breite kennt (ohne Vorgabe rechnet iOS 12 mit Breite 0).
        preferredMaxLayoutWidth = UIScreen.main.bounds.width - 64
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.width > 0, abs(preferredMaxLayoutWidth - bounds.width) > 0.5 {
            preferredMaxLayoutWidth = bounds.width
            invalidateIntrinsicContentSize()
        }
    }
}

/** Abgerundete Fläche mit vertikalem Inhalt (Karten des neuen Designs). */
final class DownloaderCard: UIView {
    let content = VStack([], spacing: 10)

    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.cornerRadius = 18
        if #available(iOS 13.0, *) { layer.cornerCurve = .continuous }
        addSubview(content)
        content.pin(to: self, insets: UIEdgeInsets(top: 16, left: 16, bottom: 16, right: 16))
        applyTheme()
    }

    required init?(coder: NSCoder) { fatalError() }

    func applyTheme() {
        backgroundColor = Theme.groupedCell
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = Theme.isDark ? 0 : 0.06
        layer.shadowRadius = 6
        layer.shadowOffset = CGSize(width: 0, height: 2)
    }
}

/** Gestapelter Balken (Karte / Suche / Routing vom Gesamtplatz). */
final class StorageBarView: UIView {
    private var values: [Double] = []
    private var colors: [UIColor] = []
    private var total: Double = 1
    private var track: UIColor = .lightGray

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) { fatalError() }

    func set(values: [Double], colors: [UIColor], total: Double, track: UIColor) {
        self.values = values
        self.colors = colors
        self.total = total
        self.track = track
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        let path = UIBezierPath(roundedRect: bounds, cornerRadius: bounds.height / 2)
        path.addClip()
        track.setFill()
        path.fill()
        var x: CGFloat = 0
        for (value, color) in zip(values, colors) where value > 0 {
            // Kleine Anteile trotzdem sichtbar (mind. 3 pt).
            let width = max(3, CGFloat(value / total) * bounds.width)
            color.setFill()
            UIRectFill(CGRect(x: x, y: 0, width: width, height: bounds.height))
            x += width
        }
    }
}

/** Großer Knopf mit Symbol über Text („Auf der Karte wählen“, „Aktueller Ausschnitt“). */
final class ActionTile: UIControl {
    private let icon: UIImageView
    private let label = makeLabel("", font: Theme.font(.footnote, .semibold), lines: 2)
    private let action: () -> Void

    init(_ title: String, icon name: String, action: @escaping () -> Void) {
        icon = makeIcon(name, size: 22, weight: .semibold)
        self.action = action
        super.init(frame: .zero)
        label.text = title
        label.textAlignment = .center
        label.preferredMaxLayoutWidth = 130
        let column = VStack([icon, label], spacing: 6, alignment: .center)
        column.isUserInteractionEnabled = false
        addSubview(column)
        column.pin(to: self, insets: UIEdgeInsets(top: 14, left: 8, bottom: 12, right: 8))
        layer.cornerRadius = 14
        if #available(iOS 13.0, *) { layer.cornerCurve = .continuous }
        isAccessibilityElement = true
        accessibilityLabel = title
        accessibilityTraits = .button
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
        applyTheme()
    }

    required init?(coder: NSCoder) { fatalError() }

    func applyTheme() {
        backgroundColor = Theme.tint.withAlphaComponent(0.12)
        icon.tintColor = Theme.tint
        label.textColor = Theme.tint
    }

    override var isHighlighted: Bool { didSet { alpha = isHighlighted ? 0.6 : 1 } }

    @objc private func tapped() { action() }
}

/** Suchergebnis (Name fett, Region grau). */
final class ResultRow: UIControl {
    private let action: () -> Void

    init(title: String, subtitle: String, action: @escaping () -> Void) {
        self.action = action
        super.init(frame: .zero)
        let titleLabel = makeLabel(title, font: Theme.font(.body, .semibold), color: Theme.label)
        let subtitleLabel = makeLabel(subtitle, font: Theme.font(.caption1), color: Theme.secondaryLabel)
        let chevron = makeIcon("arrow.down.circle.fill", size: 20, weight: .semibold, color: Theme.tint)
        let texts = VStack([titleLabel, subtitleLabel], spacing: 1)
        let row = HStack([texts, chevron], spacing: 10)
        row.isUserInteractionEnabled = false
        addSubview(row)
        row.pin(to: self, insets: UIEdgeInsets(top: 9, left: 2, bottom: 9, right: 2))
        let line = makeDivider()
        addSubview(line)
        line.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            line.leadingAnchor.constraint(equalTo: leadingAnchor),
            line.trailingAnchor.constraint(equalTo: trailingAnchor),
            line.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        isAccessibilityElement = true
        accessibilityLabel = title
        accessibilityTraits = .button
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isHighlighted: Bool { didSet { alpha = isHighlighted ? 0.5 : 1 } }

    @objc private func tapped() { action() }
}

/** Stand von Karte, Suche oder Routing eines Pakets als kleine Kapsel. */
final class StatusChip: UIControl {
    enum State: Equatable { case done, loading(Double), waiting, missing, later, paused }

    private let icon = UIImageView()
    private let ring = MiniProgressRing(fraction: 0)
    private let label = makeLabel("", font: Theme.font(.caption1, .semibold))
    var onTap: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        icon.contentMode = .center
        icon.setContentHuggingPriority(.required, for: .horizontal)
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.7
        let row = HStack([icon, ring, label], spacing: 5)
        row.isUserInteractionEnabled = false
        addSubview(row)
        row.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            row.centerXAnchor.constraint(equalTo: centerXAnchor),
            row.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 6),
            row.topAnchor.constraint(equalTo: topAnchor, constant: 7),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -7),
        ])
        layer.cornerRadius = 15
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
    }

    required init?(coder: NSCoder) { fatalError() }

    func set(_ title: String, state: State) {
        let color: UIColor
        var symbol: String?
        var text = title
        switch state {
        case .done: color = Theme.green; symbol = "checkmark.circle.fill"
        case .loading(let fraction):
            color = Theme.tint
            text = "\(title) \(Int((fraction * 100).rounded(.down))) %"
            ring.set(fraction: fraction, color: color)
        case .waiting: color = Theme.secondaryLabel; symbol = "clock"
        case .missing: color = Theme.orange; symbol = "exclamationmark.circle"
        case .later: color = Theme.tertiaryLabel; symbol = "clock"
        case .paused: color = Theme.secondaryLabel; symbol = "pause.fill"
        }
        if case .loading = state { ring.isHidden = false } else { ring.isHidden = true }
        icon.isHidden = symbol == nil
        if let symbol { icon.image = Icon.image(symbol, size: 13, weight: .semibold) }
        icon.tintColor = color
        label.text = text
        label.textColor = color
        backgroundColor = color.withAlphaComponent(0.12)
        isEnabled = state == .missing
        accessibilityLabel = text
    }

    @objc private func tapped() { onTap?() }
}

/** Karte eines Pakets: Name, Größen, Fortschritt mit Restzeit/Tempo, Stand von Karte/Suche/Routing. */
final class PackCardView: UIView {
    private let card = DownloaderCard()
    private let badge = UIView()
    private let badgeIcon = makeIcon("map.fill", size: 18, weight: .semibold, color: .white)
    private let nameLabel = makeLabel("", font: Theme.font(.headline))
    private let detailLabel = makeLabel("", font: Theme.font(.caption1))
    let menuButton = ActionButton(nil)
    private let bar = UIProgressView(progressViewStyle: .default)
    private let progressLabel = WrapLabel()
    private let detailBox = UIView()
    private let detailsLabel = WrapLabel()
    private let detailsIcon = makeIcon("stopwatch", size: 13, weight: .semibold)
    private let mapChip = StatusChip()
    private let searchChip = StatusChip()
    private let routingChip = StatusChip()
    private lazy var primaryButton = FilledButton(L("Pausieren"), icon: "pause.fill", style: .bordered) { [weak self] in self?.onPrimary?() }
    private var onMenu: (() -> Void)?
    private var onPrimary: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(card)
        card.pin(to: self)
        badge.layer.cornerRadius = 10
        badge.size(width: 40, height: 40)
        badge.addSubview(badgeIcon)
        badgeIcon.pin(to: badge)
        menuButton.setImage(Icon.image("ellipsis.circle", size: 22), for: .normal)
        menuButton.setContentHuggingPriority(.required, for: .horizontal)
        menuButton.onTap = { [weak self] in self?.onMenu?() }
        nameLabel.numberOfLines = 2
        let texts = VStack([nameLabel, detailLabel], spacing: 2)
        let header = HStack([badge, texts, menuButton], spacing: 12)
        bar.layer.cornerRadius = 3
        bar.clipsToBounds = true
        bar.transform = CGAffineTransform(scaleX: 1, y: 2)
        progressLabel.font = Theme.font(.caption1)
        let chips = HStack([mapChip, searchChip, routingChip], spacing: 6, alignment: .fill)
        chips.distribution = .fillEqually
        card.content.addArrangedSubview(header)
        card.content.addArrangedSubview(bar)
        card.content.addArrangedSubview(progressLabel)
        card.content.addArrangedSubview(chips)
        detailsLabel.font = Theme.font(.caption1)
        detailsLabel.preferredMaxLayoutWidth = UIScreen.main.bounds.width - 32 - 32 - 24 - 20
        let detailRow = HStack([detailsIcon, detailsLabel], spacing: 6, alignment: .top)
        detailBox.addSubview(detailRow)
        detailRow.pin(to: detailBox, insets: UIEdgeInsets(top: 8, left: 10, bottom: 8, right: 10))
        detailBox.layer.cornerRadius = 10
        card.content.addArrangedSubview(detailBox)
        card.content.addArrangedSubview(primaryButton)
        card.content.setCustomSpacing(12, after: header)
        card.content.setCustomSpacing(6, after: bar)
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(_ pack: OfflinePackInfo, manager: OfflineMapsManager, searchBytes: Int64, routingBytes: Int64,
                onMenu: @escaping () -> Void, onPrimary: @escaping () -> Void,
                onLoadSearch: @escaping () -> Void, onLoadRouting: @escaping () -> Void) {
        self.onMenu = onMenu
        self.onPrimary = onPrimary
        card.applyTheme()
        let queued = manager.isQueued(pack.id)
        let isRoute = pack.context.corridor != nil
        badge.backgroundColor = pack.isComplete ? (isRoute ? SysColor.purple : Theme.blue) : (pack.isActive ? Theme.tint : Theme.gray)
        badgeIcon.image = Icon.image(isRoute ? "point.3.connected.trianglepath.dotted" : "map.fill", size: 18, weight: .semibold)
        nameLabel.text = pack.context.name
        nameLabel.textColor = Theme.label
        let total = Int64(pack.bytes) + searchBytes + routingBytes
        detailLabel.text = L("%@ · Zoom %lld–%lld · %@", ByteCountFormatter.string(fromByteCount: total, countStyle: .file),
                             pack.context.minZoom, pack.context.maxZoom, Fmt.numericDate(pack.context.createdAt))
        detailLabel.textColor = Theme.secondaryLabel
        menuButton.tintColor = Theme.tint

        // Fortschritt der Karte
        bar.isHidden = pack.isComplete
        primaryButton.isHidden = pack.isComplete
        if !pack.isComplete {
            bar.progress = Float(pack.fraction)
            bar.progressTintColor = pack.isActive ? Theme.tint : Theme.gray
            bar.trackTintColor = Theme.fill
            var parts = ["\(Int((pack.fraction * 100).rounded(.down))) %",
                         L("%@ / %@ Kacheln", Fmt.number(Int(pack.completed)), Fmt.number(Int(pack.expected)))]
            if pack.isActive {
                if let eta = manager.remainingSeconds(pack) { parts.append(OfflineDownloaderViewController.remainingText(eta)) }
                if let rate = manager.bytesPerSecond(pack.id), rate > 0 {
                    parts.append(ByteCountFormatter.string(fromByteCount: Int64(rate), countStyle: .file) + "/s")
                }
                primaryButton.set(L("Pausieren"), icon: "pause.fill")
            } else if queued {
                parts.append(L("wartet in der Reihe"))
                primaryButton.set(L("Als Nächstes laden"), icon: "arrow.up.to.line")
            } else {
                parts.append(L("pausiert"))
                primaryButton.set(L("Fortsetzen"), icon: "play.fill")
            }
            progressLabel.text = parts.joined(separator: " · ")
            progressLabel.isHidden = false
        } else if pack.placesCount > 0 {
            progressLabel.text = L("%@ Orte & Adressen offline suchbar", Fmt.number(pack.placesCount))
            progressLabel.isHidden = false
        } else {
            progressLabel.isHidden = true
        }
        progressLabel.textColor = Theme.secondaryLabel

        // Karte / Suche / Routing
        if pack.isComplete { mapChip.set(L("Karte"), state: .done) }
        else if pack.isActive { mapChip.set(L("Karte"), state: .loading(pack.fraction)) }
        else { mapChip.set(L("Karte"), state: queued ? .waiting : .paused) }

        let waiting = manager.waitingData.contains(pack.id)
        searchChip.set(L("Suche"), state: dataState(done: pack.placesCount > 0, fraction: manager.searchFraction[pack.id], waiting: waiting, complete: pack.isComplete))
        routingChip.set(L("Routing"), state: dataState(done: pack.hasRouting, fraction: manager.routingFraction[pack.id], waiting: waiting, complete: pack.isComplete))
        searchChip.onTap = onLoadSearch
        routingChip.onTap = onLoadRouting

        // Bau-Details (Einstellungen → Offline → „Bau-Details anzeigen“)
        let details = manager.buildDetailLines(pack.id)
        detailBox.isHidden = details.isEmpty
        if !details.isEmpty {
            detailsLabel.text = details.joined(separator: "\n")
            detailsLabel.textColor = Theme.secondaryLabel
            detailsIcon.tintColor = Theme.secondaryLabel
            detailBox.backgroundColor = Theme.fill
        }
    }

    private func dataState(done: Bool, fraction: Double?, waiting: Bool, complete: Bool) -> StatusChip.State {
        if waiting && fraction != nil { return .waiting }
        if let fraction { return .loading(fraction) }
        if done { return .done }
        return complete ? .missing : .later
    }
}
