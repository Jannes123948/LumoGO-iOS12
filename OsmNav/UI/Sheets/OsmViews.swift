import UIKit

/** Anzeige eines OSM-Tempowerts („50“ → „50 km/h“, „none“ → „Unbegrenzt“). */
func osmSpeedLabel(_ value: String) -> String {
    if value.isEmpty { return L("Unbekannt") }
    if value == "none" { return L("Unbegrenzt") }
    return Int(value) != nil ? "\(value) km/h" : value
}

/** OpenStreetMap-Übersicht (aus „Mehr“, dem Knopf links und den Einstellungen). */
final class OsmViewController: FormViewController, SheetSizing {
    private let model: AppModel
    private var settings: AppSettings { model.settings }
    private var busy = false
    var preferredDetents: [SheetDetent] { [.large] }

    init(model: AppModel) {
        self.model = model
        super.init(title: "OpenStreetMap")
        for name in [OsmAccount.changed, SpeedFixStore.changed] {
            NotificationCenter.default.addObserver(self, selector: #selector(externalChange), name: name, object: nil)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func externalChange() { reload() }

    override func makeSections() -> [FormSection] {
        var report: [FormRow] = []
        if settings.osmReport {
            report.append(FormRow.button(L("Kartenfehler melden"), id: "report", icon: FormIcon("exclamationmark.bubble.fill", SysColor.red), role: .normal) { [weak self] in
                guard let self = self else { return }
                let model = self.model
                self.dismiss(animated: true) { model.startNotePicking() }
            })
        }
        report.append(FormRow.toggle(L("„Kartenfehler melden“ anbieten"), id: "t-report", icon: FormIcon("text.bubble", SysColor.orange),
                                     isOn: settings.bind(\.osmReport)))
        report.append(FormRow.toggle(L("Hinweise auf der Karte"), id: "t-notes", icon: FormIcon("mappin.and.ellipse", SysColor.teal),
                                     isOn: settings.bind(\.osmNotesOnMap)))

        var fixes: [FormRow] = [FormRow.toggle(L("Tempolimit korrigieren"), id: "t-speed", icon: FormIcon("gauge.medium", SysColor.red),
                                               isOn: settings.bind(\.osmSpeedFix))]
        let list = SpeedFixStore.list()
        if list.isEmpty {
            fixes.append(FormRow.plain(L("Noch nichts gemerkt."), id: "nofix").with { $0.titleColor = Theme.secondaryLabel })
        }
        for fix in list {
            let row = FormRow.link(fix.name.isEmpty ? L("Straße ohne Namen") : fix.name, id: "fix:" + fix.id,
                                   subtitle: L("Angezeigt: %@ · %@", osmSpeedLabel(fix.shown),
                                               DateFormatter.localizedString(from: fix.date, dateStyle: .medium, timeStyle: .short))) { [weak self] in
                guard let self = self else { return nil }
                return SpeedFixViewController(model: self.model, fix: fix)
            }
            row.swipeActions = [.delete { SpeedFixStore.remove(id: fix.id) }]
            fixes.append(row)
        }

        let server = OsmServer.current
        let account = OsmAccount.shared
        var accountRows: [FormRow] = [
            FormRow.plain(L("Konto"), id: "account", value: account.isLoggedIn() ? (account.userName() ?? L("Angemeldet")) : L("Nicht angemeldet"),
                          icon: FormIcon("person.crop.circle", SysColor.blue)),
        ]
        if account.isLoggedIn() {
            accountRows.append(FormRow.button(L("Abmelden"), id: "logout", role: .destructive) { OsmAccount.shared.logout() })
        } else if !server.clientId.isEmpty {
            accountRows.append(FormRow.button(busy ? L("Anmeldung läuft …") : L("Mit OpenStreetMap anmelden"), id: "login", role: .normal) { [weak self] in
                self?.login()
            })
        }
        accountRows.append(FormRow.textField(L("Client-ID"), id: "clientid",
                                             text: Bind(get: { OsmServer.current.clientId }, set: { [weak self] in
                                                 OsmServer.current.clientId = $0
                                                 self?.reload()
                                             }), title: L("Client-ID")))
        accountRows.append(FormRow.toggle(L("Testserver verwenden"), id: "dev",
                                          isOn: Bind(get: { OsmServer.current == .dev }, set: { [weak self] on in
                                              UserDefaults.standard.set(on, forKey: "osm_dev_server")
                                              self?.model.reloadOsmNotes()
                                              self?.reload()
                                          })))

        return [
            FormSection(id: "notes", header: L("Hinweise"),
                        footer: L("Meldungen gehen als öffentlicher Hinweis an die OpenStreetMap-Gemeinschaft (ohne Anmeldung anonym). Freiwillige prüfen sie und korrigieren die Karte. Hinweise anderer erscheinen ab Stadtteil-Zoom als Sprechblasen."),
                        report),
            FormSection(id: "fixes", header: L("Tempolimits zum Prüfen"),
                        footer: L("Stimmt während der Fahrt das Tempolimit-Schild nicht, tippe darauf: Die Stelle landet hier, und du korrigierst sie in Ruhe nach der Fahrt. Im Stand öffnet sich das Formular sofort."),
                        fixes),
            FormSection(id: "account", header: L("OpenStreetMap-Konto"),
                        footer: L("Nur für Tempolimit-Korrekturen und Kommentare nötig. Einmalig auf openstreetmap.org unter „Meine Einstellungen → OAuth 2-Anwendungen“ eine Anwendung registrieren: Name „LumoGo“, Weiterleitungs-URL „lumogo://osm-oauth“, „Vertrauliche Anwendung“ aus, Rechte „Benutzereinstellungen lesen“, „Karte bearbeiten“ und „Hinweise bearbeiten“. Die angezeigte Client-ID hier eintragen. Der Testserver braucht eine eigene Registrierung auf master.apis.dev.openstreetmap.org."),
                        accountRows),
        ]
    }

    private func login() {
        guard !busy else { return }
        busy = true
        reload()
        OsmAccount.shared.login(from: view.window) { [weak self] result in
            self?.busy = false
            self?.reload()
            if case .failure(let error) = result { self?.showAlert(L("Hinweis"), message: error.localizedDescription) }
        }
    }
}

/** Ein Hinweis mit Verlauf; angemeldet kann man kommentieren. */
final class NoteViewController: FormViewController, SheetSizing {
    private let model: AppModel
    private var note: OsmNote
    private var comment = ""
    private var sending = false
    var preferredDetents: [SheetDetent] { [.medium, .large] }

    init(model: AppModel, note: OsmNote) {
        self.model = model
        self.note = note
        super.init(title: L("Hinweis #%lld", note.id))
    }

    required init?(coder: NSCoder) { fatalError() }

    override func makeSections() -> [FormSection] {
        var sections: [FormSection] = []
        let history = note.comments.enumerated().map { index, entry in
            FormRow.plain("\(entry.user ?? L("Anonym")) · \(entry.date)", id: "c\(index)", subtitle: entry.text.isEmpty ? nil : entry.text)
        }
        sections.append(FormSection(id: "history", history))
        if OsmAccount.shared.isLoggedIn() {
            sections.append(FormSection(id: "comment", [
                FormRow.textField(L("Kommentar"), id: "text", text: Bind(get: { [weak self] in self?.comment ?? "" },
                                                                          set: { [weak self] in self?.comment = $0 })),
                FormRow.button(sending ? L("Wird gesendet …") : L("Kommentieren"), id: "send", role: .normal) { [weak self] in self?.send() },
            ]))
        }
        if let url = note.webUrl() {
            sections.append(FormSection(id: "web", [
                FormRow.button(L("Auf openstreetmap.org öffnen"), id: "web", icon: FormIcon("safari", SysColor.blue), role: .normal) {
                    UIApplication.shared.open(url)
                },
            ]))
        }
        return sections
    }

    private func send() {
        let text = comment.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !sending else { return }
        view.endEditing(true)
        sending = true
        reload()
        OsmApi.comment(noteId: note.id, text: text) { [weak self] result in
            guard let self = self else { return }
            self.sending = false
            switch result {
            case .success(let updated):
                self.note = updated
                self.comment = ""
                self.model.noteUpdated(updated)
            case .failure(let error):
                self.showAlert(L("Hinweis"), message: error.localizedDescription)
            }
            self.reload()
        }
    }
}

/** Tempolimit eines Wegs korrigieren (nur im Stand). */
final class SpeedFixViewController: FormViewController, SheetSizing {
    private let model: AppModel
    private let fix: SpeedFixCandidate
    private var selected: String?
    private var bothDirections = true
    private var sending = false
    private var loggingIn = false
    var preferredDetents: [SheetDetent] { [.large] }

    private let values = ["10", "20", "30", "40", "50", "60", "70", "80", "90", "100", "110", "120", "130", "none"]

    init(model: AppModel, fix: SpeedFixCandidate) {
        self.model = model
        self.fix = fix
        super.init(title: L("Tempolimit korrigieren"))
        NotificationCenter.default.addObserver(self, selector: #selector(externalChange), name: OsmAccount.changed, object: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func externalChange() { reload() }

    private var street: String { fix.name.isEmpty ? L("Straße ohne Namen") : fix.name }

    override func makeSections() -> [FormSection] {
        let info = FormSection(id: "info", [
            FormRow.plain(street, id: "street", subtitle: L("Angezeigt: %@", osmSpeedLabel(fix.shown)), icon: FormIcon("road.lanes", SysColor.gray)),
        ])
        var choices = values.map { value in
            FormRow.check(osmSpeedLabel(value), id: "v" + value, checked: selected == value) { [weak self] in
                self?.selected = value
                self?.reload()
            }
        }
        choices.append(FormRow.toggle(L("Gilt in beiden Fahrtrichtungen"), id: "both",
                                      isOn: Bind(get: { [weak self] in self?.bothDirections ?? true },
                                                 set: { [weak self] in self?.bothDirections = $0 })))
        let pick = FormSection(id: "values", header: L("Richtiges Tempolimit"),
                               footer: L("Nur ändern, was du selbst vor Ort gesehen hast (Schild). Die Änderung ist sofort öffentlich in OpenStreetMap sichtbar."),
                               choices)
        var actions: [FormRow] = []
        if OsmAccount.shared.isLoggedIn() {
            if let value = selected, value != fix.shown {
                actions.append(FormRow.button(sending ? L("Wird gesendet …") : L("An OpenStreetMap senden"), id: "send",
                                              icon: FormIcon("arrow.up.circle.fill", SysColor.green), role: .normal) { [weak self] in
                    self?.confirmSend(value)
                })
            }
        } else if !OsmServer.current.clientId.isEmpty {
            actions.append(FormRow.button(loggingIn ? L("Anmeldung läuft …") : L("Mit OpenStreetMap anmelden"), id: "login", role: .normal) { [weak self] in
                self?.login()
            })
        } else {
            actions.append(FormRow.plain(L("Die Anmeldung richtest du unter „Mehr → OpenStreetMap“ ein (Client-ID)."), id: "hint")
                .with { $0.titleColor = Theme.secondaryLabel })
        }
        actions.append(FormRow.button(L("Aus der Liste entfernen"), id: "remove", role: .destructive) { [weak self] in
            guard let self = self else { return }
            SpeedFixStore.remove(id: self.fix.id)
            self.close()
        })
        return [info, pick, FormSection(id: "actions", actions)]
    }

    private func close() {
        if let navigation = navigationController, navigation.viewControllers.first !== self {
            navigation.popViewController(animated: true)
        } else {
            dismiss(animated: true)
        }
    }

    private func login() {
        guard !loggingIn else { return }
        loggingIn = true
        reload()
        OsmAccount.shared.login(from: view.window) { [weak self] result in
            self?.loggingIn = false
            self?.reload()
            if case .failure(let error) = result { self?.showAlert(L("Hinweis"), message: error.localizedDescription) }
        }
    }

    private func confirmSend(_ value: String) {
        guard !sending else { return }
        confirm(L("Änderung an OpenStreetMap senden?"),
                message: L("Tempolimit „%@“ wird auf %@ gesetzt – öffentlich unter deinem OSM-Namen.", street, osmSpeedLabel(value)),
                action: L("Senden"), destructive: false) { [weak self] in self?.send(value) }
    }

    private func send(_ value: String) {
        sending = true
        reload()
        let name = fix.name.isEmpty ? "#\(fix.wayId)" : fix.name
        OsmApi.setMaxspeed(wayId: fix.wayId, value: value, forwardOnly: bothDirections ? nil : fix.forward,
                           comment: "Tempolimit \(name): \(value) (vor Ort geprüft)") { [weak self] result in
            guard let self = self else { return }
            self.sending = false
            switch result {
            case .success(let changeset):
                SpeedFixStore.remove(id: self.fix.id)
                self.model.showToast(L("Danke! Tempolimit geändert (Änderungssatz %lld).", changeset))
                self.close()
            case .failure(let error):
                self.reload()
                self.showAlert(L("Hinweis"), message: error.localizedDescription)
            }
        }
    }
}

/** Unten während „Kartenfehler melden“: Karte unter den Pin schieben, dann Text eingeben. */
final class NotePickCard: CardView {
    var onCancel: (() -> Void)?
    var onNext: (() -> Void)?
    private let hint = IconLabel(L("Karte verschieben, bis der Pin auf der Stelle sitzt."), icon: "hand.draw",
                                 font: Theme.font(.footnote), color: Theme.secondaryLabel, spacing: 6)
    private let cancelButton = UIButton(type: .system)
    private let nextButton = UIButton(type: .system)

    init() {
        super.init(cornerRadius: 18, shadowRadius: 6)
        cancelButton.setTitle(L("Abbrechen"), for: .normal)
        nextButton.setTitle(L("Weiter"), for: .normal)
        for (button, prominent) in [(cancelButton, false), (nextButton, true)] {
            button.titleLabel?.font = Theme.font(.headline)
            button.layer.cornerRadius = 22
            button.size(height: 44)
            button.backgroundColor = prominent ? Theme.tint : Theme.label.withAlphaComponent(0.1)
            button.setTitleColor(prominent ? .white : Theme.label, for: .normal)
        }
        cancelButton.addTarget(self, action: #selector(cancelTapped), for: .touchUpInside)
        nextButton.addTarget(self, action: #selector(nextTapped), for: .touchUpInside)
        let buttons = HStack([cancelButton, nextButton], spacing: 10)
        buttons.distribution = .fillEqually
        let stack = VStack([hint, buttons], spacing: 12)
        content.addSubview(stack)
        stack.pin(to: content, insets: UIEdgeInsets(top: 16, left: 16, bottom: 16, right: 16))
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func cancelTapped() { onCancel?() }
    @objc private func nextTapped() { onNext?() }
}

/** Ausklappbares, flaches Feld über der Navi-Leiste (neues Design). „Auf der Route“ und „Ankunft teilen“ stehen schon in der Leiste. */
final class NavActionsPanel: HudPanel {
    struct Action {
        /** Kurz (eine Zeile); VoiceOver liest [spoken]. */
        let title: String
        var spoken: String?
        let symbol: String
        let tint: UIColor
        let run: () -> Void

        init(title: String, spoken: String? = nil, symbol: String, tint: UIColor, run: @escaping () -> Void) {
            self.title = title
            self.spoken = spoken
            self.symbol = symbol
            self.tint = tint
            self.run = run
        }
    }

    /** Rollt auch, wenn der Finger auf einem Knopf beginnt (`UIControl` hält die Berührung sonst fest). */
    private final class RowScrollView: UIScrollView {
        override func touchesShouldCancel(in view: UIView) -> Bool { true }
    }

    private let stack = UIStackView()
    private let swipe = UISwipeGestureRecognizer()
    private var actions: [Action] = []
    var onAction: (() -> Void)?

    init() {
        super.init(cornerRadius: 18)
        stack.axis = .vertical
        stack.spacing = 8
        content.addSubview(stack)
        stack.pin(to: content, insets: UIEdgeInsets(top: 10, left: 0, bottom: 10, right: 0))
        swipe.addTarget(self, action: #selector(swipedDown))
        swipe.direction = .down
        addGestureRecognizer(swipe)
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func swipedDown() { onAction?() }

    /** Je eine seitlich wischbare Reihe zum Melden und für Aktionen, damit viel Karte frei bleibt (Nutzerwunsch). */
    func set(report: [Action], more: [Action], settings: AppSettings) {
        applyHud(settings)
        actions = report + more
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if !report.isEmpty {
            let header = makeLabel(L("Melden"), font: Theme.font(.caption1, .semibold), color: settings.hudText.withAlphaComponent(0.8))
            stack.addArrangedSubview(inset(header))
            stack.addArrangedSubview(row(report, firstTag: 0, text: settings.hudText))
            let line = UIView()
            line.backgroundColor = settings.hudText.withAlphaComponent(0.2)
            line.size(height: 1)
            stack.addArrangedSubview(inset(line))
        }
        stack.addArrangedSubview(row(more, firstTag: report.count, text: settings.hudText))
    }

    private func inset(_ view: UIView) -> UIView {
        let box = UIView()
        box.addSubview(view)
        view.pin(to: box, insets: UIEdgeInsets(top: 0, left: 14, bottom: 0, right: 14))
        return box
    }

    private func row(_ group: [Action], firstTag: Int, text: UIColor) -> UIView {
        let buttons = group.enumerated().map { button($0.element, tag: firstTag + $0.offset, text: text) }
        let line = HStack(buttons, spacing: 6, alignment: .top)
        let scroll = RowScrollView()
        scroll.showsHorizontalScrollIndicator = false
        // Runterwischen schließt das Feld auch, wenn es auf einer Reihe beginnt.
        scroll.panGestureRecognizer.require(toFail: swipe)
        scroll.addSubview(line)
        line.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            line.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 10),
            line.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -10),
            line.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            line.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            line.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),
        ])
        return scroll
    }

    private func button(_ action: Action, tag: Int, text: UIColor) -> UIView {
        let control = UIControl()
        control.tag = tag
        control.addTarget(self, action: #selector(tapped(_:)), for: .touchUpInside)
        control.accessibilityLabel = action.spoken ?? action.title
        control.isAccessibilityElement = true
        let circle = UIImageView(image: Icon.image(action.symbol, size: 19, weight: .semibold))
        circle.contentMode = .center
        circle.tintColor = .white
        circle.backgroundColor = action.tint
        circle.layer.cornerRadius = 22
        circle.size(width: 44, height: 44)
        // Feste Schriftgröße: Sehr große Schrift ließe das Feld wieder über die Karte wachsen.
        let label = makeLabel(action.title, font: Theme.system(11, .semibold), color: text)
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.7
        let column = VStack([circle, label], spacing: 4, alignment: .center)
        column.isUserInteractionEnabled = false
        control.addSubview(column)
        column.pin(to: control)
        control.widthAnchor.constraint(equalToConstant: 62).isActive = true
        label.widthAnchor.constraint(lessThanOrEqualToConstant: 62).isActive = true
        return control
    }

    @objc private func tapped(_ sender: UIControl) {
        guard actions.indices.contains(sender.tag) else { return }
        actions[sender.tag].run()
        onAction?()
    }
}
