import UIKit

// Kennzeichen-Spiel: Kürzel eintippen, sehen, woher es kommt, und im Album sammeln.

// MARK: - Kennzeichen

private enum PlateStyle {
    static let ink = UIColor(white: 0.08, alpha: 1)

    /** Schmale, fette Schrift wie auf dem Schild. */
    static func font(_ height: CGFloat) -> UIFont {
        UIFont(name: "HelveticaNeue-CondensedBold", size: height * 0.74) ?? Theme.system(height * 0.66, .bold)
    }

    /** Weißes Blech mit schwarzem Rand. */
    static func frame(_ view: UIView, height: CGFloat) {
        view.backgroundColor = .white
        view.clipsToBounds = true
        view.layer.cornerRadius = height * 0.16
        view.layer.borderWidth = max(1.5, height * 0.045)
        view.layer.borderColor = ink.cgColor
    }
}

/** Blauer Streifen: zwölf Sterne im Kreis, darunter das Land. */
private final class PlateEuroStrip: UIView {
    private let label = UILabel()
    private let height: CGFloat

    init(height: CGFloat) {
        self.height = height
        super.init(frame: .zero)
        backgroundColor = UIColor(red: 0, green: 0.2, blue: 0.6, alpha: 1)
        contentMode = .redraw
        label.font = Theme.system(height * 0.27, .bold)
        label.textColor = .white
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.5
        addSubview(label)
        label.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 1),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -1),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -height * 0.12),
        ])
        size(width: height * 0.42)
    }

    required init?(coder: NSCoder) { fatalError() }

    func set(_ country: String) { label.text = country }

    override func draw(_ rect: CGRect) {
        let radius = height * 0.13, star = height * 0.04
        let center = CGPoint(x: bounds.midX, y: height * (label.text?.isEmpty == false ? 0.3 : 0.5))
        UIColor.yellow.setFill()
        for i in 0..<12 {
            let angle = CGFloat(i) / 12 * 2 * .pi
            UIBezierPath(ovalIn: CGRect(x: center.x + radius * sin(angle) - star / 2, y: center.y - radius * cos(angle) - star / 2, width: star, height: star)).fill()
        }
    }
}

/** Kennzeichen mit Euro-Streifen (Sterne + Land). */
final class PlateSignView: UIView {
    private let codeLabel = UILabel()
    private let strip: PlateEuroStrip

    init(code: String, country: String = "D", height: CGFloat = 40) {
        strip = PlateEuroStrip(height: height)
        super.init(frame: .zero)
        PlateStyle.frame(self, height: height)
        codeLabel.font = PlateStyle.font(height)
        codeLabel.textColor = PlateStyle.ink
        codeLabel.textAlignment = .center
        codeLabel.adjustsFontSizeToFitWidth = true
        codeLabel.minimumScaleFactor = 0.6
        addSubview(strip)
        addSubview(codeLabel)
        strip.translatesAutoresizingMaskIntoConstraints = false
        codeLabel.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            strip.leadingAnchor.constraint(equalTo: leadingAnchor),
            strip.topAnchor.constraint(equalTo: topAnchor),
            strip.bottomAnchor.constraint(equalTo: bottomAnchor),
            codeLabel.leadingAnchor.constraint(equalTo: strip.trailingAnchor, constant: height * 0.2),
            codeLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -height * 0.24),
            codeLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        size(height: height)
        setContentHuggingPriority(.required, for: .horizontal)
        codeLabel.setContentHuggingPriority(.required, for: .horizontal)
        codeLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        isAccessibilityElement = true
        set(code, country: country)
    }

    required init?(coder: NSCoder) { fatalError() }

    func set(_ code: String, country: String = "D") {
        codeLabel.text = code
        strip.set(country)
        strip.setNeedsDisplay()
        accessibilityLabel = code
    }
}

/** Kennzeichen im Album: voll, wenn gesammelt, sonst blass; mit Zähler ab dem zweiten Mal. */
private final class AlbumPlateView: UIView {
    private let sign = PlateSignView(code: "", height: 36)
    private let badge = UILabel()

    init() {
        super.init(frame: .zero)
        badge.font = Theme.system(11, .heavy, monospaced: true)
        badge.textColor = .white
        badge.textAlignment = .center
        badge.backgroundColor = SysColor.green
        badge.clipsToBounds = true
        badge.layer.cornerRadius = 8
        addSubview(sign)
        addSubview(badge)
        badge.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            sign.centerXAnchor.constraint(equalTo: centerXAnchor),
            sign.centerYAnchor.constraint(equalTo: centerYAnchor),
            sign.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 4),
            badge.centerXAnchor.constraint(equalTo: sign.trailingAnchor, constant: -4),
            badge.centerYAnchor.constraint(equalTo: sign.topAnchor, constant: 1),
            badge.heightAnchor.constraint(equalToConstant: 16),
            badge.widthAnchor.constraint(greaterThanOrEqualToConstant: 24),
        ])
        size(height: 50)
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { fatalError() }

    func set(code: String, country: String, count: Int) {
        sign.set(code, country: country)
        sign.alpha = count > 0 ? 1 : 0.3
        badge.isHidden = count < 2
        badge.text = " \(count)× "
    }
}

// MARK: - Bausteine

private final class PlateGradientView: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }

    init(_ colors: [UInt32], radius: CGFloat) {
        super.init(frame: .zero)
        layer.cornerRadius = radius
        set(colors)
    }

    required init?(coder: NSCoder) { fatalError() }

    func set(_ colors: [UInt32]) {
        guard let gradient = layer as? CAGradientLayer else { return }
        gradient.colors = colors.map { UIColor(hex: $0).cgColor }
        gradient.startPoint = .zero
        gradient.endPoint = CGPoint(x: 1, y: 1)
    }
}

/** Antippbare Fläche mit beliebigem Inhalt (kein `UIControl`, das würde das Wischen in der Liste blockieren). */
private final class PlateTile: UIView {
    private let onTap: () -> Void

    init(_ content: UIView, insets: UIEdgeInsets = .zero, filled: Bool = true, label: String, onTap: @escaping () -> Void) {
        self.onTap = onTap
        super.init(frame: .zero)
        if filled {
            backgroundColor = Theme.groupedCell
            layer.cornerRadius = 14
        }
        content.isUserInteractionEnabled = false
        addSubview(content)
        content.pin(to: self, insets: insets)
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = label
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func tapped() {
        alpha = 0.5
        UIView.animate(withDuration: 0.3, delay: 0, options: [.allowUserInteraction], animations: { self.alpha = 1 })
        onTap()
    }
}

/** Behälter, der seinen Inhalt nur bei geändertem Schlüssel neu baut (das Formular aktualisiert sich oft). */
private final class PlateHost: UIView {
    private var key: String?

    func set(_ key: String, _ make: () -> UIView) {
        guard key != self.key else { return }
        self.key = key
        subviews.forEach { $0.removeFromSuperview() }
        let view = make()
        addSubview(view)
        view.pin(to: self)
    }
}

private func plateGrid(_ views: [UIView], columns: Int) -> UIView {
    let rows = stride(from: 0, to: views.count, by: columns).map { start -> UIView in
        var row = Array(views[start..<min(start + columns, views.count)])
        while row.count < columns { row.append(UIView()) }
        let stack = HStack(row, spacing: 10, alignment: .fill)
        stack.distribution = .fillEqually
        return stack
    }
    return VStack(rows, spacing: 10)
}

private func plateScroll(_ views: [UIView], height: CGFloat, spacing: CGFloat = 12) -> UIView {
    let scroll = UIScrollView()
    scroll.showsHorizontalScrollIndicator = false
    let stack = HStack(views, spacing: spacing)
    scroll.addSubview(stack)
    stack.pin(to: scroll)
    stack.heightAnchor.constraint(equalTo: scroll.heightAnchor).isActive = true
    scroll.size(height: height)
    return scroll
}

/** Bundesland in der Übersicht: Farben, Name, Fortschritt. */
private func stateTileContent(_ id: String, count: Int, total: Int) -> UIView {
    var top: [UIView] = [StateStripesView(id: id), Spacer()]
    if total > 0, count == total { top.append(makeIcon("checkmark.seal.fill", size: 15, color: SysColor.yellow)) }
    top.append(makeLabel("\(count)/\(total)", font: Theme.system(12, .semibold, monospaced: true), color: Theme.secondaryLabel))
    let name = makeLabel(Region(id: id).name, font: Theme.font(.subheadline, .semibold))
    name.adjustsFontSizeToFitWidth = true
    name.minimumScaleFactor = 0.65
    let bar = makeProgressBar(total > 0 ? Double(count) / Double(total) : 0)
    bar.progressTintColor = SysColor.green
    return VStack([HStack(top), name, bar], spacing: 8)
}

/** Woher kommt das Kürzel? Herkunft mit fetten Buchstaben, Kreise, Bundesland. */
private func plateInfo(_ plate: Plate) -> UIStackView {
    var views: [UIView] = []
    if !plate.origin.isEmpty {
        let text = NSMutableAttributedString()
        for part in plate.originParts {
            text.append(NSAttributedString(string: part.text, attributes: [.font: Theme.font(.title2, part.bold ? .heavy : .regular), .foregroundColor: Theme.label]))
        }
        let label = makeLabel(lines: 0)
        label.attributedText = text
        label.textAlignment = .center
        views.append(label)
    }
    for district in plate.districts {
        let label = makeLabel(district, font: Theme.font(.subheadline), lines: 0)
        label.textAlignment = .center
        views.append(label)
    }
    for id in plate.states { views.append(HStack([StateStripesView(id: id), makeLabel(Region(id: id).name, font: Theme.font(.subheadline, .semibold))])) }
    return VStack(views, spacing: 6, alignment: .center)
}

private extension SeenPlate {
    var title: String {
        if foreign { return Plates.country(sign: code).map { Region.countryName($0.iso) } ?? code }
        return Plates.all[code]?.title ?? code
    }
}

/** Gerade gesammelt: kurze Belohnung. */
private struct PlateCatch {
    let id = UUID()
    let code: String
    let country: String
    let headline: String
    let text: String
    let new: Bool
}

/** Kopf: Ring mit dem Stand der Sammlung, darunter kurz die Belohnung. */
private final class PlateHeroView: UIView {
    private final class Ring: UIView {
        var value: CGFloat = 0 { didSet { if value != oldValue { setNeedsDisplay() } } }

        override func draw(_ rect: CGRect) {
            let width: CGFloat = 9, center = CGPoint(x: bounds.midX, y: bounds.midY), radius = (bounds.width - width) / 2
            func arc(_ end: CGFloat, _ color: UIColor) {
                let path = UIBezierPath(arcCenter: center, radius: radius, startAngle: -.pi / 2, endAngle: -.pi / 2 + end * 2 * .pi, clockwise: true)
                path.lineWidth = width
                path.lineCapStyle = .round
                color.setStroke()
                path.stroke()
            }
            arc(1, UIColor.white.withAlphaComponent(0.25))
            if value > 0 { arc(min(value, 1), SysColor.yellow) }
        }
    }

    private let ring = Ring()
    private let number = makeLabel(font: Theme.system(28, .heavy, rounded: true, monospaced: true), color: .white)
    private let first = makeLabel(font: Theme.font(.subheadline), color: .white, lines: 0)
    private let second = makeLabel(font: Theme.font(.subheadline), color: .white, lines: 0)
    private let banner = UIView()
    private var shown: UUID?

    init() {
        super.init(frame: .zero)
        let card = PlateGradientView([0x0B3D91, 0x1E88E5], radius: 20)
        ring.backgroundColor = .clear
        ring.size(width: 84, height: 84)
        number.textAlignment = .center
        number.adjustsFontSizeToFitWidth = true
        ring.addSubview(number)
        number.pin(to: ring, insets: UIEdgeInsets(top: 0, left: 14, bottom: 0, right: 14))
        let texts = VStack([makeLabel(L("Deine Sammlung"), font: Theme.font(.title3, .bold), color: .white, lines: 0), first, second], spacing: 4)
        let row = HStack([ring, texts], spacing: 18)
        card.addSubview(row)
        row.pin(to: card, insets: UIEdgeInsets(top: 18, left: 18, bottom: 18, right: 18))
        banner.isHidden = true
        let stack = VStack([card, banner], spacing: 12)
        addSubview(stack)
        stack.pin(to: self)
    }

    required init?(coder: NSCoder) { fatalError() }

    func set(_ progress: PlateProgress, foreign: Bool, caught: PlateCatch?) {
        let count = foreign ? progress.countries : progress.german, total = foreign ? Plates.countries.count : Plates.all.count
        ring.value = CGFloat(count) / CGFloat(max(total, 1))
        number.text = "\(count)"
        first.text = foreign ? L("%lld von %lld Ländern", count, total) : L("%lld von %lld Kürzeln", count, total)
        second.text = foreign ? nil : L("%lld von 16 Bundesländern", progress.states)
        second.isHidden = foreign
        guard shown != caught?.id else { return }
        shown = caught?.id
        banner.subviews.forEach { $0.removeFromSuperview() }
        banner.isHidden = caught == nil
        guard let caught = caught else { return }
        let sign = PlateSignView(code: caught.code, country: caught.country, height: 44)
        sign.transform = CGAffineTransform(rotationAngle: -0.07)
        let row = HStack([sign,
                          VStack([makeLabel(caught.headline, font: Theme.font(.headline), color: .white, lines: 0),
                                  makeLabel(caught.text, font: Theme.font(.subheadline), color: .white, lines: 0)], spacing: 2),
                          makeIcon(caught.new ? "sparkles" : "checkmark.circle.fill", size: 22, color: .white)], spacing: 14)
        let card = PlateGradientView(caught.new ? [0x2E7D32, 0x43A047] : [0x455A64, 0x607D8B], radius: 18)
        card.addSubview(row)
        row.pin(to: card, insets: UIEdgeInsets(top: 14, left: 14, bottom: 14, right: 14))
        banner.addSubview(card)
        card.pin(to: banner)
        card.transform = CGAffineTransform(scaleX: 0.7, y: 0.7)
        card.alpha = 0
        UIView.animate(withDuration: 0.5, delay: 0.05, usingSpringWithDamping: 0.6, initialSpringVelocity: 0.4, options: [.allowUserInteraction], animations: {
            card.transform = .identity
            card.alpha = 1
        })
    }
}

/** Großes Kennzeichen zum Eintippen, darunter Herkunft oder Vorschläge. */
private final class PlateInputView: UIView {
    let field = UITextField()
    let detail = PlateHost()

    init(onChange: @escaping (String) -> Void, onReturn: @escaping () -> Void) {
        super.init(frame: .zero)
        let height: CGFloat = 84
        let plate = UIView()
        PlateStyle.frame(plate, height: height)
        let strip = PlateEuroStrip(height: height)
        strip.set("D")
        field.font = PlateStyle.font(height)
        field.textColor = PlateStyle.ink
        field.tintColor = SysColor.blue
        field.textAlignment = .center
        field.attributedPlaceholder = NSAttributedString(string: "WOR", attributes: [.foregroundColor: UIColor(white: 0.82, alpha: 1), .font: PlateStyle.font(height)])
        field.autocapitalizationType = .allCharacters
        field.autocorrectionType = .no
        field.spellCheckingType = .no
        field.returnKeyType = .done
        field.accessibilityLabel = L("Kürzel, z. B. WOR")
        field.addAction(for: .editingChanged) { [weak field] in onChange(field?.text ?? "") }
        field.addAction(for: .editingDidEndOnExit, onReturn)
        let row = HStack([strip, field], spacing: 0, alignment: .fill)
        plate.addSubview(row)
        row.pin(to: plate)
        plate.size(width: 250, height: height)
        let stack = VStack([plate.centeredRow(), detail], spacing: 14)
        addSubview(stack)
        stack.pin(to: self, insets: UIEdgeInsets(top: 6, left: 0, bottom: 4, right: 0))
    }

    required init?(coder: NSCoder) { fatalError() }
}

// MARK: - Spiel

final class PlateGameViewController: FormViewController {
    private let model: AppModel
    private var settings: AppSettings { model.settings }
    private var foreign = false
    private var input = ""
    private var seen = PlateStore.list()
    private var caught: PlateCatch?
    private let voices = SpeechService.voices()

    init(model: AppModel) {
        self.model = model
        super.init(title: L("Kennzeichen-Spiel"))
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewWillAppear(_ animated: Bool) {
        seen = PlateStore.list()
        super.viewWillAppear(animated)
    }

    private var code: String { Plates.normalize(input) }
    private var showForeign: Bool { settings.plateForeign && foreign }

    /** Ändert sich etwas an der Sammlung, wird das Album neu gezeichnet. */
    private var albumKey: String { seen.map { "\($0.id)\($0.count)" }.joined(separator: ",") + "|\(Theme.isDark)" }

    override func makeSections() -> [FormSection] {
        var sections: [FormSection] = []
        if settings.plateForeign {
            sections.append(FormSection(id: "mode", [
                FormRow.segmented([L("Deutschland"), L("Ausland")], id: "mode", selection: Bind(get: { [weak self] in self?.foreign == true ? 1 : 0 }, set: { [weak self] in
                    self?.foreign = $0 == 1
                    self?.caught = nil
                    self?.view.endEditing(true)
                    self?.reload()
                })),
            ]))
        }
        let progress = PlateProgress(seen, plates: Plates.all), foreign = showForeign, caught = self.caught
        sections.append(FormSection(id: "hero", [
            FormRow.custom(id: "hero", bare: true, make: { PlateHeroView() }, update: { ($0 as? PlateHeroView)?.set(progress, foreign: foreign, caught: caught) })
                .with { $0.title = "\(foreign)|\(caught?.id.uuidString ?? "")" },
        ]))
        if foreign {
            sections.append(FormSection(id: "countries", footer: L("Antippen, wenn du ein Auto aus dem Land siehst."), [host("countries") { [weak self] in self?.countryGrid() }]))
        } else {
            sections.append(inputSection())
            sections.append(FormSection(id: "states", header: L("Bundesländer"), [host("states") { [weak self] in self?.stateGrid(progress) }]))
        }
        let collected = seen.filter { $0.foreign == foreign }
        if !collected.isEmpty { sections.append(recentSection(collected, foreign: foreign)) }
        sections.append(voiceSection())
        return sections
    }

    private func host(_ id: String, _ make: @escaping () -> UIView?) -> FormRow {
        let key = albumKey
        return FormRow.custom(id: id, bare: true, make: { PlateHost() }, update: { ($0 as? PlateHost)?.set(key) { make() ?? UIView() } })
    }

    // MARK: Eingabe

    private func inputSection() -> FormSection {
        let code = self.code
        let known = seen.contains { !$0.foreign && $0.code == code }
        let key = "\(code)|\(known)|\(Theme.isDark)"
        // Der Titel einer eigenen Zeile ist unsichtbar, löst aber die neue Zeilenhöhe aus.
        let row = FormRow.custom(id: "input", make: { [weak self] in
            PlateInputView(onChange: { self?.type($0) }, onReturn: {
                if let self = self, let plate = Plates.all[self.code] { self.collect(plate) }
            })
        }, update: { [weak self] view in
            guard let self = self, let view = view as? PlateInputView else { return }
            if view.field.text != code { view.field.text = code }
            view.field.keyboardAppearance = Theme.isDark ? .dark : .light
            view.detail.set(key) { self.inputDetail(code, known: known) }
        }).with { $0.title = key }
        return FormSection(id: "german", footer: L("Für Mitfahrer: Buchstaben vor dem Strich eintippen. Kürzel: Wikipedia, CC BY-SA 4.0."), [row])
    }

    private func type(_ text: String) {
        input = text
        reload()
    }

    private func inputDetail(_ code: String, known: Bool) -> UIView {
        var views: [UIView] = []
        func hint(_ text: String) {
            let label = makeLabel(text, font: Theme.font(.subheadline), color: Theme.secondaryLabel, lines: 0)
            label.textAlignment = .center
            views.append(label)
        }
        let suggestions = Plates.suggestions(code, in: Plates.all).filter { $0.code != code }
        if let plate = Plates.all[code] {
            views.append(plateInfo(plate))
            let button = ActionButton(known ? L("Nochmal gesehen") : L("Gesehen!"), icon: "eye.fill", font: Theme.font(.headline)) { [weak self] in self?.collect(plate) }
            button.backgroundColor = Theme.tint
            button.tintColor = Theme.buttonText
            button.setTitleColor(Theme.buttonText, for: .normal)
            button.layer.cornerRadius = 12
            button.size(height: 50)
            views.append(button)
        } else if code.isEmpty {
            hint(L("Welches Kennzeichen siehst du?"))
        } else {
            hint(suggestions.isEmpty ? L("Dieses Kürzel gibt es nicht.") : L("Dieses Kürzel allein gibt es nicht. Meinst du:"))
        }
        if !code.isEmpty, !suggestions.isEmpty {
            views.append(plateScroll(suggestions.map { plate in
                PlateTile(PlateSignView(code: plate.code, height: 34), filled: false, label: plate.code) { [weak self] in self?.type(plate.code) }
            }, height: 40))
        }
        return VStack(views, spacing: 12)
    }

    private func collect(_ plate: Plate) {
        let before = PlateProgress(seen, plates: Plates.all).byState
        let new = PlateStore.add(plate.code, foreign: false)
        seen = PlateStore.list()
        let states = plate.states.map { Region(id: $0).name }.joined(separator: L(" oder "))
        var headline = self.headline(new, id: "D:" + plate.code)
        if plate.states.count == 1, let state = plate.states.first, before[state] == nil { headline = L("Neues Bundesland: %@!", Region(id: state).name) }
        input = ""
        view.endEditing(true)
        reward(PlateCatch(code: plate.code, country: "D", headline: headline, text: [plate.title, states].filter { !$0.isEmpty }.joined(separator: " · "), new: new))
        model.speakPlate([plate.plainOrigin, states].filter { !$0.isEmpty }.joined(separator: ", "))
    }

    private func collect(_ country: Plates.Country) {
        let new = PlateStore.add(country.sign, foreign: true)
        seen = PlateStore.list()
        let name = Region.countryName(country.iso)
        reward(PlateCatch(code: country.sign, country: "", headline: headline(new, id: "X:" + country.sign), text: "\(Region.flag(country.iso)) \(name)", new: new))
        model.speakPlate(name)
    }

    private func headline(_ new: Bool, id: String) -> String {
        new ? L("Neu in deiner Sammlung!") : L("Schon %lld× gesehen", seen.first { $0.id == id }?.count ?? 1)
    }

    private func reward(_ card: PlateCatch) {
        caught = card
        if card.new {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        reload()
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
            guard let self = self, self.caught?.id == card.id else { return }
            self.caught = nil
            self.reload()
        }
    }

    // MARK: Album

    private func stateGrid(_ progress: PlateProgress) -> UIView {
        let states = Region.states.keys.filter { Plates.totals[$0] != nil }.sorted { Region(id: $0).name < Region(id: $1).name }
        return plateGrid(states.map { id in
            let count = progress.byState[id] ?? 0, total = Plates.totals[id] ?? 0
            let content = stateTileContent(id, count: count, total: total)
            content.alpha = count > 0 ? 1 : 0.7
            return PlateTile(content, insets: UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12),
                             label: "\(Region(id: id).name), \(count)/\(total)") { [weak self] in
                self?.navigationController?.pushViewController(PlateAlbumViewController(.state(id)), animated: true)
            }
        }, columns: 2)
    }

    private func countryGrid() -> UIView {
        plateGrid(Plates.countries.map { country in
            let count = seen.first { $0.foreign && $0.code == country.sign }?.count ?? 0
            let name = Region.countryName(country.iso)
            let flag = makeLabel(Region.flag(country.iso), font: Theme.system(34))
            flag.alpha = count > 0 ? 1 : 0.4
            let caption = makeLabel(name, font: Theme.font(.caption2), color: Theme.secondaryLabel)
            caption.adjustsFontSizeToFitWidth = true
            caption.minimumScaleFactor = 0.7
            let sign = makeLabel(count > 0 ? "\(country.sign) · \(count)×" : country.sign, font: Theme.font(.headline))
            sign.adjustsFontSizeToFitWidth = true
            sign.minimumScaleFactor = 0.6
            let tile = PlateTile(VStack([flag, sign, caption], spacing: 3, alignment: .center), insets: UIEdgeInsets(top: 10, left: 4, bottom: 10, right: 4),
                                 label: count > 0 ? "\(name), \(count)×" : name) { [weak self] in self?.collect(country) }
            tile.layer.borderWidth = count > 0 ? 2 : 0
            tile.layer.borderColor = SysColor.green.cgColor
            return tile
        }, columns: 3)
    }

    private func recentSection(_ collected: [SeenPlate], foreign: Bool) -> FormSection {
        let key = "\(foreign)|" + albumKey
        return FormSection(id: "recent", header: L("Zuletzt gesehen"), [
            FormRow.custom(id: "recent", make: { PlateHost() }, update: { [weak self] view in
                (view as? PlateHost)?.set(key) {
                    plateScroll(collected.prefix(12).map { entry in
                        let sign = AlbumPlateView()
                        sign.set(code: entry.code, country: entry.foreign ? "" : "D", count: entry.count)
                        let caption = makeLabel(entry.title, font: Theme.font(.caption2), color: Theme.secondaryLabel)
                        caption.textAlignment = .center
                        let content = VStack([sign, caption], spacing: 2)
                        content.size(width: 98)
                        return PlateTile(content, filled: false, label: entry.title) {
                            if !entry.foreign, let plate = Plates.all[entry.code] { self?.showDetail(plate) }
                        }
                    }, height: 72, spacing: 6)
                }
            }),
            FormRow.link(L("Alle anzeigen"), id: "all") { PlateAlbumViewController(.all(foreign: foreign)) },
        ])
    }

    private func showDetail(_ plate: Plate) {
        presentSheet(PlateDetailViewController(plate) { [weak self] in
            self?.seen = PlateStore.list()
            self?.reload()
        })
    }

    // MARK: Stimme

    private func voiceSection() -> FormSection {
        var rows = [FormRow.toggle(L("Kennzeichen vorlesen"), icon: FormIcon("speaker.wave.2.fill", SysColor.orange), isOn: settings.bind(\.plateVoice))]
        if settings.plateVoice {
            rows.append(Self.voiceRow(model, voices: voices))
            rows.append(FormRow.button(L("Probe anhören")) { [weak self] in self?.model.previewPlateVoice() }.labelIcon("play.circle.fill"))
        }
        return FormSection(id: "voice", rows)
    }

    /** Stimme des Spiels: wie die Navi-Ansagen oder eine eigene; nach der Wahl gleich eine Hörprobe. */
    static func voiceRow(_ model: AppModel, voices: [VoiceOption]) -> FormRow {
        let settings = model.settings
        let selection = Bind<String>(get: { voices.contains { $0.id == settings.plateVoiceIdentifier } ? settings.plateVoiceIdentifier : "" }, set: {
            settings.plateVoiceIdentifier = $0
            model.previewPlateVoice()
        })
        return FormRow.picker(L("Stimme im Spiel"), icon: FormIcon("person.wave.2.fill", SysColor.pink),
                              options: [(L("Wie bei der Navigation"), "")] + voices.map { ("\($0.name) · \($0.qualityLabel)", $0.id) }, selection: selection)
    }
}

// MARK: - Unterseiten

/** Albumseite: alle Kürzel eines Bundeslands (fehlende blass) oder die ganze Sammlung, sortierbar. */
private final class PlateAlbumViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    enum Mode {
        case state(String)
        case all(foreign: Bool)
    }

    private struct Item {
        let code: String
        let entry: SeenPlate?
    }

    private final class Cell: UICollectionViewCell {
        private let plate = AlbumPlateView()
        private let name = makeLabel(font: Theme.font(.caption2))
        private let date = makeLabel(font: Theme.font(.caption2))

        override init(frame: CGRect) {
            super.init(frame: frame)
            for label in [name, date] {
                label.textAlignment = .center
                label.adjustsFontSizeToFitWidth = true
                label.minimumScaleFactor = 0.75
            }
            let stack = VStack([plate, name, date, Spacer()], spacing: 1)
            contentView.addSubview(stack)
            stack.pin(to: contentView)
        }

        required init?(coder: NSCoder) { fatalError() }

        func set(_ item: Item, captions: Bool) {
            plate.set(code: item.code, country: item.entry?.foreign == true ? "" : "D", count: item.entry?.count ?? 0)
            name.isHidden = !captions
            date.isHidden = !captions
            name.text = item.entry?.title
            name.textColor = Theme.secondaryLabel
            date.text = item.entry.map { Fmt.smart($0.firstSeen) }
            date.textColor = Theme.tertiaryLabel
        }
    }

    private let mode: Mode
    private let collection = UICollectionView(frame: .zero, collectionViewLayout: UICollectionViewFlowLayout())
    private let header = PlateHost()
    private var sort = PlateSort.newest
    private var items: [Item] = []

    init(_ mode: Mode) {
        self.mode = mode
        super.init(nibName: nil, bundle: nil)
        switch mode {
        case .state(let id): title = Region(id: id).name
        case .all: title = L("Deine Sammlung")
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    private var captions: Bool {
        if case .all = mode { return true }
        return false
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        collection.dataSource = self
        collection.delegate = self
        collection.alwaysBounceVertical = true
        collection.register(Cell.self, forCellWithReuseIdentifier: "plate")
        collection.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(longPressed)))
        view.addSubview(header)
        view.addSubview(collection)
        header.translatesAutoresizingMaskIntoConstraints = false
        collection.translatesAutoresizingMaskIntoConstraints = false
        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: safe.topAnchor, constant: 12),
            header.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 16),
            header.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -16),
            collection.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 8),
            collection.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            collection.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            collection.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        if captions {
            navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .trash, target: self, action: #selector(clearTapped))
            navigationItem.rightBarButtonItem?.accessibilityLabel = L("Alle löschen")
        }
        NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: Theme.didChange, object: nil)
        refresh()
    }

    @objc private func refresh() {
        view.backgroundColor = Theme.groupedBackground
        collection.backgroundColor = .clear
        collection.indicatorStyle = Theme.isDark ? .white : .default
        let seen = PlateStore.list()
        switch mode {
        case .state(let id):
            let known = Dictionary(seen.filter { !$0.foreign }.map { ($0.code, $0) }, uniquingKeysWith: { first, _ in first })
            let all = Plates.plates(in: id).map { Item(code: $0.code, entry: known[$0.code]) }
            // Gesammelte zuerst, sonst gehen sie zwischen den vielen blassen unter.
            items = all.filter { $0.entry != nil } + all.filter { $0.entry == nil }
            let count = items.filter { $0.entry != nil }.count, total = items.count
            header.set("\(count)|\(Theme.isDark)") {
                let tile = stateTileContent(id, count: count, total: total).padded(UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12))
                tile.backgroundColor = Theme.groupedCell
                tile.layer.cornerRadius = 14
                return tile
            }
        case .all(let foreign):
            items = sort.apply(seen.filter { $0.foreign == foreign }).map { Item(code: $0.code, entry: $0) }
            navigationItem.rightBarButtonItem?.isEnabled = !items.isEmpty
            header.set("sort|\(Theme.isDark)") {
                let control = UISegmentedControl(items: PlateSort.allCases.map { $0.label })
                control.selectedSegmentIndex = PlateSort.allCases.firstIndex(of: self.sort) ?? 0
                control.tintColor = Theme.tint
                control.addAction(for: .valueChanged) { [weak self, weak control] in
                    guard let index = control?.selectedSegmentIndex, PlateSort.allCases.indices.contains(index) else { return }
                    self?.sort = PlateSort.allCases[index]
                    self?.refresh()
                }
                let hint = makeLabel(L("Lange drücken, um ein Kennzeichen zu entfernen."), font: Theme.font(.footnote), color: Theme.secondaryLabel, lines: 0)
                return VStack([control, hint], spacing: 8)
            }
        }
        collection.reloadData()
    }

    @objc private func clearTapped() {
        confirm(L("Alle gesammelten Kennzeichen löschen?"), action: L("Alle löschen")) { [weak self] in
            PlateStore.clear()
            self?.refresh()
        }
    }

    @objc private func longPressed(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began, let path = collection.indexPathForItem(at: recognizer.location(in: collection)),
              items.indices.contains(path.item), let entry = items[path.item].entry else { return }
        confirm("\(entry.code) · \(entry.title)", action: L("Aus der Sammlung entfernen"), sourceView: collection.cellForItem(at: path)) { [weak self] in
            PlateStore.remove(id: entry.id)
            self?.refresh()
        }
    }

    // MARK: Raster

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { items.count }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "plate", for: indexPath)
        (cell as? Cell)?.set(items[indexPath.item], captions: captions)
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, layout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        let width = max(collectionView.bounds.width - 24, 96), columns = max(floor(width / 104), 1)
        return CGSize(width: floor((width - (columns - 1) * 8) / columns), height: captions ? 88 : 54)
    }

    func collectionView(_ collectionView: UICollectionView, layout: UICollectionViewLayout, insetForSectionAt section: Int) -> UIEdgeInsets {
        UIEdgeInsets(top: 4, left: 12, bottom: 24, right: 12)
    }

    func collectionView(_ collectionView: UICollectionView, layout: UICollectionViewLayout, minimumInteritemSpacingForSectionAt section: Int) -> CGFloat { 8 }

    func collectionView(_ collectionView: UICollectionView, layout: UICollectionViewLayout, minimumLineSpacingForSectionAt section: Int) -> CGFloat { 8 }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let item = items[indexPath.item]
        guard item.entry?.foreign != true, let plate = Plates.all[item.code] else { return }
        presentSheet(PlateDetailViewController(plate) { [weak self] in self?.refresh() })
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        coordinator.animate(alongsideTransition: { _ in self.collection.collectionViewLayout.invalidateLayout() })
    }
}

/** Ein Kürzel im Detail: Herkunft, Kreise, Land, wie oft gesehen. */
private final class PlateDetailViewController: FormViewController {
    private let plate: Plate
    private let onChange: () -> Void

    init(_ plate: Plate, onChange: @escaping () -> Void) {
        self.plate = plate
        self.onChange = onChange
        super.init(title: plate.code)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func makeSections() -> [FormSection] {
        let plate = self.plate
        let entry = PlateStore.list().first { !$0.foreign && $0.code == plate.code }
        var rows = [
            FormRow.custom(id: "plate|\(Theme.isDark)", make: {
                VStack([PlateSignView(code: plate.code, height: 84), plateInfo(plate)], spacing: 18, alignment: .center)
                    .padded(UIEdgeInsets(top: 10, left: 0, bottom: 10, right: 0))
            }),
            FormRow.plain(entry.map { L("%lld× gesehen, zuerst %@", $0.count, Fmt.smart($0.firstSeen)) } ?? L("Noch nicht gesehen"), id: "seen")
                .with { $0.titleColor = Theme.secondaryLabel },
        ]
        if let entry = entry {
            rows.append(FormRow.button(L("Aus der Sammlung entfernen"), id: "remove", role: .destructive) { [weak self] in
                PlateStore.remove(id: entry.id)
                self?.onChange()
                self?.dismiss(animated: true)
            })
        }
        return [FormSection(id: "plate", rows)]
    }
}
