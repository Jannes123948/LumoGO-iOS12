import UIKit

/** Verkehrslage im Routen-Panel: Anzahl der Meldungen auf der Route + Verzögerung; antippen = Liste. */
final class RouteTrafficRow: UIControl {
    private let badge = UIView()
    private let icon = UIImageView()
    private let titleLabel = makeLabel(font: Theme.font(.caption1, .semibold), lines: 0)
    private let subtitleLabel = makeLabel(font: Theme.font(.caption2), lines: 0)
    private let chevron = UIImageView(image: Icon.image("chevron.right", size: 12, weight: .semibold))
    var onTap: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        badge.size(width: 32, height: 32)
        badge.layer.cornerRadius = 16
        badge.addSubview(icon)
        icon.contentMode = .center
        icon.tintColor = .white
        icon.pin(to: badge)
        chevron.contentMode = .center
        chevron.setContentHuggingPriority(.required, for: .horizontal)
        let texts = VStack([titleLabel, subtitleLabel], spacing: 1, alignment: .leading)
        let row = HStack([badge, texts, Spacer(), chevron], spacing: 8)
        row.isUserInteractionEnabled = false
        addSubview(row)
        row.pin(to: self)
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func tapped() { onTap?() }

    override var isHighlighted: Bool { didSet { alpha = isHighlighted ? 0.5 : 1 } }

    func set(_ traffic: RouteTraffic) {
        let onRoute = traffic.onRoute
        let flowCount = onRoute.filter { $0.event.kind.isTrafficFlow }.count
        let closureCount = onRoute.filter { $0.event.kind.isClosure }.count
        let roadworksCount = onRoute.filter { $0.event.kind == .roadworks }.count
        let hasFullClosure = onRoute.contains { $0.event.kind == .closure }
        let symbol = onRoute.isEmpty ? "checkmark.circle.fill" : (hasFullClosure ? "nosign" : "car.2.fill")
        icon.image = Icon.image(symbol, size: 15, weight: .bold)
        badge.backgroundColor = onRoute.isEmpty ? Theme.green : (flowCount > 0 || hasFullClosure ? Theme.red : Theme.orange)
        if onRoute.isEmpty {
            titleLabel.text = L("Autobahn frei – keine Meldungen")
        } else {
            var parts: [String] = []
            if flowCount > 0 { parts.append(L("Staus: %lld", flowCount)) }
            if closureCount > 0 { parts.append(L("Sperrungen: %lld", closureCount)) }
            if roadworksCount > 0 { parts.append(L("Baustellen: %lld", roadworksCount)) }
            titleLabel.text = parts.joined(separator: " · ")
        }
        titleLabel.textColor = Theme.label
        if hasFullClosure {
            subtitleLabel.text = L("Vollsperrung auf der Route")
            subtitleLabel.font = Theme.font(.caption2, .semibold)
            subtitleLabel.textColor = Theme.red
        } else if traffic.totalDelayMinutes > 0 {
            subtitleLabel.text = L("Etwa +%lld min durch Staus", traffic.totalDelayMinutes)
            subtitleLabel.font = Theme.font(.caption2)
            subtitleLabel.textColor = Theme.red
        } else {
            subtitleLabel.text = L("Verkehrslage Autobahn · %@", Fmt.time(traffic.loadedAt))
            subtitleLabel.font = Theme.font(.caption2)
            subtitleLabel.textColor = Theme.secondaryLabel
        }
        chevron.tintColor = Theme.tertiaryLabel
        accessibilityLabel = [titleLabel.text, subtitleLabel.text].compactMap { $0 }.joined(separator: ", ")
    }
}

/** Verkehrsmeldungen auf der Route (Autobahn GmbH), nach Strecke sortiert. */
final class TrafficViewController: FormViewController, SheetSizing {
    private let model: AppModel
    private var expanded: Set<String> = []
    var preferredDetents: [SheetDetent] { [.medium, .large] }

    init(model: AppModel) {
        self.model = model
        super.init(title: L("Verkehrslage"))
    }

    required init?(coder: NSCoder) { fatalError() }

    override func makeSections() -> [FormSection] {
        guard let traffic = model.routeTraffic else {
            return [FormSection(id: "loading", [FormRow.loading(L("Verkehrslage wird geladen …"))])]
        }
        var sections: [FormSection] = []
        if model.settings.trafficDetour, !model.closuresOnRoute.isEmpty {
            let button = FormRow.button(L("Sperrung umfahren"), id: "detour", icon: FormIcon("arrow.triangle.turn.up.right.diamond.fill", SysColor.teal),
                                        role: .normal) { [weak self] in
                self?.model.detourClosures()
                self?.dismiss(animated: true)
            }
            sections.append(FormSection(id: "detour", footer: L("Berechnet die Route neu, sodass sie die gesperrten Abschnitte meidet. Auf diesem iOS braucht das einen OpenRouteService-Schlüssel (Navigation → Route meiden)."), [button]))
        }
        if traffic.onRoute.isEmpty {
            sections.append(FormSection(id: "empty", [
                FormRow.plain(L("Keine Meldungen auf den Autobahnen deiner Route."), id: "none", icon: FormIcon("checkmark.circle.fill", SysColor.green))
                    .with { $0.titleColor = Theme.secondaryLabel },
            ]))
        } else {
            let rows = traffic.onRoute.map { row(for: $0) }
            sections.append(FormSection(id: "list", header: L("Auf deiner Route"),
                                        footer: L("Stand %@ · Daten: Autobahn GmbH des Bundes. Antippen zeigt die ganze Meldung.", Fmt.time(traffic.loadedAt)),
                                        rows))
        }
        return sections
    }

    private func row(for item: TrafficOnRoute) -> FormRow {
        let event = item.event
        let isOpen = expanded.contains(item.id)
        let km = L("km %lld", Int((item.along / 1000).rounded()))
        let row = FormRow.custom(id: "event:\(item.id):\(isOpen)", make: {
            let badge = UIView()
            badge.size(width: 30, height: 30)
            badge.layer.cornerRadius = 15
            badge.backgroundColor = UIColor(hex: event.kind.colorHex)
            let symbol = UIImageView(image: Icon.image(event.kind.symbol, size: 13, weight: .bold))
            symbol.tintColor = .white
            symbol.contentMode = .center
            badge.addSubview(symbol)
            symbol.pin(to: badge)
            let badgeColumn = VStack([badge, Spacer()], spacing: 0, alignment: .center)
            let title = makeLabel(event.kind.label, font: Theme.font(.subheadline, .semibold))
            let kmLabel = makeLabel(km, font: Theme.font(.caption1), color: Theme.secondaryLabel)
            kmLabel.setContentHuggingPriority(.required, for: .horizontal)
            var texts: [UIView] = [HStack([title, Spacer(minLength: 6), kmLabel], spacing: 6, alignment: .firstBaseline),
                                   makeLabel(event.title, font: Theme.font(.caption1), lines: 0)]
            if let detail = event.shortDetail {
                texts.append(makeLabel(detail, font: Theme.font(.caption1, .semibold), color: Theme.red))
            }
            if isOpen {
                texts.append(makeLabel(event.fullText, font: Theme.font(.caption2), color: Theme.secondaryLabel, lines: 0))
            }
            return HStack([badgeColumn, VStack(texts, spacing: 3, alignment: .fill)], spacing: 12, alignment: .top)
        }, update: { view in
            guard let stack = view as? UIStackView, let texts = stack.arrangedSubviews.last as? UIStackView else { return }
            for case let label as UILabel in texts.arrangedSubviews.dropFirst() where label.textColor != Theme.red && label.textColor != Theme.secondaryLabel {
                label.textColor = Theme.label
            }
            ((texts.arrangedSubviews.first as? UIStackView)?.arrangedSubviews.first as? UILabel)?.textColor = Theme.label
        })
        row.onTap = { [weak self] in
            guard let self else { return }
            if self.expanded.contains(item.id) { self.expanded.remove(item.id) } else { self.expanded.insert(item.id) }
            self.reload()
        }
        return row
    }
}

/** Vorschlag während der Fahrt: „Stau voraus – Umfahrung spart ≈ 12 min“ mit Übernehmen/Nein. */
final class JamDetourBannerView: CardView {
    private let badge = UIView()
    private let titleLabel = makeLabel()
    private let subtitleLabel = makeLabel()
    private let noButton = FilledButton(L("Nein"), style: .bordered, font: Theme.font(.subheadline, .semibold))
    private let acceptButton = FilledButton(L("Übernehmen"), font: Theme.font(.subheadline, .semibold))
    var onAccept: (() -> Void)?
    var onDecline: (() -> Void)?

    init() {
        super.init(cornerRadius: 18, shadowRadius: 4)
        badge.size(width: 36, height: 36)
        badge.layer.cornerRadius = 18
        badge.backgroundColor = UIColor(red: 0.83, green: 0.18, blue: 0.18, alpha: 1)
        let symbol = UIImageView(image: Icon.image("arrow.triangle.turn.up.right.diamond.fill", size: 19, weight: .bold))
        symbol.tintColor = .white
        symbol.contentMode = .center
        badge.addSubview(symbol)
        symbol.pin(to: badge)
        titleLabel.adjustsFontSizeToFitWidth = true
        titleLabel.minimumScaleFactor = 0.8
        subtitleLabel.adjustsFontSizeToFitWidth = true
        subtitleLabel.minimumScaleFactor = 0.8
        let texts = VStack([titleLabel, subtitleLabel], spacing: 1, alignment: .leading)
        texts.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        noButton.onTap = { [weak self] in self?.onDecline?() }
        acceptButton.onTap = { [weak self] in self?.onAccept?() }
        for button in [noButton, acceptButton] { button.setContentCompressionResistancePriority(.required, for: .horizontal) }
        let row = HStack([badge, texts, Spacer(minLength: 4), noButton, acceptButton], spacing: 8)
        content.addSubview(row)
        row.pin(to: content, insets: UIEdgeInsets(top: 8, left: 12, bottom: 8, right: 12))
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(_ offer: AppModel.JamDetourOffer, settings: AppSettings) {
        let large = settings.largeHud
        titleLabel.text = L("%@ voraus", offer.jamLabel)
        titleLabel.font = Theme.system(large ? 17 : 15, .bold)
        titleLabel.textColor = Theme.label
        subtitleLabel.text = L("Umfahrung spart ≈ %lld min", offer.savedMinutes)
        subtitleLabel.font = Theme.system(large ? 15 : 13, .semibold)
        subtitleLabel.textColor = Theme.secondaryLabel
    }
}

/** „Zurück zum Start“ nach einer Fahrt: ein Tipp berechnet die Route und startet die Navigation. */
final class ReturnTripChipView: CardView {
    private let button = UIControl()
    private let icon = UIImageView(image: Icon.image("arrow.uturn.backward.circle.fill", size: 24))
    private let titleLabel = makeLabel(L("Zurück zum Start"), font: Theme.font(.subheadline, .semibold))
    private let subtitleLabel = makeLabel(font: Theme.font(.caption1))
    private let go = UIImageView(image: Icon.image("location.north.line.fill", size: 17))
    var onTap: (() -> Void)?

    init() {
        super.init()
        icon.contentMode = .center
        icon.setContentHuggingPriority(.required, for: .horizontal)
        go.contentMode = .center
        go.setContentHuggingPriority(.required, for: .horizontal)
        let texts = VStack([titleLabel, subtitleLabel], spacing: 1, alignment: .leading)
        let row = HStack([icon, texts, Spacer(minLength: 4), go], spacing: 10)
        row.isUserInteractionEnabled = false
        content.addSubview(button)
        button.pin(to: content)
        content.addSubview(row)
        row.pin(to: content, insets: UIEdgeInsets(top: 10, left: 14, bottom: 10, right: 14))
        button.addTarget(self, action: #selector(tapped), for: .touchUpInside)
        button.addTarget(self, action: #selector(down), for: [.touchDown, .touchDragEnter])
        button.addTarget(self, action: #selector(up), for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit])
        button.isAccessibilityElement = true
        button.accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(_ start: ReturnTripStart) {
        subtitleLabel.text = L("%@ · los um %@", start.name, Fmt.time(start.startedAt))
        titleLabel.textColor = Theme.label
        subtitleLabel.textColor = Theme.secondaryLabel
        icon.tintColor = Theme.tint
        go.tintColor = Theme.tint
        button.accessibilityLabel = "\(L("Zurück zum Start")), \(subtitleLabel.text ?? "")"
    }

    @objc private func tapped() { onTap?() }
    @objc private func down() { content.backgroundColor = Theme.fill }
    @objc private func up() { UIView.animate(withDuration: 0.2) { self.content.backgroundColor = .clear } }
}
