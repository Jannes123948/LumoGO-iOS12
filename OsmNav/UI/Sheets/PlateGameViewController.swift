import UIKit

/** Kennzeichen mit blauem Euro-Streifen. */
final class PlateSignView: UIView {
    private let countryLabel = UILabel()
    private let codeLabel = UILabel()

    init(code: String, country: String = "D", height: CGFloat = 40) {
        super.init(frame: .zero)
        backgroundColor = .white
        clipsToBounds = true
        layer.cornerRadius = height * 0.16
        layer.borderWidth = max(1.5, height * 0.05)
        layer.borderColor = UIColor.black.cgColor
        let strip = UIView()
        strip.backgroundColor = UIColor(red: 0, green: 0.2, blue: 0.6, alpha: 1)
        strip.size(width: height * 0.42)
        countryLabel.text = country
        countryLabel.font = Theme.system(height * 0.28, .bold)
        countryLabel.textColor = .white
        countryLabel.textAlignment = .center
        strip.addSubview(countryLabel)
        countryLabel.translatesAutoresizingMaskIntoConstraints = false
        codeLabel.font = Theme.system(height * 0.66, .heavy, rounded: true)
        codeLabel.textColor = .black
        codeLabel.textAlignment = .center
        codeLabel.adjustsFontSizeToFitWidth = true
        codeLabel.minimumScaleFactor = 0.6
        addSubview(strip)
        addSubview(codeLabel)
        strip.translatesAutoresizingMaskIntoConstraints = false
        codeLabel.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            countryLabel.centerXAnchor.constraint(equalTo: strip.centerXAnchor),
            countryLabel.bottomAnchor.constraint(equalTo: strip.bottomAnchor, constant: -height * 0.08),
            strip.leadingAnchor.constraint(equalTo: leadingAnchor),
            strip.topAnchor.constraint(equalTo: topAnchor),
            strip.bottomAnchor.constraint(equalTo: bottomAnchor),
            codeLabel.leadingAnchor.constraint(equalTo: strip.trailingAnchor, constant: height * 0.18),
            codeLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -height * 0.2),
            codeLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        size(height: height)
        setContentHuggingPriority(.required, for: .horizontal)
        codeLabel.setContentHuggingPriority(.required, for: .horizontal)
        codeLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        isAccessibilityElement = true
        set(code)
    }

    required init?(coder: NSCoder) { fatalError() }

    func set(_ code: String) {
        codeLabel.text = code
        accessibilityLabel = code
    }
}

/** Kennzeichen-Spiel: Kürzel eintippen, sehen, woher es kommt, und sammeln. */
final class PlateGameViewController: FormViewController {
    private let model: AppModel
    private var settings: AppSettings { model.settings }
    private var foreign = false
    private var input = ""
    private var seen = PlateStore.list()

    init(model: AppModel) {
        self.model = model
        super.init(title: L("Kennzeichen-Spiel"))
    }

    required init?(coder: NSCoder) { fatalError() }

    private var code: String { Plates.normalize(input) }
    private var showForeign: Bool { settings.plateForeign && foreign }

    override func makeSections() -> [FormSection] {
        var sections: [FormSection] = []
        if settings.plateForeign {
            sections.append(FormSection(id: "mode", [
                FormRow.segmented([L("Deutschland"), L("Ausland")], id: "mode", selection: Bind(get: { [weak self] in self?.foreign == true ? 1 : 0 }, set: { [weak self] in
                    self?.foreign = $0 == 1
                    self?.reload()
                })),
            ]))
        }
        sections.append(showForeign ? foreignSection() : germanSection())
        sections.append(progressSection())
        let collected = seen.filter { $0.foreign == showForeign }
        if !collected.isEmpty { sections.append(collectionSection(collected)) }
        return sections
    }

    // MARK: Deutschland

    private func germanSection() -> FormSection {
        let code = self.code
        var rows = [FormRow.custom(id: "input", make: { [weak self] in
            let sign = PlateSignView(code: "?", height: 54)
            let field = UITextField()
            field.placeholder = L("Kürzel, z. B. WOR")
            field.font = Theme.font(.title3, .semibold)
            field.autocapitalizationType = .allCharacters
            field.autocorrectionType = .no
            field.returnKeyType = .done
            field.clearButtonMode = .always
            field.addAction(for: .editingChanged) {
                self?.input = field.text ?? ""
                self?.reload()
            }
            field.addAction(for: .editingDidEndOnExit) {
                if let self = self, let plate = Plates.all[self.code] { self.collect(plate) }
            }
            return HStack([sign, field], spacing: 12).padded(UIEdgeInsets(top: 4, left: 0, bottom: 4, right: 0))
        }, update: { [weak self] view in
            guard let stack = view.subviews.first as? UIStackView, let field = stack.arrangedSubviews.last as? UITextField else { return }
            (stack.arrangedSubviews.first as? PlateSignView)?.set(code.isEmpty ? "?" : code)
            field.textColor = Theme.label
            if let input = self?.input, field.text != input { field.text = input }
        })]
        let suggestions = Plates.suggestions(code, in: Plates.all).filter { $0.code != code }
        if let plate = Plates.all[code] {
            rows.append(FormRow.custom(id: "info:\(code)|\(Theme.isDark)", make: { Self.info(plate) }))
            let known = seen.contains { !$0.foreign && $0.code == code }
            rows.append(FormRow.button(known ? L("Nochmal gesehen") : L("Gesehen!"), id: "seen") { [weak self] in self?.collect(plate) }.labelIcon("eye.fill"))
        } else if !code.isEmpty {
            rows.append(FormRow.plain(suggestions.isEmpty ? L("Dieses Kürzel gibt es nicht.") : L("Dieses Kürzel allein gibt es nicht. Meinst du:"), id: "unknown")
                .with { $0.titleColor = Theme.secondaryLabel })
        }
        if !code.isEmpty {
            for plate in suggestions.prefix(6) {
                rows.append(FormRow.button(plate.plainOrigin.isEmpty ? (plate.districts.first ?? plate.code) : plate.plainOrigin, id: "suggestion:" + plate.code, role: .plain) { [weak self] in
                    self?.input = plate.code
                    self?.reload()
                }.trailingView(key: plate.code) { PlateSignView(code: plate.code, height: 28) })
            }
        }
        return FormSection(id: "german", footer: L("Für Mitfahrer: Buchstaben vor dem Strich eintippen. Kürzel: Wikipedia, CC BY-SA 4.0."), rows)
    }

    /** Woher kommt das Kürzel? Herkunft mit fetten Buchstaben, Kreise, Bundesland. */
    private static func info(_ plate: Plate) -> UIView {
        var views: [UIView] = []
        if !plate.origin.isEmpty {
            let text = NSMutableAttributedString()
            for part in plate.originParts {
                text.append(NSAttributedString(string: part.text, attributes: [.font: Theme.font(.title2, part.bold ? .heavy : .regular), .foregroundColor: Theme.label]))
            }
            let label = makeLabel(lines: 0)
            label.attributedText = text
            views.append(label)
        }
        for district in plate.districts { views.append(makeLabel(district, font: Theme.font(.subheadline), color: Theme.label, lines: 0)) }
        for id in plate.states {
            views.append(HStack([StateStripesView(id: id), makeLabel(Region(id: id).name, font: Theme.font(.subheadline, .semibold), color: Theme.label), Spacer()]))
        }
        return VStack(views, spacing: 6).padded(UIEdgeInsets(top: 4, left: 0, bottom: 4, right: 0))
    }

    private func collect(_ plate: Plate) {
        let new = PlateStore.add(plate.code, foreign: false)
        seen = PlateStore.list()
        UIImpactFeedbackGenerator(style: new ? .heavy : .light).impactOccurred()
        let state = plate.states.map { Region(id: $0).name }.joined(separator: L(" oder "))
        model.speakPlate([plate.plainOrigin, state].filter { !$0.isEmpty }.joined(separator: ", "))
        input = ""
        view.endEditing(true)
        reload()
    }

    // MARK: Ausland

    private func foreignSection() -> FormSection {
        FormSection(id: "foreign", footer: L("Antippen, wenn du ein Auto aus dem Land siehst."), Plates.countries.map { country in
            let count = seen.first { $0.foreign && $0.code == country.sign }?.count ?? 0
            return FormRow.button("\(Region.flag(country.iso))  \(country.sign)  \(Region.countryName(country.iso))", id: "country:" + country.sign,
                                  role: .plain, value: count > 0 ? "✓ \(count)×" : nil) { [weak self] in
                let new = PlateStore.add(country.sign, foreign: true)
                self?.seen = PlateStore.list()
                UIImpactFeedbackGenerator(style: new ? .heavy : .light).impactOccurred()
                self?.model.speakPlate(Region.countryName(country.iso))
                self?.reload()
            }
        })
    }

    // MARK: Stand und Sammlung

    private func progressSection() -> FormSection {
        let progress = PlateProgress(seen, plates: Plates.all)
        func bar(_ title: String, _ value: Double, id: String) -> FormRow {
            FormRow.custom(id: "bar:" + id, make: {
                VStack([makeLabel(title, font: Theme.font(.subheadline, .semibold), color: Theme.label), makeProgressBar(value)], spacing: 6)
                    .padded(UIEdgeInsets(top: 4, left: 0, bottom: 4, right: 0))
            }, update: { view in
                guard let stack = view.subviews.first as? UIStackView else { return }
                (stack.arrangedSubviews.first as? UILabel)?.text = title
                (stack.arrangedSubviews.first as? UILabel)?.textColor = Theme.label
                (stack.arrangedSubviews.last as? UIProgressView)?.progress = Float(min(max(value, 0), 1))
            })
        }
        var rows: [FormRow]
        if showForeign {
            rows = [bar(L("%lld von %lld Ländern", progress.countries, Plates.countries.count), Double(progress.countries) / Double(max(Plates.countries.count, 1)), id: "countries")]
        } else {
            rows = [bar(L("%lld von %lld Kürzeln", progress.german, Plates.all.count), Double(progress.german) / Double(max(Plates.all.count, 1)), id: "german"),
                    bar(L("%lld von 16 Bundesländern", progress.states), Double(progress.states) / 16, id: "states")]
            for (id, count) in progress.byState.sorted(by: { ($1.value, $0.key) < ($0.value, $1.key) }) {
                let text = "\(count) / \(Plates.count(state: id, in: Plates.all))"
                rows.append(FormRow.plain(Region(id: id).name, id: "state:" + id).trailingView(key: text) {
                    HStack([makeLabel(text, font: Theme.font(.subheadline).monospacedDigits, color: Theme.secondaryLabel), StateStripesView(id: id)])
                })
            }
        }
        return FormSection(id: "progress", header: L("Dein Stand"), rows)
    }

    private func collectionSection(_ collected: [SeenPlate]) -> FormSection {
        var rows = collected.map { entry -> FormRow in
            FormRow.plain(name(entry), id: "seen:" + entry.id, subtitle: L("%lld× gesehen, zuerst %@", entry.count, Fmt.smart(entry.firstSeen)))
                .trailingView(key: entry.code) { PlateSignView(code: entry.code, country: entry.foreign ? "" : "D", height: 28) }
                .swipe([.delete { [weak self] in
                    PlateStore.remove(id: entry.id)
                    self?.seen = PlateStore.list()
                    self?.reload()
                }])
        }
        rows.append(FormRow.button(L("Alle löschen"), id: "clear", role: .destructive) { [weak self] in
            self?.confirm(L("Alle gesammelten Kennzeichen löschen?"), action: L("Alle löschen")) {
                PlateStore.clear()
                self?.seen = []
                self?.reload()
            }
        })
        return FormSection(id: "collected", header: L("Gesammelt"), rows)
    }

    private func name(_ entry: SeenPlate) -> String {
        if entry.foreign { return Plates.country(sign: entry.code).map { Region.countryName($0.iso) } ?? entry.code }
        guard let plate = Plates.all[entry.code] else { return entry.code }
        return plate.plainOrigin.isEmpty ? (plate.districts.first ?? plate.code) : plate.plainOrigin
    }
}
