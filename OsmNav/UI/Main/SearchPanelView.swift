import UIKit

/** Suchleiste mit Live-Vorschlägen/Suchverlauf und der Liste der gesetzten Ziele. */
final class SearchPanelView: PassThroughView, UITextFieldDelegate {
    private let model: AppModel
    private let onOpenDownloads: () -> Void

    private let barCard = CardView()
    private let field = UITextField()
    private let searchIcon = UIImageView(image: Icon.image("magnifyingglass", size: 17))
    private let spinner = UIActivityIndicatorView(style: .gray)
    private let clearButton = UIButton(type: .system)
    private let ring = DownloadProgressRing()
    private let resultsCard = CardView()
    private let resultsScroll = UIScrollView()
    private let resultsStack = UIStackView()
    private let waypoints: WaypointsCard
    private let returnChip = ReturnTripChipView()
    private let parkingChip = ParkingTimerChipView()
    private var shownResults: [SearchResult] = []
    private var shownContacts: [ContactHit] = []
    private var lastFocused = false

    init(model: AppModel, onOpenDownloads: @escaping () -> Void) {
        self.model = model
        self.onOpenDownloads = onOpenDownloads
        waypoints = WaypointsCard(model: model)
        super.init(frame: .zero)

        field.placeholder = L("Adresse oder Ort suchen")
        field.returnKeyType = .search
        field.autocorrectionType = .no
        field.font = Theme.font(.body)
        field.delegate = self
        field.addTarget(self, action: #selector(textChanged), for: .editingChanged)
        searchIcon.contentMode = .center
        searchIcon.setContentHuggingPriority(.required, for: .horizontal)
        spinner.hidesWhenStopped = true
        clearButton.setImage(Icon.image("xmark.circle.fill", size: 17), for: .normal)
        clearButton.addTarget(self, action: #selector(clearTapped), for: .touchUpInside)
        clearButton.setContentHuggingPriority(.required, for: .horizontal)
        let barRow = HStack([searchIcon, spinner, field, clearButton], spacing: 8)
        barCard.content.addSubview(barRow)
        barRow.pin(to: barCard.content, insets: UIEdgeInsets(top: 0, left: 14, bottom: 0, right: 14))
        barCard.size(height: 48)

        ring.addTarget(self, action: #selector(ringTapped), for: .touchUpInside)
        let top = HStack([ring, barCard], spacing: 8, alignment: .fill)

        resultsStack.axis = .vertical
        resultsScroll.keyboardDismissMode = .onDrag
        resultsScroll.addSubview(resultsStack)
        resultsStack.translatesAutoresizingMaskIntoConstraints = false
        resultsScroll.translatesAutoresizingMaskIntoConstraints = false
        let fit = resultsScroll.heightAnchor.constraint(equalTo: resultsStack.heightAnchor)
        fit.priority = .defaultLow
        NSLayoutConstraint.activate([
            resultsStack.leadingAnchor.constraint(equalTo: resultsScroll.contentLayoutGuide.leadingAnchor),
            resultsStack.trailingAnchor.constraint(equalTo: resultsScroll.contentLayoutGuide.trailingAnchor),
            resultsStack.topAnchor.constraint(equalTo: resultsScroll.contentLayoutGuide.topAnchor),
            resultsStack.bottomAnchor.constraint(equalTo: resultsScroll.contentLayoutGuide.bottomAnchor),
            resultsStack.widthAnchor.constraint(equalTo: resultsScroll.frameLayoutGuide.widthAnchor),
            resultsScroll.heightAnchor.constraint(lessThanOrEqualToConstant: 280),
            fit,
        ])
        resultsCard.content.addSubview(resultsScroll)
        resultsScroll.pin(to: resultsCard.content)

        returnChip.onTap = { [weak model] in model?.startReturnTrip() }
        parkingChip.onTap = { [weak model] in model?.requestedSheet = .some(.parking) }
        let stack = VStack([top, resultsCard, waypoints, parkingChip, returnChip], spacing: 8)
        addSubview(stack)
        stack.pin(to: self)
        refresh()
    }

    required init?(coder: NSCoder) { fatalError() }

    func refresh() {
        let settingsDark = Theme.isDark
        field.textColor = Theme.label
        field.keyboardAppearance = settingsDark ? .dark : .light
        field.attributedPlaceholder = NSAttributedString(string: L("Adresse oder Ort suchen"), attributes: [.foregroundColor: Theme.tertiaryLabel])
        searchIcon.tintColor = Theme.secondaryLabel
        clearButton.tintColor = Theme.secondaryLabel
        spinner.color = Theme.secondaryLabel
        if model.searching {
            searchIcon.isHidden = true
            spinner.startAnimating()
        } else {
            spinner.stopAnimating()
            searchIcon.isHidden = false
        }
        if field.text != model.searchText { field.text = model.searchText }
        clearButton.isHidden = model.searchText.isEmpty

        // Fokus von außen (Siri „Suchen“).
        if model.searchFocused != lastFocused {
            lastFocused = model.searchFocused
            if model.searchFocused && !field.isFirstResponder { field.becomeFirstResponder() }
            if !model.searchFocused && field.isFirstResponder { field.resignFirstResponder() }
        }

        let offline = OfflineMapsManager.shared
        if let fraction = offline.activeDownloadFraction {
            ring.set(fraction: fraction)
            ring.accessibilityLabel = "\(offline.activeDownloadLabel)-Download \(Int(fraction * 100)) Prozent"
            ring.setHidden(false, animated: true)
        } else {
            ring.setHidden(true, animated: true)
        }

        resultsCard.isHidden = !model.showSearchResults
        if model.showSearchResults, model.searchResults != shownResults || model.contactResults != shownContacts {
            shownResults = model.searchResults
            shownContacts = model.contactResults
            rebuildResults()
        }
        for case let row as SearchResultRow in resultsStack.arrangedSubviews { row.applyTheme() }
        for case let row as ContactResultRow in resultsStack.arrangedSubviews { row.applyTheme() }
        waypoints.isHidden = model.showSearchResults || model.waypoints.isEmpty
        if !waypoints.isHidden { waypoints.refresh() }
        let settings = model.settings
        let showsTimer = settings.parkingTimerOnMap && settings.parkingMemory && model.parkedCar?.expires.map { !ParkingTimer.isLongOver($0) } == true
            && !model.showSearchResults && model.waypoints.isEmpty && !model.searchFocused
        parkingChip.update(showsTimer ? model.parkedCar : nil)
        parkingChip.isHidden = !showsTimer
        if !model.showSearchResults, model.waypoints.isEmpty, !model.searchFocused, let start = model.returnTripOffer {
            returnChip.update(start)
            returnChip.isHidden = false
        } else {
            returnChip.isHidden = true
        }
    }

    private func rebuildResults() {
        resultsStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for hit in shownContacts {
            resultsStack.addArrangedSubview(ContactResultRow(hit: hit) { [weak self] in
                self?.field.resignFirstResponder()
                self?.model.selectContact(hit)
            })
        }
        for result in shownResults {
            let row = SearchResultRow(result: result, select: { [weak self] in
                self?.field.resignFirstResponder()
                self?.model.selectSearchResult(result)
            }, favorite: { [weak self] in
                self?.model.saveSearchResultAsFavorite(result)
            })
            resultsStack.addArrangedSubview(row)
        }
        resultsScroll.contentOffset = .zero
    }

    // MARK: Aktionen

    @objc private func textChanged() {
        model.searchText = field.text ?? ""
    }

    @objc private func clearTapped() {
        model.clearSearch()
        field.text = ""
    }

    @objc private func ringTapped() { onOpenDownloads() }

    func textFieldDidBeginEditing(_ textField: UITextField) {
        lastFocused = true
        model.searchFocused = true
    }

    func textFieldDidEndEditing(_ textField: UITextField) {
        lastFocused = false
        model.searchFocused = false
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        model.submitSearch()
        return true
    }
}

/** Kontakt mit Adresse über den Suchergebnissen. */
private final class ContactResultRow: UIControl {
    private let icon = makeIcon("person.crop.circle.fill", size: 20)
    private let nameLabel = makeLabel(font: Theme.system(15, .semibold))
    private let addressLabel = makeLabel(font: Theme.font(.caption1))
    private let divider = UIView()
    private let select: () -> Void

    init(hit: ContactHit, select: @escaping () -> Void) {
        self.select = select
        super.init(frame: .zero)
        nameLabel.text = hit.label.map { "\(hit.name) · \($0)" } ?? hit.name
        addressLabel.text = hit.address
        icon.setContentHuggingPriority(.required, for: .horizontal)
        let row = HStack([icon, VStack([nameLabel, addressLabel], spacing: 1)], spacing: 10)
        row.isUserInteractionEnabled = false
        addSubview(row)
        row.pin(to: self, insets: UIEdgeInsets(top: 10, left: 14, bottom: 10, right: 14))
        addSubview(divider)
        divider.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            divider.leadingAnchor.constraint(equalTo: leadingAnchor),
            divider.trailingAnchor.constraint(equalTo: trailingAnchor),
            divider.bottomAnchor.constraint(equalTo: bottomAnchor),
            divider.heightAnchor.constraint(equalToConstant: 1 / UIScreen.main.scale),
        ])
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = "\(nameLabel.text ?? ""), \(hit.address)"
        applyTheme()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isHighlighted: Bool { didSet { backgroundColor = isHighlighted ? Theme.fill : .clear } }

    func applyTheme() {
        icon.tintColor = Theme.tint
        nameLabel.textColor = Theme.label
        addressLabel.textColor = Theme.secondaryLabel
        divider.backgroundColor = Theme.separator
    }

    @objc private func tapped() { select() }
}

/** Eine Zeile der Suchergebnisse: Name, ggf. Spritpreis, Stern. */
private final class SearchResultRow: UIView {
    private let button = UIButton(type: .custom)
    private let nameLabel = UILabel()
    private let star = UIButton(type: .system)
    private let divider = UIView()
    private let select: () -> Void
    private let favorite: () -> Void

    init(result: SearchResult, select: @escaping () -> Void, favorite: @escaping () -> Void) {
        self.select = select
        self.favorite = favorite
        super.init(frame: .zero)
        nameLabel.text = result.displayName
        nameLabel.font = Theme.font(.subheadline)
        nameLabel.numberOfLines = 2
        star.setImage(Icon.image("star", size: 17), for: .normal)
        star.addTarget(self, action: #selector(starTapped), for: .touchUpInside)
        star.setContentHuggingPriority(.required, for: .horizontal)
        star.size(width: 30, height: 30)
        var views: [UIView] = [nameLabel]
        if let fuelType = result.fuelType {
            views.append(FuelPriceView(type: fuelType, price: result.fuelPrice))
        }
        views.append(star)
        let row = HStack(views, spacing: 8)
        addSubview(button)
        button.pin(to: self)
        button.addTarget(self, action: #selector(tapped), for: .touchUpInside)
        button.addTarget(self, action: #selector(down), for: [.touchDown, .touchDragEnter])
        button.addTarget(self, action: #selector(up), for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit])
        addSubview(row)
        row.isUserInteractionEnabled = true
        nameLabel.isUserInteractionEnabled = false
        row.pin(to: self, insets: UIEdgeInsets(top: 10, left: 14, bottom: 10, right: 14))
        addSubview(divider)
        divider.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            divider.leadingAnchor.constraint(equalTo: leadingAnchor),
            divider.trailingAnchor.constraint(equalTo: trailingAnchor),
            divider.bottomAnchor.constraint(equalTo: bottomAnchor),
            divider.heightAnchor.constraint(equalToConstant: 1 / UIScreen.main.scale),
        ])
        applyTheme()
    }

    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if star.frame.contains(star.superview!.convert(point, from: self)), self.point(inside: point, with: event) { return star }
        return self.point(inside: point, with: event) ? button : nil
    }

    func applyTheme() {
        nameLabel.textColor = Theme.label
        star.tintColor = Theme.tint
        divider.backgroundColor = Theme.separator
    }

    @objc private func tapped() { select() }
    @objc private func starTapped() { favorite() }
    @objc private func down() { backgroundColor = Theme.fill }
    @objc private func up() { UIView.animate(withDuration: 0.2) { self.backgroundColor = .clear } }
}

/** Ziele/Zwischenstopps — per Ziehgriff umsortierbar, einzeln oder alle löschbar. */
final class WaypointsCard: CardView, UITableViewDataSource, UITableViewDelegate {
    private let model: AppModel
    private let titleLabel = UILabel()
    private let clearButton = UIButton(type: .system)
    private let table = UITableView(frame: .zero, style: .plain)
    private var heightConstraint: NSLayoutConstraint!
    private var shown: [Waypoint] = []
    private let pinIcon = UIImageView(image: Icon.image("mappin.circle.fill", size: 20))
    private let optimizeDivider = UIView()
    private let optimizeButton = UIControl()
    private let optimizeIcon = UIImageView(image: Icon.image("wand.and.stars", size: 15))
    private let optimizeSpinner = UIActivityIndicatorView(style: .gray)
    private let optimizeLabel = makeLabel(L("Reihenfolge optimieren"), font: Theme.font(.subheadline, .semibold))
    private let optimizeHint = makeLabel(L("Ziel bleibt zuletzt"), font: Theme.font(.caption1))
    private lazy var optimizeRow: UIView = {
        let row = HStack([optimizeIcon, optimizeSpinner, optimizeLabel, Spacer(), optimizeHint], spacing: 8)
        row.isUserInteractionEnabled = false
        let box = UIView()
        box.addSubview(optimizeButton)
        optimizeButton.pin(to: box)
        box.addSubview(row)
        row.pin(to: box, insets: UIEdgeInsets(top: 10, left: 14, bottom: 10, right: 14))
        optimizeDivider.size(height: 1 / UIScreen.main.scale)
        return VStack([optimizeDivider, box], spacing: 0)
    }()

    init(model: AppModel) {
        self.model = model
        super.init()
        titleLabel.font = Theme.font(.subheadline, .semibold)
        clearButton.setTitle(L("Ziele löschen"), for: .normal)
        clearButton.titleLabel?.font = Theme.font(.subheadline)
        clearButton.addTarget(self, action: #selector(clearTapped), for: .touchUpInside)
        pinIcon.contentMode = .center
        pinIcon.isHidden = true
        pinIcon.setContentHuggingPriority(.required, for: .horizontal)
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        clearButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        let header = HStack([pinIcon, titleLabel, Spacer(), clearButton], spacing: 8)
        table.dataSource = self
        table.delegate = self
        table.isEditing = true
        table.rowHeight = 44
        table.backgroundColor = .clear
        table.tableFooterView = UIView()
        heightConstraint = table.heightAnchor.constraint(equalToConstant: 44)
        heightConstraint.isActive = true
        optimizeIcon.contentMode = .center
        optimizeSpinner.hidesWhenStopped = true
        optimizeButton.addTarget(self, action: #selector(optimizeTapped), for: .touchUpInside)
        optimizeButton.isAccessibilityElement = true
        optimizeButton.accessibilityTraits = .button
        optimizeButton.accessibilityLabel = L("Reihenfolge optimieren")
        let stack = VStack([header.padded(UIEdgeInsets(top: 8, left: 14, bottom: 8, right: 14)), table, optimizeRow], spacing: 0)
        content.addSubview(stack)
        stack.pin(to: content)
    }

    required init?(coder: NSCoder) { fatalError() }

    func refresh() {
        let count = model.waypoints.count
        // Neues Design: ein Ziel = eine schmale Zeile mit ✕ statt Überschrift + Liste.
        let compact = model.settings.newDesign && count == 1
        table.isHidden = compact
        pinIcon.isHidden = !compact
        pinIcon.tintColor = Theme.red
        if compact {
            titleLabel.text = model.waypoints[0].label
            clearButton.setTitle(nil, for: .normal)
            clearButton.setImage(Icon.image("xmark.circle.fill", size: 20), for: .normal)
            clearButton.tintColor = Theme.secondaryLabel
            clearButton.accessibilityLabel = L("Ziele löschen")
        } else {
            titleLabel.text = count == 1 ? L("1 Ziel gesetzt") : L("%lld Ziele gesetzt", count)
            clearButton.setImage(nil, for: .normal)
            clearButton.setTitle(L("Ziele löschen"), for: .normal)
        }
        titleLabel.textColor = Theme.label
        clearButton.setTitleColor(Theme.red, for: .normal)
        table.separatorColor = Theme.separator
        heightConstraint.constant = min(CGFloat(count) * 44, 160)
        if model.waypoints != shown {
            shown = model.waypoints
            table.reloadData()
        }
        optimizeRow.isHidden = !(model.settings.optimizeStopsButton && count >= 3 && model.activeTour == nil)
        optimizeDivider.backgroundColor = Theme.separator
        optimizeLabel.textColor = Theme.tint
        optimizeIcon.tintColor = Theme.tint
        optimizeHint.textColor = Theme.secondaryLabel
        optimizeSpinner.color = Theme.secondaryLabel
        if model.optimizingStops {
            optimizeIcon.isHidden = true
            optimizeSpinner.startAnimating()
        } else {
            optimizeSpinner.stopAnimating()
            optimizeIcon.isHidden = false
        }
        optimizeButton.isEnabled = !model.optimizingStops
    }

    @objc private func clearTapped() { model.clearDestinations() }

    @objc private func optimizeTapped() { model.optimizeWaypointOrder() }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { shown.count }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        let isLast = indexPath.row == shown.count - 1
        cell.backgroundColor = .clear
        cell.textLabel?.text = shown[indexPath.row].label
        cell.textLabel?.font = Theme.font(.subheadline)
        cell.textLabel?.textColor = Theme.label
        cell.imageView?.image = Icon.image(isLast ? "mappin.circle.fill" : "circle.fill", size: isLast ? 17 : 10)
        cell.imageView?.tintColor = isLast ? Theme.red : Theme.orange
        cell.showsReorderControl = true
        return cell
    }

    func tableView(_ tableView: UITableView, canMoveRowAt indexPath: IndexPath) -> Bool { true }

    func tableView(_ tableView: UITableView, moveRowAt source: IndexPath, to destination: IndexPath) {
        let item = shown.remove(at: source.row)
        shown.insert(item, at: destination.row)
        model.moveWaypoint(from: source.row, to: destination.row)
        DispatchQueue.main.async { tableView.reloadData() }
    }

    func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
        guard editingStyle == .delete else { return }
        shown.remove(at: indexPath.row)
        tableView.deleteRows(at: [indexPath], with: .automatic)
        model.removeWaypoints(at: IndexSet(integer: indexPath.row))
    }
}

/** Kreis-Fortschritt mit Prozentzahl in der Oberflächenfarbe (links neben der Suchleiste). */
final class DownloadProgressRing: UIControl {
    private let card = CardView()
    private let track = CAShapeLayer()
    private let progressLayer = CAShapeLayer()
    private let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isHidden = true
        addSubview(card)
        card.pin(to: self)
        card.isUserInteractionEnabled = false
        for shape in [track, progressLayer] {
            shape.fillColor = UIColor.clear.cgColor
            shape.lineWidth = 4
            shape.lineCap = .round
            card.content.layer.addSublayer(shape)
        }
        progressLayer.strokeEnd = 0
        label.font = Theme.system(11, .bold, rounded: true, monospaced: true)
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.7
        label.textAlignment = .center
        card.content.addSubview(label)
        label.pin(to: card.content, insets: UIEdgeInsets(top: 7, left: 9, bottom: 7, right: 9))
        size(width: 48, height: 48)
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError() }

    func set(fraction: Double) {
        track.strokeColor = Theme.secondaryLabel.withAlphaComponent(0.25).cgColor
        progressLayer.strokeColor = Theme.tint.cgColor
        label.textColor = Theme.label
        label.text = "\(Int((fraction * 100).rounded(.down)))%"
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.4)
        progressLayer.strokeEnd = CGFloat(max(fraction, 0.02))
        CATransaction.commit()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let rect = bounds.insetBy(dx: 9, dy: 9)
        let path = UIBezierPath(arcCenter: CGPoint(x: rect.midX, y: rect.midY), radius: rect.width / 2,
                                startAngle: -.pi / 2, endAngle: .pi * 1.5, clockwise: true).cgPath
        track.path = path
        progressLayer.path = path
    }
}
