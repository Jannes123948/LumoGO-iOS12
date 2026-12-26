import UIKit

// MARK: - Auf der Route suchen

/** „Auf der Route suchen“: Kategorie wählen, Treffer entlang der Strecke, Antippen = Zwischenstopp. */
final class AlongRouteViewController: FormViewController, SheetSizing {
    private let model: AppModel
    private var settings: AppSettings { model.settings }
    private var category: AlongRouteCategory = .fuel
    private var results: [AlongRoutePlace] = []
    private var loading = false
    private var error: String?
    private var job: Job?
    var preferredDetents: [SheetDetent] { [.medium, .large] }

    init(model: AppModel) {
        self.model = model
        super.init(title: L("Auf der Route"))
        doneButtonAllowed = false
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: L("Schließen"), style: .plain, target: self, action: #selector(close))
        super.viewDidLoad()
        if results.isEmpty && !loading { load() }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isBeingDismissed || navigationController?.isBeingDismissed == true { job?.cancel() }
    }

    @objc private func close() { dismiss(animated: true) }

    override func makeSections() -> [FormSection] {
        let selected = category
        let chips = FormRow.custom(id: "categories", make: { [weak self] in
            let scroll = UIScrollView()
            scroll.showsHorizontalScrollIndicator = false
            let stack = UIStackView()
            stack.spacing = 8
            for item in AlongRouteCategory.allCases {
                let button = ActionButton(item.label, icon: item.symbol, font: Theme.font(.subheadline, .semibold))
                button.contentEdgeInsets = UIEdgeInsets(top: 8, left: 14, bottom: 8, right: 14)
                button.tag = AlongRouteCategory.allCases.firstIndex(of: item) ?? 0
                button.onTap = {
                    self?.category = item
                    self?.load()
                }
                stack.addArrangedSubview(button)
            }
            scroll.addSubview(stack)
            stack.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
                stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
                stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 4),
                stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -4),
                scroll.frameLayoutGuide.heightAnchor.constraint(equalTo: stack.heightAnchor, constant: 8),
            ])
            return scroll
        }, update: { view in
            let stack = view.subviews.compactMap { $0 as? UIStackView }.first
            for case let button as ActionButton in stack?.arrangedSubviews ?? [] {
                let isSelected = AlongRouteCategory.allCases[button.tag] == selected
                button.backgroundColor = isSelected ? Theme.accent : Theme.secondaryBackground
                button.tintColor = isSelected ? Theme.buttonText : Theme.label
                button.setTitleColor(isSelected ? Theme.buttonText : Theme.label, for: .normal)
                button.layoutIfNeeded()
                button.layer.cornerRadius = button.bounds.height / 2
            }
        })
        chips.trailingKey = selected.rawValue
        let priceNote = category == .fuel && !settings.tankerkoenigKey.isEmpty ? " · mit Spritpreisen" : ""
        var sections = [FormSection(id: "chips", footer: L("Die nächsten %lld km, bis %lld m neben der Route%@.", settings.alongRouteKm, settings.alongRouteCorridor, priceNote), [chips])]

        var rows: [FormRow] = []
        if loading {
            rows.append(FormRow.loading(L("Suche entlang der Route …")))
        } else if let error = error {
            rows.append(FormRow.plain(error, id: "error").labelIcon("exclamationmark.triangle").with { $0.titleColor = Theme.secondaryLabel; $0.icon?.foreground = Theme.secondaryLabel })
            rows.append(FormRow.button(L("Erneut versuchen")) { [weak self] in self?.load() })
        } else if results.isEmpty {
            rows.append(FormRow.plain(L("Nichts gefunden — in den Einstellungen (Navigation) lässt sich der Suchbereich vergrößern."), id: "empty").with { $0.titleColor = Theme.secondaryLabel })
        }
        for place in results {
            rows.append(FormRow.custom(id: "place:" + place.id, make: {
                let distance = makeLabel(FormatUtils.formatDistance(place.alongMeters), font: Theme.font(.subheadline, .bold).monospacedDigits)
                distance.textAlignment = .center
                let detour = makeLabel(L("+%lld Min.", place.detourMinutes), font: Theme.font(.caption2), color: Theme.secondaryLabel)
                detour.textAlignment = .center
                let left = VStack([distance, detour], spacing: 2, alignment: .center)
                left.size(width: 66)
                var texts: [UIView] = [makeLabel(place.name, font: Theme.font(.subheadline, .semibold), lines: 2)]
                if let fuelType = place.fuelType {
                    texts.append(FuelPriceView(type: fuelType, price: place.price).wrappedLeading())
                } else if let detail = place.detail {
                    texts.append(makeLabel(detail, font: Theme.font(.caption1), color: place.price != nil ? Theme.green : Theme.secondaryLabel, lines: 0))
                }
                let plus = makeIcon("plus.circle.fill", size: 20, color: Theme.tint)
                return HStack([left, VStack(texts, spacing: 2), plus], spacing: 12, alignment: .top)
            }, update: { view in
                let stack = view as? UIStackView
                ((stack?.arrangedSubviews.first as? UIStackView)?.arrangedSubviews.first as? UILabel)?.textColor = Theme.label
                ((stack?.arrangedSubviews[1] as? UIStackView)?.arrangedSubviews.first as? UILabel)?.textColor = Theme.label
                stack?.arrangedSubviews.last?.tintColor = Theme.tint
            }).with { row in
                row.onTap = { [weak self] in
                    self?.model.addStopOnRoute(place)
                    self?.dismiss(animated: true)
                }
            })
        }
        sections.append(FormSection(id: "results", rows))
        return sections
    }

    private func load() {
        job?.cancel()
        loading = true
        error = nil
        results = []
        reload()
        let selected = category
        let search = model.searchAlongRoute(selected)
        let sortByPrice = settings.fuelSortByPrice
        job = Job.run { [weak self] in
            var found: [AlongRoutePlace] = []
            var failure: String?
            do {
                found = try search()
            } catch AppError.offlineMode {
                failure = L("Braucht Internet (Offline-Modus ist an).")
            } catch {
                failure = L("Suche fehlgeschlagen (Server überlastet?).")
            }
            if Job.isCancelled { return }
            // Bei Tankstellen mit Preis: günstigste zuerst, wenn so eingestellt.
            if selected == .fuel, sortByPrice, found.contains(where: { $0.price != nil }) {
                found.sort { ($0.price ?? .infinity, $0.alongMeters) < ($1.price ?? .infinity, $1.alongMeters) }
            }
            DispatchQueue.main.async {
                guard let self = self, selected == self.category else { return }
                self.results = found
                self.error = failure
                self.loading = false
                self.reload()
            }
        }
    }
}

extension UIView {
    /** Linksbündig, nur so breit wie nötig. */
    func wrappedLeading() -> UIView {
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

// MARK: - Wetter

/** Wetter-Knopf: hier jetzt und in einer Stunde, dazu das Wetter entlang der (restlichen) Strecke. */
final class WeatherViewController: FormViewController, SheetSizing {
    private let model: AppModel
    private var here: (now: RouteWeatherPoint, inOneHour: RouteWeatherPoint)?
    private var hereError: String?
    private var route: RouteWeather?
    private var routeError: String?
    var preferredDetents: [SheetDetent] { [.medium, .large] }

    init(model: AppModel) {
        self.model = model
        super.init(title: L("Wetter"))
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        let refresh = UIRefreshControl()
        refresh.addAction(for: .valueChanged) { [weak self] in self?.load() }
        refreshControl = refresh
        load()
    }

    private func title(_ index: Int, count: Int, point: RouteWeatherPoint) -> String {
        if index == 0 { return model.navigationActive ? L("Hier") : L("Start") }
        if index == count - 1 { return L("Am Ziel") }
        return "km \(Int((point.alongMeters / 1000).rounded()))"
    }

    override func makeSections() -> [FormSection] {
        var hereRows: [FormRow] = []
        if let here = here {
            hereRows = [weatherRow(L("Jetzt"), here.now, id: "now"), weatherRow(L("In 1 Stunde"), here.inOneHour, id: "hour")]
        } else if let error = hereError {
            hereRows = [FormRow.plain(error, id: "hereError").with { $0.titleColor = Theme.secondaryLabel }]
        } else {
            hereRows = [FormRow.loading(L("Wird geladen …"), id: "hereLoading")]
        }
        var sections = [FormSection(id: "here", header: L("Hier"), hereRows)]
        if model.weatherRoute() != nil || route != nil {
            var rows: [FormRow] = []
            if let route = route {
                for (index, point) in route.points.enumerated() {
                    rows.append(weatherRow(title(index, count: route.points.count, point: point), point, id: "route\(index)", showTime: true))
                }
            } else if let error = routeError {
                rows.append(FormRow.plain(error, id: "routeError").with { $0.titleColor = Theme.secondaryLabel })
            } else {
                rows.append(FormRow.loading(L("Wird geladen …"), id: "routeLoading"))
            }
            sections.append(FormSection(id: "route", header: model.navigationActive ? L("Auf der restlichen Strecke") : L("Auf der Strecke"),
                                        footer: L("Jeweils zur voraussichtlichen Durchfahrtszeit. Daten: Open-Meteo."), rows))
        }
        if let warnings = model.weatherOnRoute, warnings.routeId == model.lastRoute?.id, !warnings.items.isEmpty {
            let model = self.model
            sections.append(FormSection(id: "warnings", header: L("Unwetter auf der Route"), footer: L("Quelle: Deutscher Wetterdienst"), warnings.items.map { item in
                FormRow.custom(id: "warning:" + item.id, make: {
                    let row = RouteWarningsRowView()
                    row.onTap = { model.openWeatherWarnings() }
                    return row
                }, update: { ($0 as? RouteWarningsRowView)?.set([item]) })
            }))
        }
        return sections
    }

    /** Eine Zeile: Symbol, Bezeichnung (+ Uhrzeit), Wettertext, Temperatur, Regenwahrscheinlichkeit. */
    private func weatherRow(_ title: String, _ point: RouteWeatherPoint, id: String, showTime: Bool = false) -> FormRow {
        var parts = [WeatherCode.text(point.weatherCode)]
        if let probability = point.precipitationProbability { parts.append(L("Regen %lld %%", probability)) }
        if point.precipitation >= 0.1 { parts.append(FormatUtils.decimal(point.precipitation, digits: 1) + " mm") }
        let detail = parts.joined(separator: " · ")
        let heading = showTime ? "\(title) · \(Fmt.time(point.time))" : title
        let row = FormRow.custom(id: id, make: {
            let badge = WeatherBadgeView(size: 40)
            badge.set(code: point.weatherCode)
            let titleLabel = makeLabel(heading, font: Theme.font(.subheadline, .semibold))
            let detailLabel = makeLabel(detail, font: Theme.font(.caption1), color: point.isWet ? Theme.orange : Theme.secondaryLabel, lines: 0)
            let temperature = makeLabel("\(Int(point.temperature.rounded()))°", font: Theme.font(.title2, .semibold).monospacedDigits)
            temperature.setContentHuggingPriority(.required, for: .horizontal)
            temperature.setContentCompressionResistancePriority(.required, for: .horizontal)
            return HStack([badge, VStack([titleLabel, detailLabel], spacing: 2), Spacer(), temperature], spacing: 12)
                .padded(UIEdgeInsets(top: 2, left: 0, bottom: 2, right: 0))
        }, update: { view in
            guard let stack = view.subviews.first as? UIStackView else { return }
            ((stack.arrangedSubviews[1] as? UIStackView)?.arrangedSubviews.first as? UILabel)?.textColor = Theme.label
            (stack.arrangedSubviews.last as? UILabel)?.textColor = Theme.label
        })
        row.trailingKey = heading + detail + "\(point.temperature)"
        return row
    }

    private func load() {
        hereError = nil
        routeError = nil
        let position = model.currentPosition
        let routeInfo = model.weatherRoute()
        Job.run { [weak self] in
            let (hereResult, routeResult) = Job.both({ () -> Result<(now: RouteWeatherPoint, inOneHour: RouteWeatherPoint), Error>? in
                guard let position = position else { return nil }
                do { return .success(try WeatherClient.here(position)) } catch { return .failure(error) }
            }, { () -> Result<RouteWeather, Error>? in
                guard let routeInfo = routeInfo else { return nil }
                do { return .success(try WeatherClient.forecast(along: routeInfo.line, durationSeconds: routeInfo.duration)) } catch { return .failure(error) }
            })
            DispatchQueue.main.async {
                guard let self = self else { return }
                switch hereResult {
                case .success(let value)?: self.here = value
                case .failure?: self.hereError = L("Wetter konnte nicht geladen werden.")
                case nil: self.hereError = L("Standort noch nicht verfügbar.")
                }
                switch routeResult {
                case .success(let value)?: self.route = value
                case .failure?: self.routeError = L("Wetter auf der Strecke konnte nicht geladen werden.")
                case nil: self.route = nil
                }
                self.refreshControl?.endRefreshing()
                self.reload()
            }
        }
    }
}
