import UIKit

/** Unteres Panel vor Navigationsstart: Profil, Alternativrouten, Höhenprofil, Anweisungen, Knöpfe. */
final class RoutePanelView: CardView {
    private let model: AppModel
    private var settings: AppSettings { model.settings }

    private let profilePicker = UISegmentedControl()
    private let avoidButton = UIButton(type: .system)
    private let optionsScroll = UIScrollView()
    private let optionsStack = UIStackView()
    private var optionsSignature = ""
    private let summaryLabel = UILabel()
    private let costLabel = IconLabel("", icon: "fuelpump", font: Theme.font(.subheadline))
    private let summaryRow: UIStackView
    private let attributionLabel = makeLabel(font: Theme.font(.caption2))
    private let tourLabel = IconLabel("", icon: "point.topleft.down.curvedto.point.bottomright.up", font: Theme.font(.caption1, .semibold))
    private let weatherRow = RouteWeatherRow()
    private let trafficRow = RouteTrafficRow()
    private let alongButton = FilledButton(L("Auf der Route"), icon: "magnifyingglass", style: .bordered, font: Theme.font(.subheadline))
    private let moreButton = FilledButton(L("Mehr"), icon: "ellipsis.circle", style: .bordered, font: Theme.font(.subheadline))
    private let actionsRow: UIStackView
    private let elevation = ElevationChartView()
    private let instructionsButton = ActionButton(L("Anweisungen anzeigen"), icon: "list.number", font: Theme.font(.subheadline))
    private let calculateButton = FilledButton(L("Route berechnen"), large: true)
    private let startButton = FilledButton(L("Starten"), icon: "location.north.line.fill", large: true)
    private let detailsScroll = UIScrollView()

    init(model: AppModel) {
        self.model = model
        summaryRow = HStack([], spacing: 6, alignment: .firstBaseline)
        actionsRow = HStack([], spacing: 8, alignment: .fill)
        super.init()

        for (index, profile) in RoutingProfile.allCases.enumerated() {
            profilePicker.insertSegment(withTitle: profile.label, at: index, animated: false)
        }
        profilePicker.addTarget(self, action: #selector(profileChanged), for: .valueChanged)

        avoidButton.titleLabel?.font = Theme.font(.caption1, .semibold)
        avoidButton.contentHorizontalAlignment = .leading
        avoidButton.addTarget(self, action: #selector(avoidTapped), for: .touchUpInside)
        avoidButton.imageEdgeInsets = UIEdgeInsets(top: 0, left: -2, bottom: 0, right: 2)
        avoidButton.titleEdgeInsets = UIEdgeInsets(top: 0, left: 2, bottom: 0, right: -2)

        optionsStack.spacing = 8
        optionsScroll.showsHorizontalScrollIndicator = false
        optionsScroll.addSubview(optionsStack)
        optionsStack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            optionsStack.leadingAnchor.constraint(equalTo: optionsScroll.contentLayoutGuide.leadingAnchor),
            optionsStack.trailingAnchor.constraint(equalTo: optionsScroll.contentLayoutGuide.trailingAnchor),
            optionsStack.topAnchor.constraint(equalTo: optionsScroll.contentLayoutGuide.topAnchor),
            optionsStack.bottomAnchor.constraint(equalTo: optionsScroll.contentLayoutGuide.bottomAnchor),
            optionsStack.heightAnchor.constraint(equalTo: optionsScroll.frameLayoutGuide.heightAnchor),
        ])

        summaryLabel.font = Theme.font(.headline)
        summaryLabel.numberOfLines = 0
        costLabel.setContentHuggingPriority(.required, for: .horizontal)
        summaryRow.addArrangedSubview(summaryLabel)
        summaryRow.addArrangedSubview(Spacer(minLength: 6))
        summaryRow.addArrangedSubview(costLabel)
        tourLabel.label.lineBreakMode = .byTruncatingTail
        attributionLabel.adjustsFontSizeToFitWidth = true
        attributionLabel.minimumScaleFactor = 0.7

        trafficRow.onTap = { [weak model] in model?.openTraffic() }
        alongButton.onTap = { [weak model] in model?.openAlongRoute() }
        moreButton.onTap = { [weak self] in self?.showMoreMenu() }
        actionsRow.distribution = .fillEqually
        actionsRow.addArrangedSubview(alongButton)
        actionsRow.addArrangedSubview(moreButton)

        instructionsButton.contentHorizontalAlignment = .leading
        instructionsButton.onTap = { [weak model] in model?.showInstructions = true }

        calculateButton.onTap = { [weak model] in model?.calculateRoute() }
        startButton.onTap = { [weak model] in model?.startNavigation() }
        let bottom = HStack([calculateButton, startButton], spacing: 10, alignment: .fill)
        bottom.distribution = .fillEqually

        // Inhalt in einer Scroll-Ansicht: reicht der Platz nicht (Ziel-Liste, Musik, große Schrift), scrollt er,
        // und „Route berechnen“/„Starten“ bleiben unten sichtbar (früher ragte das Panel aus dem Bildschirm).
        let details = VStack([profilePicker, avoidButton.wrapLeading(), optionsScroll, summaryRow, attributionLabel, tourLabel, weatherRow,
                              trafficRow, actionsRow, elevation, instructionsButton.wrapLeading()], spacing: 10)
        detailsScroll.alwaysBounceVertical = false
        detailsScroll.addSubview(details)
        details.translatesAutoresizingMaskIntoConstraints = false
        let fullHeight = detailsScroll.heightAnchor.constraint(equalTo: details.heightAnchor)
        fullHeight.priority = UILayoutPriority(740)
        NSLayoutConstraint.activate([
            details.leadingAnchor.constraint(equalTo: detailsScroll.contentLayoutGuide.leadingAnchor),
            details.trailingAnchor.constraint(equalTo: detailsScroll.contentLayoutGuide.trailingAnchor),
            details.topAnchor.constraint(equalTo: detailsScroll.contentLayoutGuide.topAnchor),
            details.bottomAnchor.constraint(equalTo: detailsScroll.contentLayoutGuide.bottomAnchor),
            details.widthAnchor.constraint(equalTo: detailsScroll.frameLayoutGuide.widthAnchor),
            detailsScroll.heightAnchor.constraint(lessThanOrEqualTo: details.heightAnchor),
            fullHeight,
        ])
        detailsScroll.setContentCompressionResistancePriority(UILayoutPriority(100), for: .vertical)
        bottom.setContentCompressionResistancePriority(.required, for: .vertical)

        let stack = VStack([detailsScroll, bottom], spacing: 10)
        content.addSubview(stack)
        stack.pin(to: content, insets: UIEdgeInsets(top: 14, left: 14, bottom: 14, right: 14))
    }

    required init?(coder: NSCoder) { fatalError() }

    func refresh() {
        profilePicker.selectedSegmentIndex = RoutingProfile.allCases.firstIndex(of: settings.routingProfile) ?? 0
        profilePicker.tintColor = Theme.tint
        if #available(iOS 13.0, *) {
            profilePicker.selectedSegmentTintColor = Theme.card
            profilePicker.setTitleTextAttributes([.foregroundColor: Theme.label], for: .normal)
        }

        avoidButton.superview?.isHidden = !(settings.routingProfile == .car && model.activeTour == nil)
        avoidButton.setTitle(avoidSummary, for: .normal)
        avoidButton.setImage(Icon.image("arrow.triangle.branch", size: 12, weight: .semibold), for: .normal)
        avoidButton.tintColor = settings.avoidOptions.isActive ? Theme.accent : Theme.secondaryLabel

        if model.routeOptions.count > 1 {
            optionsScroll.isHidden = false
            summaryRow.isHidden = true
            rebuildOptions()
        } else {
            optionsScroll.isHidden = true
            if let route = model.lastRoute {
                summaryRow.isHidden = false
                summaryLabel.text = "\(FormatUtils.formatDuration(route.duration)) · \(FormatUtils.formatDistance(route.distance))"
                summaryLabel.textColor = Theme.label
                if let cost = model.fuelCost(meters: route.distance) {
                    costLabel.isHidden = false
                    costLabel.set("≈ \(FormatUtils.euro(cost))", icon: "fuelpump")
                    costLabel.setColor(Theme.secondaryLabel)
                } else {
                    costLabel.isHidden = true
                }
            } else {
                summaryRow.isHidden = true
            }
        }

        attributionLabel.text = model.routeAttribution
        attributionLabel.textColor = Theme.secondaryLabel
        attributionLabel.isHidden = model.routeAttribution == nil || model.lastRoute == nil

        if let tour = model.activeTour {
            tourLabel.isHidden = false
            tourLabel.set(L("GPX-Tour „%@“ · %@", tour.name, FormatUtils.formatDistance(tour.lengthMeters)), icon: "point.topleft.down.curvedto.point.bottomright.up")
            tourLabel.setColor(Theme.secondaryLabel)
        } else {
            tourLabel.isHidden = true
        }

        if let weather = model.routeWeather {
            weatherRow.isHidden = false
            weatherRow.set(weather)
        } else {
            weatherRow.isHidden = true
        }

        if settings.trafficRoutePanel, let traffic = model.routeTraffic, traffic.routeId == model.lastRoute?.id {
            trafficRow.isHidden = false
            trafficRow.set(traffic)
        } else {
            trafficRow.isHidden = true
        }

        actionsRow.isHidden = model.lastRoute == nil
        let preview = settings.routePreviewEnabled && model.lastRoute != nil
        if preview, let profile = model.elevationProfile {
            elevation.isHidden = false
            elevation.set(profile)
        } else {
            elevation.isHidden = true
        }
        instructionsButton.superview?.isHidden = !preview
        instructionsButton.tintColor = Theme.tint

        calculateButton.loading = model.routeLoading
        calculateButton.isEnabled = !model.routeLoading
        startButton.isEnabled = model.lastRoute != nil
        for button in [alongButton, moreButton, calculateButton, startButton] { button.refresh() }
    }

    private var avoidSummary: String {
        var parts: [String] = []
        if settings.avoidTolls { parts.append(L("Maut")) }
        if settings.avoidMotorways { parts.append(L("Autobahn")) }
        if settings.avoidFerries { parts.append(L("Fähren")) }
        return parts.isEmpty ? L("Meiden") : L("Meiden: %@", parts.joined(separator: ", "))
    }

    private func rebuildOptions() {
        let signature = model.routeOptions.map { "\($0.id)" }.joined() + "\(model.selectedRouteIndex)\(Theme.isDark)\(settings.accentHex)"
            + model.routeOptions.map { model.fuelCost(meters: $0.distance).map { "\($0)" } ?? "" }.joined()
        guard signature != optionsSignature else { return }
        optionsSignature = signature
        optionsStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (index, route) in model.routeOptions.enumerated() {
            let selected = index == model.selectedRouteIndex
            let color = selected ? Theme.buttonText : Theme.label
            var lines: [UIView] = [
                makeLabel(FormatUtils.formatDuration(route.duration), font: Theme.font(.headline), color: color),
                makeLabel(FormatUtils.formatDistance(route.distance), font: Theme.font(.caption1), color: color),
            ]
            if let cost = model.fuelCost(meters: route.distance) {
                lines.append(makeLabel("≈ \(FormatUtils.euro(cost))", font: Theme.font(.caption2), color: color))
            }
            let texts = VStack(lines, spacing: 2, alignment: .leading)
            texts.isUserInteractionEnabled = false
            let button = ActionButton(nil)
            button.onTap = { [weak model] in model?.selectRoute(index) }
            button.backgroundColor = selected ? Theme.accent : Theme.secondaryBackground
            button.layer.cornerRadius = 10
            button.addSubview(texts)
            texts.pin(to: button, insets: UIEdgeInsets(top: 8, left: 12, bottom: 8, right: 12))
            optionsStack.addArrangedSubview(button)
        }
    }

    // MARK: Aktionen

    @objc private func profileChanged() {
        let profiles = RoutingProfile.allCases
        let index = profilePicker.selectedSegmentIndex
        if profiles.indices.contains(index) { settings.routingProfile = profiles[index] }
    }

    @objc private func avoidTapped() {
        func item(_ title: String, _ keyPath: ReferenceWritableKeyPath<AppSettings, Bool>) -> UIAlertAction {
            let on = settings[keyPath: keyPath]
            return menuAction((on ? "✓ " : "") + title) { [weak self] in
                guard let self = self else { return }
                self.settings[keyPath: keyPath] = !on
                if self.model.lastRoute != nil { self.model.calculateRoute() }
            }
        }
        let menu = makeMenu([item(L("Maut meiden"), \.avoidTolls), item(L("Autobahn meiden"), \.avoidMotorways), item(L("Fähren meiden"), \.avoidFerries)])
        hostViewController?.presentActionSheet(menu, from: avoidButton)
    }

    private func showMoreMenu() {
        guard let host = hostViewController else { return }
        let menu = makeMenu([
            menuAction(L("Route speichern")) { [weak self, weak host] in
                guard let self = self else { return }
                let name = self.model.activeTour?.name ?? (self.model.waypoints.last?.label.components(separatedBy: ",").first ?? "")
                host?.askText(L("Route speichern"), message: L("Unter „Favoriten & Routen“ jederzeit wieder abrufbar."),
                              placeholder: L("Name"), initial: name, action: L("Speichern")) { [weak self] text in
                    self?.model.saveCurrentRoute(name: text)
                }
            },
            settings.arrivalPlanner ? menuAction(L("Ankommen um …")) { [weak self] in self?.model.openArrivalPlanner() } : nil,
            settings.routeOffline ? menuAction(L("Route offline sichern")) { [weak self] in self?.model.saveRouteOffline() } : nil,
        ])
        host.presentActionSheet(menu, from: moreButton)
    }
}

private extension UIView {
    /** Linksbündig in voller Breite (Knopf nur so breit wie nötig). */
    func wrapLeading() -> UIView {
        let wrapper = UIView()
        wrapper.addSubview(self)
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            leadingAnchor.constraint(equalTo: wrapper.leadingAnchor),
            trailingAnchor.constraint(lessThanOrEqualTo: wrapper.trailingAnchor),
            topAnchor.constraint(equalTo: wrapper.topAnchor),
            bottomAnchor.constraint(equalTo: wrapper.bottomAnchor),
        ])
        return wrapper
    }
}

/** Wetter am Ziel zur Ankunftszeit + erster Regen unterwegs (Open-Meteo). */
final class RouteWeatherRow: UIView {
    private let badge = WeatherBadgeView(size: 32)
    private let titleLabel = makeLabel(font: Theme.font(.caption1, .semibold), lines: 0)
    private let subtitleLabel = makeLabel(font: Theme.font(.caption2), lines: 0)

    override init(frame: CGRect) {
        super.init(frame: frame)
        let texts = VStack([titleLabel, subtitleLabel], spacing: 1, alignment: .leading)
        let row = HStack([badge, texts, Spacer()], spacing: 8)
        addSubview(row)
        row.pin(to: self)
    }

    required init?(coder: NSCoder) { fatalError() }

    func set(_ weather: RouteWeather) {
        guard let destination = weather.destination else {
            badge.isHidden = true
            titleLabel.text = nil
            subtitleLabel.text = nil
            return
        }
        badge.isHidden = false
        badge.set(code: destination.weatherCode)
        titleLabel.text = L("Am Ziel %@: %lld° %@", Fmt.time(destination.time), Int(destination.temperature.rounded()), WeatherCode.text(destination.weatherCode))
        titleLabel.textColor = Theme.label
        subtitleLabel.text = Self.subtitle(weather)
        subtitleLabel.textColor = weather.firstWet != nil ? Theme.orange : Theme.secondaryLabel
    }

    static func subtitle(_ weather: RouteWeather) -> String {
        if let wet = weather.firstWet {
            let probability = wet.precipitationProbability.map { " (\($0) %)" } ?? ""
            let km = Int((wet.alongMeters / 1000).rounded())
            return km == 0 ? L("Regen schon beim Start%@", probability) : L("Regen ab ca. km %lld%@", km, probability)
        }
        if let low = weather.minTemperature, let high = weather.maxTemperature, Int(high.rounded()) != Int(low.rounded()) {
            return L("Unterwegs trocken · %lld–%lld°", Int(low.rounded()), Int(high.rounded()))
        }
        return L("Unterwegs trocken")
    }
}

/** Mini-Höhenprofil mit Gesamtanstieg/-abstieg. */
final class ElevationChartView: UIView {
    private let caption = makeLabel(font: Theme.font(.caption1), lines: 0)
    private let chart = AreaLineChartView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        chart.size(height: 56)
        let stack = VStack([caption, chart], spacing: 4)
        addSubview(stack)
        stack.pin(to: self)
    }

    required init?(coder: NSCoder) { fatalError() }

    func set(_ profile: ElevationProfile) {
        caption.text = L("Anstieg %@ ↑ · Abstieg %@ ↓", FormatUtils.formatDistance(profile.ascentMeters), FormatUtils.formatDistance(profile.descentMeters))
        caption.textColor = Theme.secondaryLabel
        let minElevation = profile.points.map(\.elevationMeters).min() ?? 0
        chart.yMin = minElevation - 5
        chart.color = Theme.tint
        chart.points = profile.points.map { (x: $0.distanceMeters / 1000, y: $0.elevationMeters) }
    }
}

/** Anweisungsliste der gewählten Route als Blatt (halbe/volle Höhe). */
final class InstructionsViewController: FormViewController {
    private let instructions: [PreviewInstruction]
    private let route: OsrmRoute?

    init(instructions: [PreviewInstruction], route: OsrmRoute?) {
        self.instructions = instructions
        self.route = route
        super.init(title: L("Anweisungen"))
    }

    required init?(coder: NSCoder) { fatalError() }

    /** „bei km 4,2 · dann 1,3 km“ — Position des Manövers auf der Route und Strecke bis zum nächsten. */
    private func subtitle(_ item: PreviewInstruction, isLast: Bool) -> String {
        let km = (item.startMeters / 100).rounded() / 10
        let position = L("bei km %@", FormatUtils.decimal(km, digits: 1))
        guard !isLast, item.distance > 0 else { return position }
        return L("%@ · dann %@", position, FormatUtils.formatDistance(item.distance))
    }

    override func makeSections() -> [FormSection] {
        var sections: [FormSection] = []
        if let route = route {
            let summary = FormRow.plain("\(FormatUtils.formatDuration(route.duration)) · \(FormatUtils.formatDistance(route.distance))", id: "summary")
            summary.titleFont = Theme.font(.headline)
            sections.append(FormSection(id: "route", [summary]))
        }
        var rows: [FormRow] = []
        if instructions.isEmpty {
            rows.append(FormRow.plain(L("Keine Anweisungen vorhanden."), id: "empty").with { $0.titleColor = Theme.secondaryLabel })
        }
        for (index, item) in instructions.enumerated() {
            let icon = item.icon
            let text = item.text
            let detail = subtitle(item, isLast: index == instructions.count - 1)
            rows.append(FormRow.custom(id: "step\(index)", make: {
                let maneuver = ManeuverIconView()
                maneuver.set(icon, size: 20)
                let box = UIView()
                box.addSubview(maneuver)
                maneuver.translatesAutoresizingMaskIntoConstraints = false
                NSLayoutConstraint.activate([maneuver.centerXAnchor.constraint(equalTo: box.centerXAnchor),
                                             maneuver.centerYAnchor.constraint(equalTo: box.centerYAnchor)])
                box.size(width: 32)
                let title = makeLabel(text, font: Theme.font(.subheadline), lines: 0)
                let sub = makeLabel(detail, font: Theme.font(.caption1), color: Theme.secondaryLabel, lines: 0)
                let texts = VStack([title, sub], spacing: 3)
                return HStack([box, texts], spacing: 12, alignment: .center)
            }, update: { view in
                let stack = view as? UIStackView
                stack?.arrangedSubviews.first?.subviews.first?.tintColor = Theme.tint
                ((stack?.arrangedSubviews.last as? UIStackView)?.arrangedSubviews.first as? UILabel)?.textColor = Theme.label
            }))
        }
        sections.append(FormSection(id: "steps", rows))
        return sections
    }
}
