import UIKit

// Hinweise über der Karte: Probefahrt, Rettungsgasse, Unwetter, Grenzschild, Reiseführer, Ankunft.

/** Runder oder eckiger Farbgrund mit Symbol. */
final class SymbolBadgeView: UIView {
    private let icon = UIImageView()
    private let side: CGFloat

    init(size side: CGFloat, round: Bool = true) {
        self.side = side
        super.init(frame: .zero)
        layer.cornerRadius = round ? side / 2 : side * 0.26
        addSubview(icon)
        icon.contentMode = .center
        icon.pin(to: self)
        size(width: side, height: side)
        setContentHuggingPriority(.required, for: .horizontal)
    }

    required init?(coder: NSCoder) { fatalError() }

    func set(_ symbol: String, hex: UInt32, foreground: UIColor = .white) {
        backgroundColor = UIColor(hex: hex)
        icon.image = Icon.image(symbol, size: side * 0.48, weight: .bold)
        icon.tintColor = foreground
    }

    static func guide(_ category: GuideCategory, size: CGFloat = 32) -> SymbolBadgeView {
        let badge = SymbolBadgeView(size: size)
        badge.set(category.symbol, hex: category.colorHex)
        return badge
    }

    func setWarning(_ kind: WeatherWarningKind, level: Int) {
        set(kind.symbol, hex: WeatherWarning.colorHex(level), foreground: level >= 3 ? .white : .black)
    }
}

/** Kleiner Symbolknopf auf grauem Grund. */
func makeSymbolButton(_ symbol: String, accessibility: String, width: CGFloat = 42, _ action: @escaping () -> Void) -> ActionButton {
    let button = ActionButton(nil)
    button.setImage(Icon.image(symbol, size: 16, weight: .bold), for: .normal)
    button.accessibilityLabel = accessibility
    button.size(width: width, height: 40)
    button.layer.cornerRadius = 20
    button.onTap = action
    button.setContentCompressionResistancePriority(.required, for: .horizontal)
    return button
}

private func tone(_ button: ActionButton) {
    button.tintColor = Theme.label
    button.setTitleColor(Theme.label, for: .normal)
    button.backgroundColor = Theme.secondaryLabel.withAlphaComponent(0.18)
}

/** Steuerung der Probefahrt: Pause, Tempo, zur nächsten Abbiegung. */
final class DemoDriveBarView: CardView {
    private let icon = makeIcon("play.rectangle.fill", size: 18, weight: .bold, color: SysColor.purple)
    private let titleLabel = makeLabel(L("Probefahrt"), font: Theme.font(.subheadline, .bold))
    private var pauseButton: ActionButton!
    private var speedButton: ActionButton!
    private var skipButton: ActionButton!
    private var paused: Bool?

    init(model: AppModel) {
        super.init(cornerRadius: 18, shadowRadius: 4)
        pauseButton = makeSymbolButton("pause.fill", accessibility: L("Pause"), width: 44) { [weak model] in model?.toggleDemoPause() }
        speedButton = ActionButton("1×", font: Theme.font(.subheadline, .bold)) { [weak model] in model?.cycleDemoSpeed() }
        speedButton.size(width: 44, height: 40)
        speedButton.layer.cornerRadius = 20
        skipButton = makeSymbolButton("forward.end.fill", accessibility: L("Zur nächsten Abbiegung"), width: 44) { [weak model] in model?.skipDemoToNextManeuver() }
        icon.setContentHuggingPriority(.required, for: .horizontal)
        titleLabel.adjustsFontSizeToFitWidth = true
        titleLabel.minimumScaleFactor = 0.7
        let row = HStack([icon, titleLabel, Spacer(minLength: 2), pauseButton, speedButton, skipButton], spacing: 8)
        content.addSubview(row)
        row.pin(to: content, insets: UIEdgeInsets(top: 7, left: 12, bottom: 7, right: 12))
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(_ demo: AppModel.DemoDrive) {
        if paused != demo.paused {
            paused = demo.paused
            pauseButton.setImage(Icon.image(demo.paused ? "play.fill" : "pause.fill", size: 16, weight: .bold), for: .normal)
            pauseButton.accessibilityLabel = demo.paused ? L("Weiterfahren") : L("Pause")
        }
        speedButton.setTitle("\(demo.factor)×", for: .normal)
        speedButton.accessibilityLabel = L("Tempo der Probefahrt: %lldfach", demo.factor)
        titleLabel.textColor = Theme.label
        for button in [pauseButton!, speedButton!, skipButton!] { tone(button) }
    }
}

/** „Rettungsgasse bilden“ mit kleiner Zeichnung: links nach links, alle anderen nach rechts. */
final class RescueLaneBannerView: UIView {
    init(onClose: @escaping () -> Void) {
        super.init(frame: .zero)
        backgroundColor = UIColor(red: 0.07, green: 0.31, blue: 0.68, alpha: 1)
        layer.cornerRadius = 18
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.25
        layer.shadowRadius = 4
        layer.shadowOffset = CGSize(width: 0, height: 1)
        let drawing = RescueLaneDrawing()
        drawing.size(width: 64, height: 58)
        let title = makeLabel(L("Rettungsgasse bilden"), font: Theme.system(18, .heavy), color: .white)
        title.adjustsFontSizeToFitWidth = true
        title.minimumScaleFactor = 0.7
        let detail = makeLabel(L("Linke Spur nach links, alle anderen nach rechts"), font: Theme.font(.footnote, .semibold), color: .white, lines: 2)
        let close = ActionButton(nil)
        close.setImage(Icon.image("xmark", size: 14, weight: .bold), for: .normal)
        close.tintColor = .white
        close.accessibilityLabel = L("Schließen")
        close.size(width: 40, height: 40)
        close.onTap = onClose
        let row = HStack([drawing, VStack([title, detail], spacing: 1), close], spacing: 12)
        addSubview(row)
        row.pin(to: self, insets: UIEdgeInsets(top: 8, left: 10, bottom: 8, right: 4))
    }

    required init?(coder: NSCoder) { fatalError() }
}

/** Zwei Spuren von oben, dazwischen die freie Gasse mit Rettungswagen. */
private final class RescueLaneDrawing: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ rect: CGRect) {
        let w = bounds.width, h = bounds.height
        func fill(_ rect: CGRect, _ radius: CGFloat, _ color: UIColor) {
            color.setFill()
            UIBezierPath(roundedRect: rect, cornerRadius: radius).fill()
        }
        fill(bounds, 8, UIColor(white: 0.22, alpha: 1))
        for y in [0.05, 0.37, 0.69] as [CGFloat] {
            for x in [0.04, 0.79] as [CGFloat] {
                let car = CGRect(x: w * x, y: h * y, width: w * 0.17, height: h * 0.27)
                fill(car, 3, UIColor(white: 0.8, alpha: 1))
                fill(car.insetBy(dx: 2, dy: h * 0.08), 1, UIColor.black.withAlphaComponent(0.35))
            }
        }
        let ambulance = CGRect(x: w * 0.40, y: h * 0.42, width: w * 0.2, height: h * 0.38)
        fill(ambulance, 3, .white)
        fill(CGRect(x: ambulance.minX, y: ambulance.midY - 1.5, width: ambulance.width, height: 3), 0, .red)
        fill(CGRect(x: ambulance.minX + 2, y: ambulance.minY + 2, width: ambulance.width - 4, height: 3), 0, .cyan)
        let arrow = UIBezierPath()
        arrow.move(to: CGPoint(x: w * 0.5, y: h * 0.08))
        arrow.addLine(to: CGPoint(x: w * 0.41, y: h * 0.27))
        arrow.addLine(to: CGPoint(x: w * 0.59, y: h * 0.27))
        arrow.close()
        SysColor.green.setFill()
        arrow.fill()
    }
}

/** Nächstes Warngebiet in der Navigation; tippen zeigt alle Warnungen. */
final class WeatherAheadPillView: CardView {
    private let badge = SymbolBadgeView(size: 30, round: false)
    private let titleLabel = makeLabel(font: Theme.system(16, .bold))
    private let distanceLabel = makeLabel(font: Theme.system(15, .semibold, monospaced: true))
    private let onTap: () -> Void

    init(onTap: @escaping () -> Void) {
        self.onTap = onTap
        super.init(cornerRadius: 20, shadowRadius: 3)
        capsule = true
        titleLabel.adjustsFontSizeToFitWidth = true
        titleLabel.minimumScaleFactor = 0.7
        distanceLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        let row = HStack([badge, titleLabel, distanceLabel], spacing: 8)
        content.addSubview(row)
        row.pin(to: content, insets: UIEdgeInsets(top: 5, left: 10, bottom: 5, right: 14))
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func tapped() { onTap() }

    func update(_ ahead: AppModel.WeatherAhead) {
        badge.setWarning(ahead.kind, level: ahead.level)
        titleLabel.text = ahead.title
        titleLabel.textColor = Theme.label
        distanceLabel.text = ahead.distanceText.map { L("in %@", $0) } ?? L("hier")
        distanceLabel.textColor = Theme.secondaryLabel
        accessibilityLabel = "\(ahead.title), \(distanceLabel.text ?? "")"
    }
}

/** Zeile im Routen-Panel: schwerste Warnung auf der Strecke; tippen zeigt alle. */
final class RouteWarningsRowView: UIControl {
    private let badge = SymbolBadgeView(size: 32, round: false)
    private let titleLabel = makeLabel(font: Theme.font(.caption1, .semibold), lines: 0)
    private let placeLabel = makeLabel(font: Theme.font(.caption2), lines: 0)
    private let chevron = makeIcon("chevron.right", size: 12, weight: .semibold)
    var onTap: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        chevron.setContentHuggingPriority(.required, for: .horizontal)
        let row = HStack([badge, VStack([titleLabel, placeLabel], spacing: 1), chevron], spacing: 8)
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

    func set(_ items: [WeatherWarningOnRoute]) {
        guard let worst = items.max(by: { $0.warning.level < $1.warning.level }) else { return }
        badge.setWarning(worst.warning.kind, level: worst.warning.level)
        titleLabel.text = items.count == 1 ? worst.warning.title : L("%@ und %lld weitere", worst.warning.title, items.count - 1)
        titleLabel.textColor = Theme.label
        placeLabel.text = WeatherWarningText.place(worst)
        placeLabel.textColor = Theme.secondaryLabel
        chevron.tintColor = Theme.secondaryLabel
        accessibilityLabel = "\(titleLabel.text ?? ""), \(placeLabel.text ?? "")"
    }
}

/** „Willkommen in Bayern!“ mit Landesfarben bzw. Flagge, bei neuen Ländern mit den wichtigsten Regeln. */
final class BorderBannerView: CardView {
    private let emblem = UIView()
    private let titleLabel = makeLabel(font: Theme.font(.headline), lines: 0)
    private let detailLabel = makeLabel(font: Theme.font(.caption1), lines: 0)
    private let noteLabel = makeLabel(L("Angaben ohne Gewähr"), font: Theme.font(.caption2))
    private var closeButton: ActionButton!
    private var shown: JourneyTracker.BorderSign?

    init(onClose: @escaping () -> Void) {
        super.init(cornerRadius: 18, shadowRadius: 4)
        closeButton = makeSymbolButton("xmark", accessibility: L("Schließen"), width: 40, onClose)
        emblem.size(width: 46, height: 40)
        let row = HStack([emblem, VStack([titleLabel, detailLabel, noteLabel], spacing: 3), closeButton], spacing: 12, alignment: .top)
        content.addSubview(row)
        row.pin(to: content, insets: UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12))
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(_ sign: JourneyTracker.BorderSign, settings: AppSettings) {
        titleLabel.textColor = Theme.label
        noteLabel.textColor = Theme.secondaryLabel
        tone(closeButton)
        let rules = sign.newCountry && settings.borderRules ? CountryRules.rules(sign.region.country) : nil
        detailLabel.textColor = rules == nil ? Theme.secondaryLabel : Theme.label
        guard shown != sign else { return }
        shown = sign
        titleLabel.text = sign.newCountry ? Region.welcome(country: sign.region.country) : Region.welcome(sign.region.id)
        detailLabel.text = rules?.spoken ?? sign.region.capital.map { L("Landeshauptstadt: %@", $0) }
        detailLabel.isHidden = detailLabel.text == nil
        noteLabel.isHidden = rules == nil
        emblem.subviews.forEach { $0.removeFromSuperview() }
        if sign.newCountry || sign.region.stripes.isEmpty {
            let flag = makeLabel(Region.flag(sign.region.country), font: UIFont.systemFont(ofSize: 38))
            emblem.addSubview(flag)
            flag.pin(to: emblem)
        } else {
            let flag = StateStripesView(id: sign.region.id, width: 46, height: 32)
            emblem.addSubview(flag)
            flag.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([flag.leadingAnchor.constraint(equalTo: emblem.leadingAnchor), flag.topAnchor.constraint(equalTo: emblem.topAnchor)])
        }
    }
}

/** Landesfarben als kleine Flagge (keine Wappen). */
final class StateStripesView: UIView {
    init(id: String, width: CGFloat = 26, height: CGFloat = 17) {
        super.init(frame: .zero)
        let stack = VStack(Region(id: id).stripes.map { hex in
            let stripe = UIView()
            stripe.backgroundColor = UIColor(hex: hex)
            return stripe
        }, spacing: 0)
        stack.distribution = .fillEqually
        addSubview(stack)
        stack.pin(to: self)
        clipsToBounds = true
        layer.cornerRadius = height * 0.17
        layer.borderWidth = 0.5
        layer.borderColor = UIColor.gray.withAlphaComponent(0.5).cgColor
        size(width: width, height: height)
        setContentHuggingPriority(.required, for: .horizontal)
    }

    required init?(coder: NSCoder) { fatalError() }
}

/** Laufende Geschichte: Thema, Ort, Quelle und Stopp. */
final class GuideBannerView: CardView {
    private let badge = SymbolBadgeView(size: 36)
    private let nameLabel = makeLabel(font: Theme.font(.subheadline, .bold))
    private let sourceLabel = makeLabel(L("Quelle: Wikipedia, CC BY-SA 4.0, gekürzt"), font: Theme.font(.caption2))
    private var stopButton: ActionButton!
    private var speaking: Bool?

    init(onStop: @escaping () -> Void) {
        super.init(cornerRadius: 18, shadowRadius: 4)
        stopButton = makeSymbolButton("stop.fill", accessibility: L("Geschichte beenden"), onStop)
        for label in [nameLabel, sourceLabel] {
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.8
        }
        let row = HStack([badge, VStack([nameLabel, sourceLabel], spacing: 1), stopButton], spacing: 10)
        content.addSubview(row)
        row.pin(to: content, insets: UIEdgeInsets(top: 8, left: 12, bottom: 8, right: 12))
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(_ story: GuideStory, speaking: Bool) {
        badge.set(story.place.category.symbol, hex: story.place.category.colorHex)
        nameLabel.text = story.place.name
        nameLabel.textColor = Theme.label
        sourceLabel.textColor = Theme.secondaryLabel
        tone(stopButton)
        if self.speaking != speaking {
            self.speaking = speaking
            stopButton.setImage(Icon.image(speaking ? "stop.fill" : "xmark", size: 16, weight: .bold), for: .normal)
            stopButton.accessibilityLabel = speaking ? L("Geschichte beenden") : L("Schließen")
        }
    }
}

/** Ankunft: neue Abzeichen und der Weg zum Reise-Poster. */
final class ArrivalCardView: CardView {
    private let rows = VStack([], spacing: 10)
    private var shown: String?
    var onPoster: ((Trip) -> Void)?
    var onClose: (() -> Void)?

    init() {
        super.init(cornerRadius: 18, shadowRadius: 4)
        content.addSubview(rows)
        rows.pin(to: content, insets: UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12))
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(_ arrival: JourneyTracker.Arrival, showPoster: Bool) {
        let key = "\(arrival.id)|\(showPoster)|\(Theme.isDark)"
        guard key != shown else { return }
        shown = key
        rows.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let title = IconLabel(L("Angekommen!"), icon: "flag.checkered", font: Theme.font(.headline), color: Theme.label)
        let close = makeSymbolButton("xmark", accessibility: L("Schließen"), width: 40) { [weak self] in self?.onClose?() }
        tone(close)
        rows.addArrangedSubview(HStack([title, Spacer(), close]))
        for badge in arrival.badges {
            let icon = SymbolBadgeView(size: 36)
            icon.set(badge.symbol, hex: badge.colorHex)
            rows.addArrangedSubview(HStack([icon, VStack([
                makeLabel(L("Neues Abzeichen: %@!", badge.title), font: Theme.font(.subheadline, .bold), color: Theme.label, lines: 0),
                makeLabel(badge.detail, font: Theme.font(.caption1), color: Theme.secondaryLabel, lines: 0),
            ], spacing: 1)], spacing: 10))
        }
        if showPoster {
            rows.addArrangedSubview(FilledButton(L("Reise-Poster ansehen"), icon: "photo.artframe") { [weak self] in self?.onPoster?(arrival.trip) })
        }
    }
}

/** Alle Warnungen auf der Route mit Zeitraum und Verhaltenshinweis. */
final class WeatherWarningsViewController: FormViewController, SheetSizing {
    private let model: AppModel
    var preferredDetents: [SheetDetent] { [.medium, .large] }

    init(model: AppModel) {
        self.model = model
        super.init(title: L("Unwetter auf der Route"))
    }

    required init?(coder: NSCoder) { fatalError() }

    override func makeSections() -> [FormSection] {
        var sections: [FormSection] = []
        if let warnings = model.weatherOnRoute, warnings.routeId == model.lastRoute?.id {
            if warnings.items.isEmpty {
                sections.append(FormSection(id: "none", [FormRow.plain(L("Keine Warnung für die Zeit deiner Fahrt."), id: "none").labelIcon("checkmark.circle.fill")]))
            }
            for item in warnings.items {
                sections.append(FormSection(id: "warning:" + item.id, [FormRow.custom(id: "warning:\(item.id)|\(Theme.isDark)", make: { Self.view(item) })]))
            }
        } else {
            sections.append(FormSection(id: "loading", [FormRow.loading(L("Warnungen werden geladen (dauert bis zu einer Minute) …"))]))
        }
        sections.append(FormSection(id: "source", footer: L("Amtliche Warnungen für Deutschland, passend zu deiner Durchfahrtszeit. Quelle: Deutscher Wetterdienst. Ohne Gewähr."), []))
        return sections
    }

    private static func view(_ item: WeatherWarningOnRoute) -> UIView {
        let badge = SymbolBadgeView(size: 40, round: false)
        badge.setWarning(item.warning.kind, level: item.warning.level)
        let head = HStack([badge, VStack([
            makeLabel(item.warning.title, font: Theme.font(.headline), color: Theme.label, lines: 0),
            makeLabel(WeatherWarning.levelLabel(item.warning.level), font: Theme.font(.caption1, .semibold), color: Theme.secondaryLabel),
        ], spacing: 2)], spacing: 10)
        return VStack([
            head,
            IconLabel(WeatherWarningText.place(item), icon: "road.lanes", font: Theme.font(.subheadline), color: Theme.label),
            IconLabel(WeatherWarningText.period(item.warning), icon: "clock", font: Theme.font(.subheadline), color: Theme.label),
            makeLabel(item.warning.text, font: Theme.font(.footnote), color: Theme.secondaryLabel, lines: 0),
        ], spacing: 8).padded(UIEdgeInsets(top: 4, left: 0, bottom: 4, right: 0))
    }
}
