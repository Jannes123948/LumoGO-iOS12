import UIKit

// MARK: - Markierungen

/** „Eigene Markierungen“: Blitzer, Baustellen, Gefahren, Parkplätze, Notizen — setzen, ansehen, löschen. */
final class MarkersViewController: FormViewController, SheetSizing {
    private let model: AppModel
    private var markers = MarkerStore.list()
    private var note = ""
    var preferredDetents: [SheetDetent] { [.medium, .large] }

    init(model: AppModel) {
        self.model = model
        super.init(title: L("Markierungen"))
    }

    required init?(coder: NSCoder) { fatalError() }

    override func makeSections() -> [FormSection] {
        let grid = FormRow.custom(id: "kinds", make: { [weak self] in
            let kinds = MarkerKind.allCases
            let rows = stride(from: 0, to: kinds.count, by: 3).map { start -> UIStackView in
                let items: [UIView] = kinds[start..<min(start + 3, kinds.count)].map { kind in
                    let badge = FavoriteBadgeView(symbol: kind.symbol, colorHex: kind.colorHex, size: 40)
                    let label = makeLabel(kind.label, font: Theme.font(.caption1))
                    label.textAlignment = .center
                    label.tag = 1
                    let content = VStack([badge, label], spacing: 6, alignment: .center)
                    content.isUserInteractionEnabled = false
                    let button = ActionButton(nil)
                    button.addSubview(content)
                    content.pin(to: button)
                    button.onTap = {
                        guard let self = self else { return }
                        if self.model.addMarker(kind, note: self.note) {
                            self.note = ""
                            self.markers = MarkerStore.list()
                            self.reload()
                        }
                    }
                    return button
                }
                let row = UIStackView(arrangedSubviews: items + (0..<(3 - items.count)).map { _ in UIView() })
                row.distribution = .fillEqually
                row.spacing = 8
                return row
            }
            return VStack(rows, spacing: 12).padded(UIEdgeInsets(top: 6, left: 0, bottom: 6, right: 0))
        }, update: { view in
            func paint(_ view: UIView) {
                if let label = view as? UILabel, label.tag == 1 { label.textColor = Theme.label }
                view.subviews.forEach(paint)
            }
            paint(view)
        })
        var sections = [FormSection(id: "add", header: L("Hier markieren"),
                                    footer: L("Setzt die Markierung an deinem aktuellen Standort. Blitzer, Baustellen und Gefahren melden sich auf deiner Route vorher (siehe Einstellungen → Navigation → Warnungen). Nur auf diesem Gerät."), [
            FormRow.textField(L("Notiz (optional)"), id: "note", text: Bind(get: { [weak self] in self?.note ?? "" }, set: { [weak self] in self?.note = $0 })),
            grid,
        ])]
        var rows: [FormRow] = []
        if markers.isEmpty {
            rows.append(FormRow.plain(L("Noch keine Markierungen."), id: "none").with { $0.titleColor = Theme.secondaryLabel })
        }
        for marker in markers {
            rows.append(FormRow.custom(id: "marker:" + marker.id, make: {
                let badge = FavoriteBadgeView(symbol: marker.kind.symbol, colorHex: marker.kind.colorHex)
                let title = makeLabel(marker.title, lines: 0)
                let date = makeLabel(Fmt.dateTime(marker.createdAt), font: Theme.font(.caption1), color: Theme.secondaryLabel)
                return HStack([badge, VStack([title, date], spacing: 2)], spacing: 12)
            }, update: { view in
                (((view as? UIStackView)?.arrangedSubviews.last as? UIStackView)?.arrangedSubviews.first as? UILabel)?.textColor = Theme.label
            }).with { row in
                row.onTap = { [weak self] in
                    self?.model.showMarker(marker)
                    self?.dismiss(animated: true)
                }
                row.swipeActions = [.delete { [weak self] in
                    self?.model.removeMarker(id: marker.id)
                    self?.markers = MarkerStore.list()
                    self?.reload()
                }]
            })
        }
        sections.append(FormSection(id: "list", header: L("Meine Markierungen"), rows))
        return sections
    }
}

// MARK: - Mein Auto

/** „Mein Auto“: wo es steht, seit wann, Notiz, Parkuhr, zu Fuß hinführen. */
final class ParkingViewController: FormViewController, SheetSizing {
    private let model: AppModel
    private var note = ""
    private var usesDisc = false
    private var maxMinutes = 120
    private var paidUntil = ParkingTimer.suggestion()
    private var timePickerOpen = false
    /** Hält die Restzeit der Parkuhr aktuell. */
    private var ticker: Timer?
    var preferredDetents: [SheetDetent] { [.medium, .large] }

    init(model: AppModel) {
        self.model = model
        super.init(title: L("Mein Auto"))
        note = model.parkedCar?.note ?? ""
        onDone = { [weak self] in
            guard let self = self else { return }
            self.model.setParkingNote(self.note)
            self.dismiss(animated: true)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
            if self?.model.parkedCar?.expires != nil { self?.reload() }
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        ticker?.invalidate()
        ticker = nil
        if model.parkedCar != nil { model.setParkingNote(note) }
    }

    private func parkedSince(_ date: Date) -> String {
        let minutes = Int(Date().timeIntervalSince(date) / 60)
        let time = Fmt.smart(date)
        let ago: String
        if minutes < 1 { ago = L("gerade eben") }
        else if minutes < 60 { ago = L("vor %lld min", minutes) }
        else if minutes < 24 * 60 { ago = L("vor %lld h %lld min", minutes / 60, minutes % 60) }
        else { ago = L("vor %lld Tagen", minutes / (24 * 60)) }
        return L("Geparkt %@ · %@", time, ago)
    }

    private func distanceText(_ car: ParkedCar) -> String? {
        guard let position = model.currentPosition else { return nil }
        let meters = GeoUtils.distanceMeters(position, car.point)
        if meters < 25 { return L("Du bist am Auto") }
        // Gehtempo ≈ 4,5 km/h, Umwege grob mit 1,3 eingerechnet.
        let minutes = max(1, Int((meters * 1.3 / 1.25 / 60).rounded()))
        return L("%@ Luftlinie · ca. %lld min zu Fuß", FormatUtils.formatDistance(meters), minutes)
    }

    /** Parkuhr: läuft sie, Restzeit und Ausschalten, sonst Parkschein oder Parkscheibe stellen. */
    private func timerSection(_ car: ParkedCar) -> FormSection {
        var rows: [FormRow] = []
        if let expires = car.expires {
            let status = FormRow.custom(id: "timerStatus", make: { ParkingTimerStatusView() },
                                        update: { ($0 as? ParkingTimerStatusView)?.update(car, expires: expires) })
            status.trailingKey = ParkingTimerStatusView.detailText(car, expires: expires)
            rows.append(status)
            if car.disc == nil {
                rows.append(FormRow.button(L("30 Minuten verlängern")) { [weak self] in
                    self?.model.setParkingTimer(expires: max(expires, Date()).addingTimeInterval(1800))
                })
            }
            rows.append(FormRow.button(L("Parkuhr ausschalten"), role: .destructive) { [weak self] in self?.model.setParkingTimer(expires: nil) })
        } else {
            rows.append(FormRow.segmented([L("Parkschein"), L("Parkscheibe")], id: "timerKind",
                                          selection: Bind(get: { [weak self] in self?.usesDisc == true ? 1 : 0 }, set: { [weak self] kind in
                                              self?.usesDisc = kind == 1
                                              self?.reload()
                                          })))
            let disc = ParkingTimer.discTime(parkedAt: car.date)
            let discEnd = disc.addingTimeInterval(Double(maxMinutes) * 60)
            if usesDisc {
                rows.append(FormRow.picker(L("Höchstparkdauer"), options: ParkingTimer.durations.map { (FormatUtils.formatDuration(Double($0) * 60), $0) },
                                           selection: Bind(get: { [weak self] in self?.maxMinutes ?? 120 }, set: { [weak self] minutes in
                                               self?.maxMinutes = minutes
                                               self?.reload()
                                           })))
                rows.append(FormRow.plain(L("Parkscheibe stellen auf"), value: Fmt.time(disc)))
                rows.append(FormRow.plain(L("Parken bis"), value: Fmt.smart(discEnd)))
            } else {
                rows.append(FormRow.button(L("Bezahlt bis"), id: "paidUntil", role: .plain, value: Fmt.time(paidUntil)) { [weak self] in
                    self?.timePickerOpen.toggle()
                    self?.reload()
                })
                if timePickerOpen {
                    rows.append(FormRow.custom(id: "paidUntilPicker", make: { [weak self] in
                        let picker = UIDatePicker()
                        picker.datePickerMode = .time
                        picker.date = self?.paidUntil ?? Date()
                        if #available(iOS 13.4, *) { picker.preferredDatePickerStyle = .wheels }
                        picker.addAction(for: .valueChanged) {
                            self?.paidUntil = picker.date
                            self?.reload()
                        }
                        return picker
                    }))
                }
            }
            rows.append(FormRow.button(L("Parkuhr starten")) { [weak self] in
                guard let self = self else { return }
                self.timePickerOpen = false
                if self.usesDisc {
                    self.model.setParkingTimer(expires: discEnd, disc: disc)
                } else {
                    self.model.setParkingTimer(expires: ParkingTimer.next(self.paidUntil))
                }
            }.labelIcon("timer").disabled(usesDisc && discEnd <= Date()))
        }
        return FormSection(id: "timer", header: L("Parkuhr"), footer: L("LumoGo erinnert dich rechtzeitig zum Losgehen und noch einmal, wenn die Parkzeit abläuft. Der Fußweg zählt von dort, wo LumoGo zuletzt offen war. Die Parkscheibe wird nach deutscher Regel auf die nächste halbe Stunde gestellt."), rows)
    }

    override func makeSections() -> [FormSection] {
        guard let car = model.parkedCar else {
            return [FormSection(id: "none", footer: L("Kommst du mit dem Auto am Ziel an, merkt sich LumoGo automatisch, wo es steht."), [
                FormRow.plain(L("Kein Parkplatz gemerkt"), id: "noCar").labelIcon("car"),
                FormRow.button(L("Hier geparkt (aktueller Standort)")) { [weak self] in self?.model.rememberParkingHere() },
            ])]
        }
        let address = car.address ?? L("Adresse wird gesucht …")
        let lines = [parkedSince(car.date), distanceText(car)].compactMap { $0 }
        let header = FormRow.custom(id: "car", make: {
            let icon = UIImageView(image: Icon.image("car.fill", size: 22))
            icon.tintColor = .white
            icon.contentMode = .center
            icon.backgroundColor = UIColor(red: 0.08, green: 0.4, blue: 0.85, alpha: 1)
            icon.layer.cornerRadius = 14
            icon.clipsToBounds = true
            icon.size(width: 52, height: 52)
            let title = makeLabel(nil, font: Theme.font(.headline), lines: 0)
            let details = makeLabel(nil, font: Theme.font(.subheadline), lines: 0)
            return HStack([icon, VStack([title, details], spacing: 3)], spacing: 14).padded(UIEdgeInsets(top: 4, left: 0, bottom: 4, right: 0))
        }, update: { view in
            guard let texts = (view.subviews.first as? UIStackView)?.arrangedSubviews.last as? UIStackView,
                  let title = texts.arrangedSubviews.first as? UILabel, let details = texts.arrangedSubviews.last as? UILabel else { return }
            title.text = address
            title.textColor = car.address == nil ? Theme.secondaryLabel : Theme.label
            details.text = lines.joined(separator: "\n")
            details.textColor = Theme.secondaryLabel
        })
        header.trailingKey = address + lines.joined()

        let walk = FormRow.custom(id: "walk", bare: true, make: { [weak self] in
            FilledButton(L("Zu Fuß hinführen"), icon: "figure.walk", large: true, font: Theme.font(.headline)) { self?.model.walkToCar() }
        }, update: { ($0 as? FilledButton)?.refresh() })

        return [
            FormSection(id: "car", [header]),
            FormSection(id: "actions", [walk, FormRow.button(L("Auf der Karte zeigen")) { [weak self] in self?.model.showParkedCar() }.labelIcon("map")]),
            FormSection(id: "note", header: L("Notiz"), [
                FormRow.textField(L("z. B. Parkdeck 3, Platz 112"), id: "noteField",
                                  text: Bind(get: { [weak self] in self?.note ?? "" }, set: { [weak self] in self?.note = $0 })),
            ]),
            timerSection(car),
            FormSection(id: "manage", footer: L("Der Parkplatz wird automatisch gemerkt, wenn du mit dem Auto am Ziel ankommst (oder die Navigation kurz davor beendest). Fährst du am Auto los, wird er wieder vergessen."), [
                FormRow.button(L("Hier geparkt (aktueller Standort)")) { [weak self] in self?.model.rememberParkingHere() },
                FormRow.button(L("Parkplatz vergessen"), role: .destructive) { [weak self] in
                    self?.confirm(L("Parkplatz vergessen?"), action: L("Vergessen")) {
                        self?.model.forgetParking()
                        self?.dismiss(animated: true)
                    }
                },
            ]),
        ]
    }
}

// MARK: - Ankommen um …

/** „Ankommen um …“: gewünschte Ankunft → Losfahrzeit, Erinnerung; Termine mit Ort aus dem Kalender. */
final class ArrivalPlannerViewController: FormViewController, SheetSizing {
    private let model: AppModel
    private var settings: AppSettings { model.settings }
    private var arrival = Date()
    private var pending: Date?
    private lazy var calendar = CalendarTripsProvider(model: model) { [weak self] in self?.reload() }
    private var pickerOpen = false
    var preferredDetents: [SheetDetent] { [.medium, .large] }

    init(model: AppModel) {
        self.model = model
        super.init(title: L("Ankommen um …"))
        let duration = model.lastRoute?.duration ?? 0
        // Vorgabe: Termin bzw. jetzt + Fahrzeit + Puffer, auf 5 Minuten aufgerundet.
        let base = model.plannedArrival ?? Date().addingTimeInterval(duration + Double(model.settings.departureBuffer + 15) * 60)
        let minutes = (base.timeIntervalSinceReferenceDate / 300).rounded(.up) * 300
        arrival = model.plannedArrival ?? Date(timeIntervalSinceReferenceDate: minutes)
        model.plannedArrival = nil
        loadPending()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func loadPending(after delay: Double = 0) {
        Job.run {
            if delay > 0 { try Job.sleep(seconds: delay) }
            let pending = DeparturePlanner.pendingReminder()
            DispatchQueue.main.async { [weak self] in
                self?.pending = pending
                self?.reload()
            }
        }
    }

    private var duration: Double { model.lastRoute?.duration ?? 0 }
    private var departure: Date {
        DeparturePlanner.departure(arrival: arrival, durationSeconds: duration, bufferMinutes: settings.departureBuffer)
    }
    private var destinationName: String {
        model.waypoints.last.map { $0.label.components(separatedBy: ",").first ?? $0.label } ?? L("Ziel")
    }

    override func makeSections() -> [FormSection] {
        var sections: [FormSection] = []
        if model.lastRoute != nil {
            let destination = FormRow.plain(destinationName, id: "destination").with {
                $0.titleFont = Theme.font(.headline)
                $0.icon = FormIcon("mappin.circle.fill", .clear, foreground: Theme.tint)
            }
            let arrivalRow = FormRow.button(L("Ankunft"), id: "arrivalRow", role: .plain, value: Fmt.dateTime(arrival)) { [weak self] in
                self?.pickerOpen.toggle()
                self?.reload()
            }
            var rows = [destination, arrivalRow]
            if pickerOpen {
                rows.append(FormRow.custom(id: "datePicker", make: { [weak self] in
                    let picker = UIDatePicker()
                    picker.datePickerMode = .dateAndTime
                    picker.minimumDate = Date()
                    picker.minuteInterval = 5
                    picker.date = self?.arrival ?? Date()
                    if #available(iOS 13.4, *) { picker.preferredDatePickerStyle = .wheels }
                    picker.addAction(for: .valueChanged) {
                        self?.arrival = picker.date
                        self?.reload()
                    }
                    return picker
                }))
            }
            rows.append(FormRow.intStepper(L("Puffer"), icon: FormIcon("hourglass", SysColor.orange),
                                           value: settings.bind(\.departureBuffer), in: 0...90, step: 5).with {
                $0.value = L("%lld Min.", self.settings.departureBuffer)
            })
            sections.append(FormSection(id: "plan", footer: L("Fahrzeit laut Route %@ — ohne aktuelle Verkehrslage, deshalb der Puffer.", FormatUtils.formatDuration(duration)), rows))

            let departure = self.departure
            let late = departure < Date()
            let lateText = L("Das ist schon vorbei — bei sofortiger Abfahrt Ankunft gegen %@.", Fmt.time(Date().addingTimeInterval(duration)))
            let departureRow = FormRow.custom(id: "departure", make: {
                let caption = makeLabel(L("Losfahren um"), font: Theme.font(.subheadline), color: Theme.secondaryLabel)
                let time = makeLabel(nil, font: Theme.system(34, .bold, monospaced: true))
                let warning = makeLabel(nil, font: Theme.font(.footnote), color: Theme.red, lines: 0)
                return VStack([caption, time, warning], spacing: 4, alignment: .leading).padded(UIEdgeInsets(top: 4, left: 0, bottom: 4, right: 0))
            }, update: { view in
                guard let stack = view.subviews.first as? UIStackView, let labels = stack.arrangedSubviews as? [UILabel] else { return }
                labels[0].textColor = Theme.secondaryLabel
                labels[1].text = Fmt.smart(departure)
                labels[1].textColor = Theme.label
                labels[2].text = lateText
                labels[2].isHidden = !late
            })
            departureRow.trailingKey = "\(late)"
            var reminderRows = [departureRow]
            reminderRows.append(FormRow.custom(id: "remind", bare: true, make: { [weak self] in
                FilledButton(L("Zur Losfahrzeit erinnern"), icon: "bell.badge.fill", large: true) {
                    guard let self = self else { return }
                    self.model.scheduleDeparture(arrival: self.arrival)
                    self.loadPending(after: 0.5)
                }
            }, update: { view in
                (view as? FilledButton)?.isEnabled = !late
            }))
            if let pending = pending {
                reminderRows.append(FormRow.button(L("Löschen"), id: "deleteReminder", role: .destructive) { [weak self] in
                    DeparturePlanner.cancelReminder()
                    self?.pending = nil
                    self?.reload()
                }.with { row in
                    row.titleFont = Theme.font(.subheadline)
                    row.trailingView(key: "pending") { UIView() }
                    let label = L("Erinnerung um %@", Fmt.time(pending))
                    row.title = label
                    row.icon = FormIcon("bell.fill", .clear, foreground: Theme.tint)
                    row.titleColor = Theme.label
                    row.value = L("Löschen")
                })
            }
            sections.append(FormSection(id: "reminder", footer: L("Tippen auf die Mitteilung startet direkt die Navigation."), reminderRows))
        }
        if settings.calendarTrips {
            sections.append(calendar.section())
        }
        return sections
    }
}
