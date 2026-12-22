import UIKit

/** Eine Einstellungsseite: Formular mit Helfern für Schalter, Unterseiten und Farbzeilen. */
class SettingsPage: FormViewController {
    let model: AppModel
    var settings: AppSettings { model.settings }
    private let pageBuilder: ((SettingsPage) -> [FormSection])?
    /** Aufgeklappte Farbzeilen (IDs). */
    var expandedColors: Set<String> = []

    init(_ title: String, model: AppModel, build: ((SettingsPage) -> [FormSection])? = nil) {
        self.model = model
        pageBuilder = build
        super.init(title: title)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func makeSections() -> [FormSection] {
        pageBuilder?(self) ?? []
    }

    // MARK: Zeilen

    /** Schalter mit Symbol-Kästchen. */
    func toggle(_ title: String, _ symbol: String, _ color: UIColor, _ keyPath: ReferenceWritableKeyPath<AppSettings, Bool>) -> FormRow {
        FormRow.toggle(title, id: "toggle:\(keyPath.hashValue)", icon: FormIcon(symbol, color), isOn: settings.bind(keyPath))
    }

    /** Unterseite mit Symbol-Kästchen und aktuellem Wert. */
    func link(_ title: String, _ symbol: String, _ color: UIColor, value: String? = nil, dots: [UInt32]? = nil,
              _ page: @escaping (AppModel) -> UIViewController) -> FormRow {
        let row = FormRow.link(title, icon: FormIcon(symbol, color), value: value) { [weak self] in
            guard let self = self else { return nil }
            return page(self.model)
        }
        if let dots = dots {
            row.trailingView(key: dots.map { "\($0)" }.joined(separator: ",") + "\(Theme.isDark)") { ColorDotsView(hexes: dots) }
        }
        return row
    }

    func picker<T: Hashable>(_ title: String, _ symbol: String, _ color: UIColor, options: [(String, T)],
                             _ keyPath: ReferenceWritableKeyPath<AppSettings, T>) -> FormRow {
        FormRow.picker(title, id: "picker:\(keyPath.hashValue)", icon: FormIcon(symbol, color), options: options, selection: settings.bind(keyPath))
    }

    /** Farbeinstellung: aktuelle Farbe; aufgeklappt Palette, „Automatisch“ und Farbrad. */
    func colorRow(_ title: String, _ symbol: String, hex: Bind<UInt32?>, autoHex: UInt32? = nil) -> FormRow {
        let id = "color:" + title
        let expanded = expandedColors.contains(id)
        let current = hex.get() ?? autoHex ?? 0
        let row = FormRow.custom(id: id, make: { ColorSettingView() }, update: { [weak self] view in
            (view as? ColorSettingView)?.update(title: title, symbol: symbol, hex: hex.get(), autoHex: autoHex, expanded: expanded,
                                                 toggle: {
                                                     guard let self = self else { return }
                                                     if self.expandedColors.contains(id) { self.expandedColors.remove(id) } else { self.expandedColors.insert(id) }
                                                     self.reload()
                                                 },
                                                 pick: { hex.set($0); self?.reload() },
                                                 openWheel: {
                                                     self?.presentSheet(ColorWheelViewController(initial: current) { picked in
                                                         hex.set(picked)
                                                         self?.reload()
                                                     })
                                                 })
        })
        row.trailingKey = "\(expanded)|\(hex.get().map { "\($0)" } ?? "auto")|\(autoHex ?? 0)|\(Theme.isDark)"
        return row
    }

    /** Vorschau der Farben als Kopf einer Farbseite. */
    func previewRow() -> FormRow {
        FormRow.custom(id: "themePreview", bare: true, make: { ThemePreviewView() }, update: { [weak self] view in
            guard let self = self else { return }
            (view as? ThemePreviewView)?.update(self.settings)
        })
    }

    func note(_ text: String, id: String) -> FormRow {
        FormRow.plain(text, id: id).with {
            $0.titleFont = Theme.font(.footnote)
            $0.titleColor = Theme.secondaryLabel
        }
    }
}

/** Kleine überlappende Farbpunkte (Vorschau der gewählten Farben in der Übersicht). */
final class ColorDotsView: UIView {
    init(hexes: [UInt32]) {
        super.init(frame: .zero)
        let stack = UIStackView()
        stack.spacing = -6
        for hex in hexes {
            let dot = UIView()
            dot.backgroundColor = UIColor(hex: hex)
            dot.size(width: 18, height: 18)
            dot.layer.cornerRadius = 9
            dot.layer.borderWidth = 2
            dot.layer.borderColor = Theme.groupedCell.cgColor
            stack.addArrangedSubview(dot)
        }
        addSubview(stack)
        stack.pin(to: self)
    }

    required init?(coder: NSCoder) { fatalError() }
}

/** Eine Farbeinstellung (aufklappbar). */
final class ColorSettingView: UIView {
    private let header = ActionButton(nil)
    private let iconBox = UIView()
    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let nameLabel = UILabel()
    private let currentDot = UIView()
    private let chevron = UIImageView(image: Icon.image("chevron.right", size: 13, weight: .semibold))
    private let grid = UIStackView()
    private let wheelButton = ActionButton(L("Eigene Farbe aus dem Farbrad"), icon: "eyedropper.halffull")
    private var symbol = ""
    private var toggle: (() -> Void)?
    private var openWheel: (() -> Void)?
    private var gridSignature = ""

    override init(frame: CGRect) {
        super.init(frame: frame)
        iconBox.layer.cornerRadius = 7
        iconBox.size(width: 29, height: 29)
        iconBox.addSubview(iconView)
        iconView.contentMode = .center
        iconView.pin(to: iconBox)
        currentDot.size(width: 24, height: 24)
        currentDot.layer.cornerRadius = 12
        currentDot.layer.borderWidth = 0.5
        nameLabel.setContentHuggingPriority(.required, for: .horizontal)
        chevron.setContentHuggingPriority(.required, for: .horizontal)
        let line = HStack([iconBox, titleLabel, Spacer(minLength: 8), nameLabel, currentDot, chevron], spacing: 12)
        line.isUserInteractionEnabled = false
        header.addSubview(line)
        line.pin(to: header)
        header.onTap = { [weak self] in self?.toggle?() }
        grid.axis = .vertical
        grid.spacing = 10
        wheelButton.contentHorizontalAlignment = .leading
        wheelButton.onTap = { [weak self] in self?.openWheel?() }
        let stack = VStack([header, grid, wheelButton], spacing: 12)
        addSubview(stack)
        stack.pin(to: self, insets: UIEdgeInsets(top: 2, left: 0, bottom: 2, right: 0))
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(title: String, symbol: String, hex: UInt32?, autoHex: UInt32?, expanded: Bool,
                toggle: @escaping () -> Void, pick: @escaping (UInt32?) -> Void, openWheel: @escaping () -> Void) {
        self.toggle = toggle
        self.openWheel = openWheel
        let current = hex ?? autoHex ?? 0
        iconBox.backgroundColor = UIColor(hex: current)
        iconBox.layer.borderWidth = HexColor.isLight(current) ? 0.5 : 0
        iconBox.layer.borderColor = Theme.label.withAlphaComponent(0.25).cgColor
        if symbol != self.symbol {
            self.symbol = symbol
            iconView.image = Icon.image(symbol, size: 14, weight: .semibold)
        }
        iconView.tintColor = UIColor(hex: HexColor.contrastText(on: current))
        titleLabel.text = title
        titleLabel.textColor = Theme.label
        nameLabel.text = hex == nil ? L("Automatisch") : ColorPalette.name(of: current)
        nameLabel.textColor = Theme.secondaryLabel
        currentDot.backgroundColor = UIColor(hex: current)
        currentDot.layer.borderColor = Theme.label.withAlphaComponent(0.2).cgColor
        chevron.tintColor = Theme.tertiaryLabel
        chevron.transform = expanded ? CGAffineTransform(rotationAngle: .pi / 2) : .identity
        grid.isHidden = !expanded
        wheelButton.isHidden = !expanded
        wheelButton.tintColor = Theme.tint
        guard expanded else { return }

        let signature = "\(hex.map { "\($0)" } ?? "auto")|\(autoHex ?? 0)|\(Theme.isDark)"
        guard signature != gridSignature else { return }
        gridSignature = signature
        grid.arrangedSubviews.forEach { $0.removeFromSuperview() }
        var items: [UIView] = []
        if let autoHex = autoHex {
            items.append(SwatchButton(hex: autoHex, selected: hex == nil, isAuto: true) { pick(nil) })
        }
        for swatch in ColorPalette.swatches {
            let button = SwatchButton(hex: swatch.hex, selected: hex == swatch.hex, isAuto: false) { pick(swatch.hex) }
            button.accessibilityLabel = swatch.name
            items.append(button)
        }
        let perRow = 7
        for start in stride(from: 0, to: items.count, by: perRow) {
            let slice = Array(items[start..<min(start + perRow, items.count)])
            let row = UIStackView(arrangedSubviews: slice + (0..<(perRow - slice.count)).map { _ in UIView() })
            row.distribution = .fillEqually
            row.spacing = 6
            grid.addArrangedSubview(row)
        }
    }
}

/** Farbkreis der Palette; Häkchen in Kontrastfarbe, „A“ für Automatisch. */
final class SwatchButton: ActionButton {
    convenience init(hex: UInt32, selected: Bool, isAuto: Bool, action: @escaping () -> Void) {
        self.init(type: .custom)
        onTap = action
        let circle = UIView()
        circle.isUserInteractionEnabled = false
        circle.backgroundColor = UIColor(hex: hex)
        circle.layer.cornerRadius = 18
        circle.layer.borderWidth = 0.5
        circle.layer.borderColor = Theme.label.withAlphaComponent(0.18).cgColor
        circle.size(width: 36, height: 36)
        addSubview(circle)
        circle.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([circle.centerXAnchor.constraint(equalTo: centerXAnchor), circle.centerYAnchor.constraint(equalTo: centerYAnchor)])
        let contrast = UIColor(hex: HexColor.contrastText(on: hex))
        if isAuto {
            let label = makeLabel("A", font: Theme.system(15, .bold, rounded: true), color: contrast)
            label.textAlignment = .center
            circle.addSubview(label)
            label.pin(to: circle)
        } else if selected {
            let check = makeIcon("checkmark", size: 14, weight: .bold, color: contrast)
            circle.addSubview(check)
            check.pin(to: circle)
        }
        let ring = UIView()
        ring.isUserInteractionEnabled = false
        ring.layer.cornerRadius = 21
        ring.layer.borderWidth = selected ? 2.5 : 0
        ring.layer.borderColor = Theme.label.cgColor
        ring.size(width: 42, height: 42)
        addSubview(ring)
        ring.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([ring.centerXAnchor.constraint(equalTo: centerXAnchor), ring.centerYAnchor.constraint(equalTo: centerYAnchor)])
        size(height: 44)
        if selected { accessibilityTraits.insert(.selected) }
    }
}

/** Live-Vorschau: Mini-Karte mit Route und Standort-Pfeil, Navigationsleiste und Knopf in den gewählten Farben. */
final class ThemePreviewView: UIView {
    private let canvas = PreviewMapCanvas()
    private let hud = HudPanel(cornerRadius: 14)
    private let arrow = UIImageView()
    private let distance = UILabel()
    private let instruction = UILabel()
    private let toggle = UISwitch()
    private let doneLabel = UILabel()
    private let startLabel = UILabel()
    private let startBox = UIView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        layer.cornerRadius = 20
        layer.borderWidth = 1
        size(height: 230)
        addSubview(canvas)
        canvas.pin(to: self)

        arrow.contentMode = .center
        distance.text = "300 m"
        instruction.text = L("Rechts abbiegen auf Hauptstraße")
        let hudRow = HStack([arrow, VStack([distance, instruction], spacing: 0), Spacer()], spacing: 12)
        hud.content.addSubview(hudRow)
        hudRow.pin(to: hud.content, insets: UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12))
        addSubview(hud)
        hud.translatesAutoresizingMaskIntoConstraints = false

        toggle.isOn = true
        toggle.isUserInteractionEnabled = false
        doneLabel.text = L("Fertig")
        doneLabel.font = Theme.font(.subheadline, .semibold)
        startLabel.text = L("Navigation starten")
        startLabel.font = Theme.font(.subheadline, .semibold)
        startBox.addSubview(startLabel)
        startLabel.pin(to: startBox, insets: UIEdgeInsets(top: 8, left: 14, bottom: 8, right: 14))
        let bottom = HStack([toggle, doneLabel, Spacer(), startBox], spacing: 8)
        addSubview(bottom)
        bottom.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            hud.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            hud.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            hud.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            bottom.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            bottom.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            bottom.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(_ settings: AppSettings) {
        layer.borderColor = Theme.label.withAlphaComponent(0.1).cgColor
        canvas.routeHex = settings.routeHex
        canvas.puckHex = settings.puckHex
        canvas.dark = Theme.isDark
        canvas.setNeedsDisplay()
        hud.applyHud(settings)
        let text = settings.hudText
        arrow.image = Icon.image("arrow.turn.up.right", size: settings.largeHud ? 30 : 24, weight: .bold)
        arrow.tintColor = text
        distance.font = Theme.system(settings.largeHud ? 24 : 20, .bold)
        distance.textColor = text
        instruction.font = Theme.system(settings.largeHud ? 15 : 13, .medium)
        instruction.textColor = text
        toggle.onTintColor = Theme.tint
        doneLabel.textColor = Theme.tint
        startLabel.textColor = settings.buttonText
        startBox.backgroundColor = settings.accent
        startBox.layer.borderWidth = HexColor.isLight(settings.accentHex) ? 0.5 : 0
        startBox.layer.borderColor = Theme.label.withAlphaComponent(0.2).cgColor
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        startBox.layer.cornerRadius = startBox.bounds.height / 2
    }
}

/** Stilisierte Karte: Blöcke, Straßen, Route mit Umrandung, Standort-Pfeil. */
private final class PreviewMapCanvas: UIView {
    var routeHex: UInt32 = ColorKeys.defaultRoute
    var puckHex: UInt32 = ColorKeys.defaultPuck
    var dark = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentMode = .redraw
    }

    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ rect: CGRect) {
        guard let cg = UIGraphicsGetCurrentContext() else { return }
        let size = bounds.size
        UIColor(hex: dark ? 0x24272B : 0xF2EFE9).setFill()
        cg.fill(bounds)
        UIColor(hex: dark ? 0x2F3338 : 0xE4DFD6).setFill()
        for (x, y, w, h) in [(0.05, 0.42, 0.3, 0.2), (0.45, 0.4, 0.22, 0.25), (0.75, 0.38, 0.22, 0.3), (0.05, 0.74, 0.3, 0.3), (0.72, 0.78, 0.25, 0.25)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
            UIBezierPath(roundedRect: CGRect(x: x * size.width, y: y * size.height, width: w * size.width, height: h * size.height), cornerRadius: 4).fill()
        }
        let streets = UIBezierPath()
        streets.move(to: CGPoint(x: 0, y: size.height * 0.68))
        streets.addLine(to: CGPoint(x: size.width, y: size.height * 0.7))
        streets.move(to: CGPoint(x: size.width * 0.4, y: 0))
        streets.addLine(to: CGPoint(x: size.width * 0.38, y: size.height))
        streets.move(to: CGPoint(x: size.width * 0.7, y: size.height * 0.7))
        streets.addLine(to: CGPoint(x: size.width * 0.7, y: 0))
        streets.lineWidth = 12
        streets.lineCapStyle = .round
        (dark ? UIColor(hex: 0x4A4F56) : UIColor.white).setStroke()
        streets.stroke()

        let route = UIBezierPath()
        route.move(to: CGPoint(x: size.width * 0.39, y: size.height * 0.98))
        route.addLine(to: CGPoint(x: size.width * 0.385, y: size.height * 0.69))
        route.addLine(to: CGPoint(x: size.width * 0.7, y: size.height * 0.7))
        route.addLine(to: CGPoint(x: size.width * 0.7, y: size.height * 0.3))
        route.lineCapStyle = .round
        route.lineJoinStyle = .round
        route.lineWidth = 9
        UIColor(hex: HexColor.darker(routeHex, by: 0.6)).setStroke()
        route.stroke()
        route.lineWidth = 6
        UIColor(hex: routeHex).setStroke()
        route.stroke()

        let center = CGPoint(x: size.width * 0.385, y: size.height * 0.82)
        let r: CGFloat = 13
        (HexColor.isLight(puckHex) ? UIColor(hex: 0x333333) : UIColor.white).setFill()
        cg.fillEllipse(in: CGRect(x: center.x - r - 3, y: center.y - r - 3, width: 2 * r + 6, height: 2 * r + 6))
        UIColor(hex: puckHex).setFill()
        cg.fillEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r))
        let arrow = UIBezierPath()
        arrow.move(to: CGPoint(x: center.x, y: center.y - 8))
        arrow.addLine(to: CGPoint(x: center.x + 6, y: center.y + 7))
        arrow.addLine(to: CGPoint(x: center.x, y: center.y + 3))
        arrow.addLine(to: CGPoint(x: center.x - 6, y: center.y + 7))
        arrow.close()
        UIColor(hex: HexColor.contrastText(on: puckHex)).setFill()
        arrow.fill()
    }
}

/** Nachbau des App-Symbols (leuchtender Pfeil auf dunkelblauem Verlauf). */
final class AppIconBadgeView: UIView {
    private let gradient = CAGradientLayer()
    private let arrow = UIImageView()
    private let snow = CAShapeLayer()
    private let snowClip = CALayer()
    private let badge = UILabel()
    private let side: CGFloat
    private var season: Season?

    init(size: CGFloat) {
        side = size
        super.init(frame: .zero)
        gradient.colors = [UIColor(hex: 0x123A6B).cgColor, UIColor(hex: 0x071A33).cgColor]
        gradient.cornerRadius = size * 0.23
        layer.addSublayer(gradient)
        arrow.image = Icon.image("location.north.fill", size: size * 0.5, weight: .bold)
        arrow.tintColor = UIColor(hex: 0xBFF3FF)
        arrow.contentMode = .center
        arrow.transform = CGAffineTransform(rotationAngle: 20 * .pi / 180)
        arrow.layer.shadowColor = UIColor(hex: 0x7FE7FF).cgColor
        arrow.layer.shadowOpacity = 0.8
        arrow.layer.shadowRadius = size * 0.06
        arrow.layer.shadowOffset = .zero
        addSubview(arrow)
        snow.fillColor = UIColor.white.cgColor
        snow.shadowColor = UIColor.black.cgColor
        snow.shadowOpacity = 0.15
        snow.shadowRadius = 1
        snow.shadowOffset = CGSize(width: 0, height: -1)
        snowClip.cornerRadius = size * 0.23
        snowClip.masksToBounds = true
        snowClip.isHidden = true
        snowClip.addSublayer(snow)
        layer.addSublayer(snowClip)
        badge.font = .systemFont(ofSize: size * 0.3)
        badge.isHidden = true
        addSubview(badge)
        self.size(width: size, height: size)
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.2
        layer.shadowRadius = 2
        layer.shadowOffset = CGSize(width: 0, height: 2)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        gradient.frame = bounds
        arrow.bounds = bounds
        arrow.center = CGPoint(x: bounds.midX, y: bounds.midY)
        snowClip.frame = bounds
        snow.frame = bounds
        snow.path = Self.snowPath(in: bounds)
        badge.sizeToFit()
        badge.center = CGPoint(x: bounds.maxX - badge.bounds.width / 2 + side * 0.08, y: bounds.maxY - badge.bounds.height / 2 + side * 0.06)
    }

    /** Jahreszeiten-Look: verschneit im Winter, sonst ein kleines Abzeichen; nil = normales Logo. */
    func setSeason(_ newSeason: Season?) {
        guard newSeason != season else { return }
        season = newSeason
        snowClip.isHidden = !(newSeason?.snowy ?? false)
        if let newSeason, newSeason != .winter {
            badge.text = newSeason == .christmas ? "🎄" : newSeason.mascot
            badge.isHidden = false
        } else {
            badge.isHidden = true
        }
        setNeedsLayout()
    }

    /** Schneehaube: Wellen im unteren Drittel (die runden Ecken schneidet `snowClip` ab). */
    private static func snowPath(in rect: CGRect) -> CGPath {
        let height = rect.height * 0.32
        let area = CGRect(x: rect.minX, y: rect.maxY - height, width: rect.width, height: height)
        let path = UIBezierPath()
        let top = area.minY + area.height * 0.35
        path.move(to: CGPoint(x: area.minX, y: area.maxY))
        path.addLine(to: CGPoint(x: area.minX, y: top + area.height * 0.15))
        let bumps = 4
        let width = area.width / CGFloat(bumps)
        for i in 0..<bumps {
            let x0 = area.minX + CGFloat(i) * width
            let peak = top - (i % 2 == 0 ? area.height * 0.25 : area.height * 0.05)
            path.addQuadCurve(to: CGPoint(x: x0 + width, y: top + area.height * (i % 2 == 0 ? 0.08 : 0.18)),
                              controlPoint: CGPoint(x: x0 + width / 2, y: peak))
        }
        path.addLine(to: CGPoint(x: area.maxX, y: area.maxY))
        path.close()
        return path.cgPath
    }
}

/** Kopf der Einstellungen: App-Symbol, Name, Version + Codename — in der gewählten Oberflächenfarbe getönt.
 *  Mittig mit Höchstbreite (über die volle Breite wirkte die Karte lang gezogen und der Inhalt klein). */
final class SettingsHeaderCard: UIView {
    private let card = UIView()
    private let gradient = CAGradientLayer()
    private let versionLabel = UILabel()
    private let codenameLabel = UILabel()
    private let nameLabel = UILabel()
    private let profile = IconLabel("", icon: "car.fill", font: Theme.font(.caption1, .medium), spacing: 4)
    private let offline = IconLabel(L("Offline"), icon: "wifi.slash", font: Theme.font(.caption1, .medium), spacing: 4)
    private let icon = AppIconBadgeView(size: 64)
    private let particles = SeasonalEffectView(compact: true)
    private let mascot = SeasonalMascotView(fontSize: 38)
    /** Antippen → „Über LumoGo“. */
    var onTap: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        gradient.cornerRadius = 20
        gradient.startPoint = CGPoint(x: 0, y: 0)
        gradient.endPoint = CGPoint(x: 1, y: 1)
        gradient.borderWidth = 1
        card.layer.addSublayer(gradient)
        nameLabel.text = "LumoGo"
        nameLabel.font = Theme.font(.title2, .bold)
        versionLabel.font = Theme.font(.subheadline)
        versionLabel.text = L("Version %@", AppInfo.version)
        codenameLabel.font = Theme.font(.subheadline, .semibold)
        codenameLabel.text = "„\(AppInfo.codename)“"
        codenameLabel.adjustsFontSizeToFitWidth = true
        codenameLabel.minimumScaleFactor = 0.7
        let badges = HStack([profile, offline, Spacer()], spacing: 8)
        let texts = VStack([nameLabel, versionLabel, codenameLabel, badges], spacing: 2)
        mascot.setContentHuggingPriority(.required, for: .horizontal)
        mascot.setContentCompressionResistancePriority(.required, for: .horizontal)
        let row = HStack([icon, texts, mascot], spacing: 14)
        card.layer.cornerRadius = 20
        card.clipsToBounds = true
        card.addSubview(particles)
        card.addSubview(row)
        row.pin(to: card, insets: UIEdgeInsets(top: 16, left: 16, bottom: 16, right: 16))

        addSubview(card)
        card.translatesAutoresizingMaskIntoConstraints = false
        let fill = card.widthAnchor.constraint(equalTo: widthAnchor)
        fill.priority = .defaultHigh
        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: centerXAnchor),
            card.widthAnchor.constraint(lessThanOrEqualToConstant: 320),
            card.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor),
            fill,
            card.topAnchor.constraint(equalTo: topAnchor),
            card.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func tapped() { onTap?() }

    func update(_ settings: AppSettings) {
        if gestureRecognizers?.isEmpty ?? true {
            addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
        }
        let season = settings.seasonalDecor ? Season.current() : nil
        icon.setSeason(settings.seasonalLogo ? season : nil)
        particles.set(settings.seasonalParticles ? season : nil)
        mascot.mascot = season?.mascot
        mascot.isHidden = season == nil
        mascot.invalidateIntrinsicContentSize()
        let accent = settings.accent
        gradient.colors = [accent.withAlphaComponent(0.22).cgColor, accent.withAlphaComponent(0.06).cgColor]
        gradient.borderColor = accent.withAlphaComponent(0.25).cgColor
        nameLabel.textColor = Theme.label
        versionLabel.textColor = Theme.secondaryLabel
        codenameLabel.textColor = Theme.tint
        profile.set(settings.routingProfile.label, icon: settings.routingProfile.symbol)
        profile.setColor(Theme.tint)
        offline.setColor(Theme.tint)
        offline.isHidden = !(settings.fullyOffline || settings.offlineMapsOnly)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        gradient.frame = card.bounds
        particles.frame = card.bounds
    }
}

/** „Über LumoGo“: Logo, Version, wer die App macht. */
final class AboutViewController: FormViewController {
    private let model: AppModel
    private var settings: AppSettings { model.settings }

    init(model: AppModel) {
        self.model = model
        super.init(title: L("Über LumoGo"))
    }

    required init?(coder: NSCoder) { fatalError() }

    override func makeSections() -> [FormSection] {
        let header = FormRow.custom(id: "about-header", bare: true, make: { AboutHeaderView() }, update: { [weak self] view in
            guard let self = self else { return }
            (view as? AboutHeaderView)?.update(self.settings)
        })
        return [
            FormSection(id: "head", [header]),
            FormSection(id: "thanks", [
                FormRow.plain(L("Danke, dass du LumoGo verwendest – das hilft mir sehr!"), id: "thanks", icon: FormIcon("heart.fill", SysColor.pink)),
                FormRow.plain(L("LumoGo ist ein privates Hobbyprojekt von Jannes Lars Horst – kostenlos, ohne Werbung und ohne Konto. Im Mittelpunkt steht eine Navi-App, die Spaß macht und einfach funktioniert."), id: "about"),
            ]),
            FormSection(id: "team", header: L("Team"),
                        footer: L("Der Code entsteht im Gespräch mit Claude, einer KI von Anthropic: Jannes wünscht sich Funktionen, testet und gibt die Richtung vor, Claude schreibt den Code."), [
                FormRow.plain(L("Design & Tests"), id: "design", value: "Jannes Lars Horst", icon: FormIcon("paintbrush.pointed.fill", SysColor.orange)),
                FormRow.plain(L("Programmierung"), id: "code", value: "Claude (Anthropic)", icon: FormIcon("chevron.left.forwardslash.chevron.right", SysColor.indigo)),
            ]),
            FormSection(id: "data", header: L("Daten"), footer: L("Kartendaten © OpenStreetMap-Mitwirkende · Kacheln: OpenFreeMap · Routing: OSRM · Meiden: © openrouteservice.org by HeiGIT, Valhalla (FOSSGIS) · Suche: Photon, Nominatim, Overpass · Wetter: Open-Meteo · Verkehr: Autobahn GmbH des Bundes"), []),
        ]
    }
}

/** Kopf von „Über LumoGo“: großes Logo, Name, Version, Codename, dahinter Flocken & Co. */
final class AboutHeaderView: UIView {
    private let icon = AppIconBadgeView(size: 110)
    private let particles = SeasonalEffectView(compact: true)
    private let nameLabel = UILabel()
    private let versionLabel = UILabel()
    private let codenameLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        addSubview(particles)
        nameLabel.text = "LumoGo"
        nameLabel.font = Theme.font(.largeTitle, .bold)
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
        versionLabel.text = L("Version %@", build.isEmpty ? AppInfo.version : "\(AppInfo.version) (\(build))")
        versionLabel.font = Theme.font(.subheadline)
        codenameLabel.text = "„\(AppInfo.codename)“"
        codenameLabel.font = Theme.font(.headline)
        let stack = VStack([icon, nameLabel, versionLabel, codenameLabel], spacing: 8, alignment: .center)
        stack.setCustomSpacing(12, after: icon)
        addSubview(stack)
        stack.pin(to: self, insets: UIEdgeInsets(top: 20, left: 16, bottom: 16, right: 16))
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(_ settings: AppSettings) {
        let season = settings.seasonalDecor ? Season.current() : nil
        icon.setSeason(settings.seasonalLogo ? season : nil)
        particles.set(settings.seasonalParticles ? season : nil)
        nameLabel.textColor = Theme.label
        versionLabel.textColor = Theme.secondaryLabel
        codenameLabel.textColor = Theme.tint
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        particles.frame = bounds
    }
}
