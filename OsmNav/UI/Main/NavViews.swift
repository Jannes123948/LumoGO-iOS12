import UIKit

/** Eingefärbte Fläche der Navigationsleisten (`glassPanel(tint:)`). */
class HudPanel: CardView {
    init(cornerRadius: CGFloat = 18) {
        super.init(cornerRadius: cornerRadius, shadowRadius: 6)
    }

    required init?(coder: NSCoder) { fatalError() }

    func applyHud(_ settings: AppSettings) {
        fillColor = settings.hudBackground.withAlphaComponent(CGFloat(settings.hudOpacity))
    }
}

/** Manöverpfeil (SF-Symbol bzw. Material-Icon, gedreht/gespiegelt). */
final class ManeuverIconView: UIImageView {
    private var current: ManeuverIconResolver.Icon?
    private var currentSize: CGFloat = 0
    private var sizeConstraints: [NSLayoutConstraint] = []

    func set(_ icon: ManeuverIconResolver.Icon, size: CGFloat) {
        contentMode = .center
        if icon != current || size != currentSize {
            current = icon
            if let angle = icon.roundaboutAngle {
                // Eigenes Kreisverkehr-Symbol (Vorlage → nimmt die tintColor an).
                image = RoundaboutGlyph.image(angle: angle, exit: icon.roundaboutExit, side: size * 1.25)
                self.transform = .identity
            } else {
                image = Icon.image(icon.symbolName, size: size, weight: .bold)
                var transform = CGAffineTransform(rotationAngle: CGFloat(icon.rotationDegrees * .pi / 180))
                if icon.mirrored { transform = transform.scaledBy(x: -1, y: 1) }
                self.transform = transform
            }
        }
        if size != currentSize {
            currentSize = size
            NSLayoutConstraint.deactivate(sizeConstraints)
            translatesAutoresizingMaskIntoConstraints = false
            sizeConstraints = [widthAnchor.constraint(equalToConstant: size * 1.25), heightAnchor.constraint(equalToConstant: size * 1.25)]
            NSLayoutConstraint.activate(sizeConstraints)
        }
    }
}

/**
 * Kreisverkehr-Symbol wie ein Verkehrszeichen-Piktogramm: blasser Ring, Einfahrt von unten, der zu
 * fahrende Bogen (gegen den Uhrzeigersinn, Rechtsverkehr) kräftig bis zur Ausfahrt mit Pfeilspitze,
 * Nummer der Ausfahrt in der Mitte.
 */
enum RoundaboutGlyph {
    /** Punkt auf dem Kreis um `center` mit Radius `r`, Winkel im Uhrzeigersinn ab oben. */
    private static func point(_ center: CGPoint, _ r: CGFloat, _ degrees: Double) -> CGPoint {
        let a = degrees * .pi / 180
        return CGPoint(x: center.x + r * CGFloat(sin(a)), y: center.y - r * CGFloat(cos(a)))
    }

    /** Zeichnet in `rect`; Ring mit `ringColor`, Bogen/Pfeil/Nummer mit `color`. */
    static func draw(in rect: CGRect, angle: Double, exit: Int?, color: UIColor, ringColor: UIColor, context cg: CGContext) {
        let s = min(rect.width, rect.height)
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = s * 0.24
        let outer = s * 0.43
        let exitAngle = min(max(angle, -170), 150)

        cg.saveGState()
        cg.setStrokeColor(ringColor.cgColor)
        cg.setLineWidth(s * 0.07)
        cg.strokeEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))

        let route = CGMutablePath()
        route.move(to: point(c, s * 0.5, 180))
        route.addLine(to: point(c, r, 180))
        let steps = max(Int((180 - exitAngle) / 6), 1)
        for i in 1...steps {
            route.addLine(to: point(c, r, 180 - (180 - exitAngle) * Double(i) / Double(steps)))
        }
        let tip = point(c, outer, exitAngle)
        let neck = point(c, outer - s * 0.1, exitAngle)
        route.addLine(to: neck)
        cg.setStrokeColor(color.cgColor)
        cg.setLineWidth(s * 0.1)
        cg.setLineCap(.round)
        cg.setLineJoin(.round)
        cg.addPath(route)
        cg.strokePath()

        let a = exitAngle * .pi / 180
        let dx = CGFloat(sin(a)), dy = CGFloat(-cos(a))
        let nx = -dy, ny = dx
        let half = s * 0.12, back = s * 0.02
        let head = CGMutablePath()
        head.move(to: tip)
        head.addLine(to: CGPoint(x: neck.x + nx * half - dx * back, y: neck.y + ny * half - dy * back))
        head.addLine(to: CGPoint(x: neck.x - nx * half - dx * back, y: neck.y - ny * half - dy * back))
        head.closeSubpath()
        cg.setFillColor(color.cgColor)
        cg.addPath(head)
        cg.fillPath()
        cg.restoreGState()

        if let exit {
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            let font = Theme.system(r * 1.05, .heavy, rounded: true)
            let text = "\(exit)" as NSString
            text.draw(in: CGRect(x: c.x - r, y: c.y - font.lineHeight / 2, width: 2 * r, height: font.lineHeight),
                      withAttributes: [.font: font, .foregroundColor: color, .paragraphStyle: paragraph])
        }
    }

    /** Als Vorlagenbild (Farbe kommt von `tintColor`). */
    static func image(angle: Double, exit: Int?, side: CGFloat) -> UIImage {
        let size = CGSize(width: side, height: side)
        let image = UIGraphicsImageRenderer(size: size).image { context in
            draw(in: CGRect(origin: .zero, size: size), angle: angle, exit: exit, color: .black,
                 ringColor: UIColor.black.withAlphaComponent(0.35), context: context.cgContext)
        }
        return image.withRenderingMode(.alwaysTemplate)
    }
}

/** Fahrstreifen-Pfeile; mit [highlight] als Kästchen je Spur (Kreuzungsansicht). */
final class LaneStripView: UIView {
    private let stack = UIStackView()
    private var signature = ""

    override init(frame: CGRect) {
        super.init(frame: frame)
        stack.alignment = .center
        addSubview(stack)
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    func set(lanes: [OsrmLane], size: CGFloat, highlight: UIColor?, color: UIColor) {
        let key = lanes.map { "\($0.indications)\($0.valid)" }.joined() + "\(size)\(highlight != nil)"
        if key != signature {
            signature = key
            stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
            stack.spacing = highlight == nil ? 6 : 4
            for lane in lanes {
                let indication = lane.indications.first.flatMap { $0 == "none" ? nil : $0 } ?? "straight"
                let icon = ManeuverIconView()
                icon.set(ManeuverIconResolver.resolve(type: "turn", modifier: indication), size: size)
                icon.alpha = lane.valid ? 1 : 0.3
                if highlight != nil {
                    let box = UIView()
                    box.layer.cornerRadius = 8
                    box.tag = lane.valid ? 1 : 0
                    box.addSubview(icon)
                    icon.translatesAutoresizingMaskIntoConstraints = false
                    NSLayoutConstraint.activate([
                        icon.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 2),
                        icon.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -2),
                        icon.topAnchor.constraint(equalTo: box.topAnchor),
                        icon.bottomAnchor.constraint(equalTo: box.bottomAnchor),
                    ])
                    stack.addArrangedSubview(box)
                } else {
                    stack.addArrangedSubview(icon)
                }
            }
        }
        for view in stack.arrangedSubviews {
            if let highlight = highlight {
                view.backgroundColor = highlight.withAlphaComponent(view.tag == 1 ? 0.22 : 0.06)
                view.subviews.first?.tintColor = color
            } else {
                view.tintColor = color
            }
        }
    }
}

/** Balken der Kreuzungsansicht: füllt sich bis zum Manöver. */
final class JunctionProgressBar: UIView {
    private let track = UIView()
    private let fill = UIView()
    private var progress: Double = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(track)
        addSubview(fill)
        track.layer.cornerRadius = 3
        fill.layer.cornerRadius = 3
        size(height: 6)
    }

    required init?(coder: NSCoder) { fatalError() }

    func set(progress: Double, color: UIColor) {
        track.backgroundColor = color.withAlphaComponent(0.22)
        fill.backgroundColor = color
        guard progress != self.progress else { return }
        self.progress = progress
        UIView.animate(withDuration: 0.9, delay: 0, options: [.curveLinear, .beginFromCurrentState], animations: { self.layoutFill() })
    }

    private func layoutFill() {
        fill.frame = CGRect(x: 0, y: 0, width: max(6, bounds.width * CGFloat(progress)), height: bounds.height)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        track.frame = bounds
        layoutFill()
    }
}

/** Navigations-HUD oben: Manöverpfeil, Distanz, Anweisung, Fahrstreifen. */
final class NavHudPanel: HudPanel {
    private let maneuver = ManeuverIconView()
    private let distanceLabel = UILabel()
    private let instructionLabel = UILabel()
    private let lanes = LaneStripView()
    private let junctionBar = JunctionProgressBar()

    init() {
        super.init(cornerRadius: 18)
        instructionLabel.numberOfLines = 3
        let texts = VStack([distanceLabel, instructionLabel], spacing: 2)
        let top = HStack([maneuver, texts], spacing: 14)
        let stack = VStack([top, lanes, junctionBar], spacing: 8)
        content.addSubview(stack)
        stack.pin(to: content, insets: UIEdgeInsets(top: 16, left: 16, bottom: 16, right: 16))
    }

    required init?(coder: NSCoder) { fatalError() }

    /** [narrow]: schmale Spalte im Querformat — wenig Höhe, deshalb höchstens zwei Zeilen Anweisung. */
    func update(_ model: AppModel, _ settings: AppSettings, narrow: Bool = false) {
        applyHud(settings)
        let text = settings.hudText
        let large = settings.largeHud
        instructionLabel.numberOfLines = narrow ? 2 : 3
        instructionLabel.adjustsFontSizeToFitWidth = narrow
        instructionLabel.minimumScaleFactor = narrow ? 0.7 : 0
        maneuver.set(model.hud.icon, size: large ? 58 : 44)
        maneuver.tintColor = text
        distanceLabel.text = model.hud.distanceText
        distanceLabel.font = Theme.system(large ? (narrow ? 34 : 40) : 30, .bold)
        distanceLabel.textColor = text
        instructionLabel.text = model.hud.instruction
        instructionLabel.font = Theme.system(large ? 22 : 17, .medium)
        instructionLabel.textColor = text
        if let junction = model.junction {
            lanes.isHidden = junction.lanes.isEmpty
            lanes.set(lanes: junction.lanes, size: large ? 40 : 34, highlight: text, color: text)
            junctionBar.isHidden = false
            junctionBar.set(progress: junction.progress, color: text)
        } else {
            junctionBar.isHidden = true
            lanes.isHidden = model.hud.lanes.isEmpty
            lanes.set(lanes: model.hud.lanes, size: 22, highlight: nil, color: text)
        }
    }
}

/** Untere Leiste während der Navigation: Ankunftszeit, Restdistanz/-zeit, Beenden. */
final class NavBottomBar: HudPanel {
    private let etaLabel = UILabel()
    private let summaryLabel = UILabel()
    private let searchButton = UIButton(type: .system)
    private let shareButton = UIButton(type: .system)
    private let endButton = UIButton(type: .custom)
    private weak var model: AppModel?
    /** Neues Widget-Design: Musikzeile über der Ankunft, Wetter links daneben. */
    var onMusic: (() -> Void)?
    var onWeather: (() -> Void)?
    private let musicRow = BarMusicView()
    private let weatherView = BarWeatherView()
    private let endTitle = " " + L("Beenden")
    private let endInsets = UIEdgeInsets(top: 10, left: 14, bottom: 10, right: 14)
    /** Wenig Breite (Navi-Spalte im Querformat): „Beenden“ nur als ✕, Texte einzeilig. */
    private var compact = false
    private lazy var compactEndSize = [endButton.widthAnchor.constraint(equalToConstant: 42),
                                       endButton.heightAnchor.constraint(equalToConstant: 42)]

    init(model: AppModel) {
        self.model = model
        super.init(cornerRadius: 18)
        for (button, icon, label) in [(searchButton, "magnifyingglass", L("Auf der Route suchen")), (shareButton, "square.and.arrow.up", L("Ankunftszeit teilen"))] {
            button.setImage(Icon.image(icon, size: 17, weight: .semibold), for: .normal)
            button.size(width: 42, height: 42)
            button.layer.cornerRadius = 21
            button.accessibilityLabel = label
        }
        searchButton.addTarget(self, action: #selector(searchTapped), for: .touchUpInside)
        shareButton.addTarget(self, action: #selector(shareTapped), for: .touchUpInside)
        endButton.setTitle(endTitle, for: .normal)
        endButton.accessibilityLabel = L("Beenden")
        endButton.setImage(Icon.image("xmark", size: 15, weight: .bold), for: .normal)
        endButton.tintColor = .white
        endButton.setTitleColor(.white, for: .normal)
        endButton.titleLabel?.font = Theme.font(.headline)
        endButton.backgroundColor = Theme.red
        endButton.contentEdgeInsets = endInsets
        endButton.addTarget(self, action: #selector(endTapped), for: .touchUpInside)
        endButton.setContentHuggingPriority(.required, for: .horizontal)
        endButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        for label in [etaLabel, summaryLabel] {
            label.numberOfLines = 2
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.6
        }
        let texts = VStack([etaLabel, summaryLabel], spacing: 2)
        let row = HStack([weatherView, texts, Spacer(), searchButton, shareButton, endButton], spacing: 8)
        musicRow.isHidden = true
        musicRow.onOpen = { [weak self] in self?.onMusic?() }
        weatherView.isHidden = true
        weatherView.addTarget(self, action: #selector(weatherTapped), for: .touchUpInside)
        let rows = VStack([musicRow, row], spacing: 10)
        content.addSubview(rows)
        rows.pin(to: content, insets: UIEdgeInsets(top: 16, left: 16, bottom: 16, right: 16))
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        fitEndButton()
        super.layoutSubviews()
        endButton.layer.cornerRadius = endButton.bounds.height / 2
    }

    /** Passt das längste Wort („Ankunft“) nicht mehr neben die Knöpfe, „Beenden“ auf das ✕ kürzen —
     *  sonst würde mitten im Wort umbrochen oder abgeschnitten. */
    private func fitEndButton() {
        guard bounds.width > 0, let etaFont = etaLabel.font, let endFont = endButton.titleLabel?.font else { return }
        func width(_ text: String, _ font: UIFont) -> CGFloat {
            (text as NSString).size(withAttributes: [.font: font]).width.rounded(.up)
        }
        let word = (etaLabel.text ?? "").split(separator: " ").map { width(String($0), etaFont) }.max() ?? 0
        let end = width(endTitle, endFont) + (endButton.image(for: .normal)?.size.width ?? 15) + endInsets.left + endInsets.right
        // Ränder 2 × 16, zwei runde Knöpfe je 42, vier Abstände je 8.
        let weather: CGFloat = weatherView.isHidden ? 0 : BarWeatherView.width + 8
        let needsCompact = word + end + weather + 2 * 16 + 2 * 42 + 4 * 8 > bounds.width
        guard needsCompact != compact else { return }
        compact = needsCompact
        endButton.setTitle(compact ? nil : endTitle, for: .normal)
        endButton.contentEdgeInsets = compact ? .zero : endInsets
        if compact { NSLayoutConstraint.activate(compactEndSize) } else { NSLayoutConstraint.deactivate(compactEndSize) }
        for label in [etaLabel, summaryLabel] { label.numberOfLines = compact ? 1 : 2 }
    }

    func update(_ model: AppModel, _ settings: AppSettings) {
        applyHud(settings)
        setNeedsLayout()
        let text = settings.hudText
        etaLabel.text = L("Ankunft %@", model.hud.etaText)
        etaLabel.font = settings.largeHud ? Theme.font(.title2, .bold) : Theme.font(.title3, .bold)
        etaLabel.textColor = text
        summaryLabel.text = model.hud.summaryText
        summaryLabel.font = settings.largeHud ? Theme.font(.headline) : Theme.font(.subheadline)
        summaryLabel.textColor = text
        for button in [searchButton, shareButton] {
            button.tintColor = text
            button.backgroundColor = text.withAlphaComponent(0.18)
        }
    }

    /** Neues Widget-Design: Wetter-Symbol und Musikzeile (nil = es läuft nichts, die Leiste bleibt flach). */
    func updateWidgets(weather: RouteWeatherPoint?, showWeather: Bool, music: MusicNowPlaying?, settings: AppSettings) {
        if weatherView.isHidden == showWeather { weatherView.isHidden = !showWeather }
        if showWeather { weatherView.update(weather, color: settings.hudText) }
        if let music = music { musicRow.update(music, color: settings.hudText) }
        if musicRow.isHidden != (music == nil) { musicRow.isHidden = music == nil }
        setNeedsLayout()
    }

    /** Neues Design: Griff oben, Hochwischen/Antippen öffnet das Aktionsfeld. */
    var onExpand: ((Bool?) -> Void)?
    private let grip = UIView()
    private var gripSetUp = false
    private var gripGestures: [UIGestureRecognizer] = []

    func setGrip(_ visible: Bool, color: UIColor) {
        if !gripSetUp {
            gripSetUp = true
            grip.layer.cornerRadius = 2.5
            grip.isUserInteractionEnabled = false
            addSubview(grip)
            grip.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                grip.topAnchor.constraint(equalTo: topAnchor, constant: 6),
                grip.centerXAnchor.constraint(equalTo: centerXAnchor),
                grip.widthAnchor.constraint(equalToConstant: 40),
                grip.heightAnchor.constraint(equalToConstant: 5),
            ])
            let up = UISwipeGestureRecognizer(target: self, action: #selector(swipedUp))
            up.direction = .up
            addGestureRecognizer(up)
            let down = UISwipeGestureRecognizer(target: self, action: #selector(swipedDown))
            down.direction = .down
            addGestureRecognizer(down)
            let tap = UITapGestureRecognizer(target: self, action: #selector(gripTapped(_:)))
            addGestureRecognizer(tap)
            gripGestures = [up, down, tap]
        }
        grip.isHidden = !visible
        grip.backgroundColor = color.withAlphaComponent(0.45)
        for recognizer in gripGestures { recognizer.isEnabled = visible }
    }

    @objc private func swipedUp() { onExpand?(true) }
    @objc private func swipedDown() { onExpand?(false) }
    @objc private func gripTapped(_ tap: UITapGestureRecognizer) {
        // Nur der obere Rand (Griff) schaltet um — die Knöpfe der Leiste bleiben normal bedienbar.
        if tap.location(in: self).y < 24 { onExpand?(nil) }
    }

    @objc private func weatherTapped() { onWeather?() }
    @objc private func searchTapped() { model?.openAlongRoute() }
    @objc private func shareTapped() { model?.shareEta() }
    @objc private func endTapped() { model?.endNavigationByUser() }
}

/** Hinweis, wenn sich die geteilte Ankunftszeit um mehr als 5 Minuten verschoben hat. */
final class EtaShiftBanner: HudPanel {
    private let icon = UIImageView(image: Icon.image("clock.badge.exclamationmark", size: 15, weight: .semibold))
    private let label = UILabel()
    private let shareButton = UIButton(type: .system)
    private let closeButton = UIButton(type: .system)
    private weak var model: AppModel?

    init(model: AppModel) {
        self.model = model
        super.init(cornerRadius: 14)
        label.font = Theme.font(.subheadline, .semibold)
        label.numberOfLines = 2
        shareButton.setTitle(L("Neu teilen"), for: .normal)
        shareButton.titleLabel?.font = Theme.font(.subheadline, .bold)
        shareButton.addTarget(self, action: #selector(shareTapped), for: .touchUpInside)
        closeButton.setImage(Icon.image("xmark", size: 12, weight: .bold), for: .normal)
        closeButton.accessibilityLabel = L("Hinweis schließen")
        closeButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
        closeButton.size(width: 28, height: 28)
        icon.setContentHuggingPriority(.required, for: .horizontal)
        shareButton.setContentHuggingPriority(.required, for: .horizontal)
        let row = HStack([icon, label, Spacer(minLength: 4), shareButton, closeButton], spacing: 10)
        content.addSubview(row)
        row.pin(to: content, insets: UIEdgeInsets(top: 10, left: 14, bottom: 10, right: 14))
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(newEta: String, settings: AppSettings) {
        applyHud(settings)
        let text = settings.hudText
        label.text = L("Ankunft jetzt %@", newEta)
        for view in [icon, shareButton, closeButton] as [UIView] { view.tintColor = text }
        label.textColor = text
        shareButton.setTitleColor(text, for: .normal)
    }

    @objc private func shareTapped() { model?.shareEta() }
    @objc private func closeTapped() { model?.dismissEtaShift() }
}

/** Verkehrszeichen: rot umrandetes Limit bzw. „Ende aller Streckenverbote“ bei unbegrenzt. */
final class SpeedLimitSignView: UIView {
    private var limit: SpeedLimit?
    private var ringHex: UInt32 = ColorKeys.defaultSpeedSign
    let side: CGFloat

    init(size: CGFloat = 60) {
        side = size
        super.init(frame: .zero)
        backgroundColor = .clear
        self.size(width: size, height: size)
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.3
        layer.shadowRadius = 1.5
        layer.shadowOffset = CGSize(width: 0, height: 1)
        isAccessibilityElement = true
    }

    required init?(coder: NSCoder) { fatalError() }

    func set(_ limit: SpeedLimit, ringHex: UInt32) {
        guard limit != self.limit || ringHex != self.ringHex else { return }
        self.limit = limit
        self.ringHex = ringHex
        accessibilityLabel = limit.kmhValue.map { L("Tempolimit %lld", $0) } ?? L("Kein Tempolimit")
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let limit = limit, let cg = UIGraphicsGetCurrentContext() else { return }
        let size = bounds.width
        let circle = bounds.insetBy(dx: 0.5, dy: 0.5)
        UIColor.white.setFill()
        cg.fillEllipse(in: circle)
        switch limit {
        case .kmh(let value):
            let ring = size * 0.12
            UIColor(hex: ringHex).setStroke()
            cg.setLineWidth(ring)
            cg.strokeEllipse(in: bounds.insetBy(dx: ring / 2, dy: ring / 2))
            let font = Theme.system(size * (value >= 100 ? 0.34 : 0.4), .bold, rounded: true)
            let text = NSAttributedString(string: "\(value)", attributes: [.font: font, .foregroundColor: UIColor.black])
            let measured = text.size()
            text.draw(at: CGPoint(x: (size - measured.width) / 2, y: (size - measured.height) / 2))
        case .unlimited:
            UIColor.gray.withAlphaComponent(0.6).setStroke()
            cg.setLineWidth(1.5)
            cg.strokeEllipse(in: bounds.insetBy(dx: 0.75, dy: 0.75))
            cg.saveGState()
            cg.addEllipse(in: circle)
            cg.clip()
            cg.translateBy(x: size / 2, y: size / 2)
            cg.rotate(by: -.pi / 4)
            UIColor.black.withAlphaComponent(0.75).setFill()
            for i in -2..<3 {
                let y = CGFloat(i) * size * 0.08
                cg.fill(CGRect(x: -size * 0.45, y: y - 1.1, width: size * 0.9, height: 2.2))
            }
            cg.restoreGState()
        }
    }
}

/** Tempolimit-Schild + aktuelle Geschwindigkeit. */
final class SpeedIndicatorView: PassThroughView {
    private let sign = SpeedLimitSignView()
    private let speedBox = UIView()
    private let speedBlur = BlurView(shadowRadius: 3)
    private let speedLabel = UILabel()
    private let unitLabel = UILabel()
    private let stack: UIStackView

    override init(frame: CGRect) {
        stack = UIStackView()
        super.init(frame: frame)
        speedBox.size(width: 60, height: 54)
        speedBox.layer.cornerRadius = 14
        speedBox.layer.shadowColor = UIColor.black.cgColor
        speedBox.layer.shadowOpacity = 0.22
        speedBox.layer.shadowRadius = 1.5
        speedBox.layer.shadowOffset = CGSize(width: 0, height: 2)
        speedBlur.cornerRadius = 14
        speedBox.addSubview(speedBlur)
        speedBlur.pin(to: speedBox)
        speedLabel.font = Theme.system(24, .bold, rounded: true, monospaced: true)
        unitLabel.font = Theme.system(11, .semibold)
        unitLabel.text = "km/h"
        let texts = VStack([speedLabel, unitLabel], spacing: -2, alignment: .center)
        speedBox.addSubview(texts)
        texts.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([texts.centerXAnchor.constraint(equalTo: speedBox.centerXAnchor),
                                     texts.centerYAnchor.constraint(equalTo: speedBox.centerYAnchor)])
        stack.axis = .vertical
        stack.spacing = 8
        stack.alignment = .center
        stack.addArrangedSubview(sign)
        stack.addArrangedSubview(speedBox)
        addSubview(stack)
        stack.pin(to: self)
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(_ model: AppModel, _ settings: AppSettings) {
        if settings.showSpeedLimit, let limit = model.speedLimit {
            sign.set(limit, ringHex: settings.speedSignHex)
            sign.setVisible(true)
        } else {
            sign.setVisible(false)
        }
        if settings.showCurrentSpeed, let kmh = model.speedKmh {
            speedBox.isHidden = false
            speedLabel.text = "\(kmh)"
            let speeding = model.isSpeeding
            let color = speeding ? UIColor(hex: HexColor.contrastText(on: settings.speedingHex)) : Theme.label
            speedLabel.textColor = color
            unitLabel.textColor = color
            speedBlur.isHidden = speeding
            speedBox.backgroundColor = speeding ? UIColor(hex: settings.speedingHex) : .clear
        } else {
            speedBox.isHidden = true
        }
    }

    var hasContent: Bool { !sign.isHidden || !speedBox.isHidden }

    /** Schild und Tempo nebeneinander (Querformat: wenig Höhe). */
    var sideBySide = false {
        didSet { if oldValue != sideBySide { stack.axis = sideBySide ? .horizontal : .vertical } }
    }

    /** Tempolimit-Schild angetippt (OpenStreetMap: Tempolimit korrigieren). */
    var onSignTap: (() -> Void)? {
        didSet {
            if signTap == nil {
                let tap = UITapGestureRecognizer(target: self, action: #selector(signTapped))
                sign.addGestureRecognizer(tap)
                signTap = tap
            }
        }
    }
    private var signTap: UITapGestureRecognizer?

    @objc private func signTapped() { onSignTap?() }
}

/** Name der aktuellen Straße (wie bei Google Maps). */
final class RoadNamePill: UIView {
    private let label = UILabel()
    private let background = UIView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(background)
        background.pin(to: self)
        label.lineBreakMode = .byTruncatingTail
        label.textAlignment = .center
        addSubview(label)
        label.pin(to: self, insets: UIEdgeInsets(top: 8, left: 16, bottom: 8, right: 16))
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.22
        layer.shadowRadius = 2
        layer.shadowOffset = CGSize(width: 0, height: 2)
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(name: String, settings: AppSettings) {
        label.text = name
        label.font = Theme.system(settings.largeHud ? 20 : 17, .semibold)
        label.textColor = settings.hudText
        background.backgroundColor = settings.hudBackground.withAlphaComponent(CGFloat(settings.hudOpacity))
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        background.layer.cornerRadius = bounds.height / 2
    }
}

/** Gefahrenstelle voraus: Warnschild-Look (gelb, rot umrandetes Symbol) mit Entfernung. */
final class HazardPillView: UIView {
    private let iconBox = UIView()
    private let icon = UIImageView()
    private let titleLabel = UILabel()
    private let distanceLabel = UILabel()
    private let detailLabel = UILabel()
    private var symbol = ""

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(red: 1, green: 0.8, blue: 0.1, alpha: 1)
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.25
        layer.shadowRadius = 1.5
        layer.shadowOffset = CGSize(width: 0, height: 1)
        iconBox.backgroundColor = .white
        iconBox.layer.cornerRadius = 15
        iconBox.layer.borderWidth = 3
        iconBox.layer.borderColor = UIColor(red: 0.8, green: 0.05, blue: 0.05, alpha: 1).cgColor
        iconBox.size(width: 30, height: 30)
        iconBox.addSubview(icon)
        icon.contentMode = .center
        icon.tintColor = .black
        icon.pin(to: iconBox)
        titleLabel.textColor = .black
        distanceLabel.textColor = .black
        detailLabel.textColor = UIColor(red: 0.6, green: 0.05, blue: 0.05, alpha: 1)
        let row = HStack([iconBox, titleLabel, detailLabel, distanceLabel], spacing: 8)
        addSubview(row)
        row.pin(to: self, insets: UIEdgeInsets(top: 5, left: 6, bottom: 5, right: 14))
        isAccessibilityElement = true
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(_ hazard: HazardAhead, settings: AppSettings) {
        let large = settings.largeHud
        if hazard.kind.symbol != symbol {
            symbol = hazard.kind.symbol
            icon.image = Icon.image(symbol, size: large ? 17 : 15, weight: .bold)
        }
        titleLabel.text = hazard.kind.label
        titleLabel.font = Theme.system(large ? 18 : 16, .bold)
        distanceLabel.text = hazard.distanceText
        distanceLabel.font = Theme.system(large ? 18 : 16, .semibold, monospaced: true)
        detailLabel.text = hazard.detail
        detailLabel.isHidden = hazard.detail == nil
        detailLabel.font = Theme.system(large ? 16 : 14, .bold)
        accessibilityLabel = [hazard.kind.label, hazard.detail, hazard.distanceText].compactMap { $0 }.joined(separator: " ")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = bounds.height / 2
    }
}

/** Autobahn-Leiste: die nächsten Ausfahrten und Rastanlagen mit Entfernung. */
final class MotorwayBarView: HudPanel {
    private let stack = UIStackView()
    static let signBlue = UIColor(red: 0.0, green: 0.31, blue: 0.62, alpha: 1)

    init() {
        super.init(cornerRadius: 16)
        stack.axis = .vertical
        stack.spacing = 6
        content.addSubview(stack)
        stack.pin(to: content, insets: UIEdgeInsets(top: 9, left: 12, bottom: 9, right: 12))
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(_ items: [MotorwayAheadItem], settings: AppSettings) {
        applyHud(settings)
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for item in items { stack.addArrangedSubview(row(item, settings)) }
    }

    private func row(_ item: MotorwayAheadItem, _ settings: AppSettings) -> UIView {
        let large = settings.largeHud
        let text = settings.hudText
        let symbol = UIImageView(image: Icon.image(item.poi.symbol, size: large ? 15 : 13, weight: .bold))
        symbol.tintColor = .white
        symbol.contentMode = .center
        symbol.backgroundColor = Self.signBlue
        symbol.layer.cornerRadius = 5
        symbol.clipsToBounds = true
        symbol.size(width: 24, height: 24)
        var views: [UIView] = [symbol]
        if let ref = item.poi.ref {
            let refLabel = makeLabel(ref, font: Theme.system(large ? 15 : 13, .bold, rounded: true), color: .white)
            let box = refLabel.padded(UIEdgeInsets(top: 2, left: 5, bottom: 2, right: 5))
            box.backgroundColor = Self.signBlue
            box.layer.cornerRadius = 4
            box.layer.borderColor = UIColor.white.cgColor
            box.layer.borderWidth = 1
            box.setContentHuggingPriority(.required, for: .horizontal)
            views.append(box)
        }
        let title = makeLabel(item.poi.title, font: Theme.system(large ? 18 : 15, item.poi.isOurExit ? .bold : .semibold), color: text)
        var texts: [UIView] = [title]
        if item.poi.isOurExit {
            let hint = makeLabel(L("Deine Ausfahrt").uppercased(), font: Theme.system(11, .heavy), color: text.withAlphaComponent(0.85))
            texts.append(hint)
        }
        let textStack = VStack(texts, spacing: 0, alignment: .leading)
        textStack.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let distance = makeLabel(item.distanceText, font: Theme.system(large ? 18 : 15, .bold, monospaced: true), color: text)
        distance.setContentHuggingPriority(.required, for: .horizontal)
        distance.setContentCompressionResistancePriority(.required, for: .horizontal)
        views += [textStack, Spacer(minLength: 6), distance]
        let line = HStack(views, spacing: 8)
        if item.poi.isOurExit {
            let wrapper = line.padded(UIEdgeInsets(top: 3, left: 6, bottom: 3, right: 6))
            wrapper.backgroundColor = text.withAlphaComponent(0.16)
            wrapper.layer.cornerRadius = 8
            return wrapper
        }
        return line
    }
}

/** Wetter-Symbol auf blauem Kästchen. */
final class WeatherBadgeView: UIView {
    private let icon = UIImageView()
    private let gradient = CAGradientLayer()

    init(size: CGFloat = 40) {
        super.init(frame: .zero)
        gradient.colors = [UIColor(red: 0.36, green: 0.55, blue: 0.80, alpha: 1).cgColor, UIColor(red: 0.22, green: 0.38, blue: 0.62, alpha: 1).cgColor]
        gradient.cornerRadius = size * 0.24
        layer.addSublayer(gradient)
        icon.contentMode = .center
        icon.tintColor = .white
        addSubview(icon)
        icon.pin(to: self)
        self.size(width: size, height: size)
        tag = Int(size)
    }

    required init?(coder: NSCoder) { fatalError() }

    func set(code: Int) {
        let size = CGFloat(tag) * 0.5
        let name = WeatherCode.symbol(code)
        if #available(iOS 15.0, *) {
            let config = UIImage.SymbolConfiguration(pointSize: size).applying(UIImage.SymbolConfiguration.preferringMulticolor())
            if let image = UIImage(systemName: name, withConfiguration: config) {
                icon.image = image
                return
            }
        }
        icon.image = Icon.image(name, size: size)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        gradient.frame = bounds
    }
}

/**
 * Spritpreis wie an der Preistafel: dunkles Schild, Sorte klein darüber, „1,73“ in gelben
 * Leuchtziffern und die dritte Nachkommastelle hochgestellt. Ohne „Preistafel“: grüner Text.
 */
final class FuelPriceView: UIView {
    private static let ledYellow = UIColor(red: 1.0, green: 0.78, blue: 0.0, alpha: 1)

    init(type: FuelType, price: Double?) {
        super.init(frame: .zero)
        let plainText: String = price.map { "\(type.label) " + FormatUtils.decimal($0, digits: 3) + " €" } ?? L("%@ geschlossen", type.label)
        isAccessibilityElement = true
        accessibilityLabel = plainText
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        let asSign = UserDefaults.standard.object(forKey: "fuel_price_sign") as? Bool ?? true
        guard asSign else {
            let label = makeLabel(plainText, font: Theme.font(.caption1, .semibold), color: price != nil ? Theme.green : Theme.secondaryLabel)
            addSubview(label)
            label.pin(to: self)
            return
        }
        let gradient = CAGradientLayer()
        gradient.colors = [UIColor(white: 0.16, alpha: 1).cgColor, UIColor(white: 0.06, alpha: 1).cgColor]
        gradient.cornerRadius = 6
        gradient.borderColor = UIColor(white: 0.45, alpha: 1).cgColor
        gradient.borderWidth = 1
        layer.addSublayer(gradient)
        self.gradient = gradient
        let typeLabel = makeLabel(type.label.uppercased(), font: Theme.system(8, .heavy), color: UIColor.white.withAlphaComponent(0.85))
        typeLabel.adjustsFontSizeToFitWidth = true
        typeLabel.minimumScaleFactor = 0.7
        var rows: [UIView] = [typeLabel]
        if let price = price {
            let text = FormatUtils.decimal(price, digits: 3)
            let main = makeLabel(String(text.dropLast()), font: Theme.system(20, .bold, rounded: true, monospaced: true), color: Self.ledYellow)
            let tenth = makeLabel(String(text.suffix(1)), font: Theme.system(11, .bold, rounded: true, monospaced: true), color: Self.ledYellow)
            for label in [main, tenth] {
                label.layer.shadowColor = Self.ledYellow.cgColor
                label.layer.shadowOpacity = 0.55
                label.layer.shadowRadius = 1.5
                label.layer.shadowOffset = .zero
            }
            let tenthBox = UIView()
            tenthBox.addSubview(tenth)
            tenth.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                tenth.topAnchor.constraint(equalTo: tenthBox.topAnchor, constant: 4),
                tenth.leadingAnchor.constraint(equalTo: tenthBox.leadingAnchor),
                tenth.trailingAnchor.constraint(equalTo: tenthBox.trailingAnchor),
                tenth.bottomAnchor.constraint(lessThanOrEqualTo: tenthBox.bottomAnchor),
            ])
            rows.append(HStack([main, tenthBox], spacing: 1, alignment: .fill))
        } else {
            let closed = makeLabel(L("geschlossen"), font: Theme.system(10, .semibold), color: UIColor.white.withAlphaComponent(0.5))
            closed.size(height: 24)
            rows.append(closed)
        }
        let stack = VStack(rows, spacing: 1, alignment: .center)
        addSubview(stack)
        stack.pin(to: self, insets: UIEdgeInsets(top: 4, left: 7, bottom: 4, right: 7))
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(greaterThanOrEqualToConstant: 78).isActive = true
    }

    private var gradient: CAGradientLayer?

    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        gradient?.frame = bounds
    }
}

/**
 * Links über dem Tempo: auf der Autobahn je Rastanlage eine Bank, sonst eine Zapfsäule für die nächste
 * Tankstelle — nur das kleine Schild und darunter die Entfernung, ohne Hintergrund-Balken (Nutzerwunsch).
 * Das Nächste steht unten am Tempo, im Querformat links.
 */
final class RestStopSignsView: PassThroughView {
    private let stack = UIStackView()
    private var signature = ""
    /** Freie Höhe über dem Tempo (setzt MainViewController); passt nicht alles, entfallen die fernsten. */
    var availableHeight: CGFloat = .greatestFiniteMagnitude {
        didSet { if oldValue != availableHeight { applyLimit() } }
    }
    /** Nebeneinander (Querformat: wenig Höhe). */
    var horizontal = false {
        didSet {
            guard oldValue != horizontal else { return }
            stack.axis = horizontal ? .horizontal : .vertical
            signature = ""
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        stack.axis = .vertical
        stack.spacing = 8
        stack.alignment = .center
        addSubview(stack)
        stack.pin(to: self)
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(_ stops: [RestStopAhead], settings: AppSettings) {
        let key = stops.map { "\($0.id)|\($0.distanceText)" }.joined(separator: ";") + "|\(settings.largeHud)|\(Theme.isDark)"
        guard key != signature else { return }
        signature = key
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let ordered: [RestStopAhead] = horizontal ? stops : stops.reversed()
        for stop in ordered { stack.addArrangedSubview(sign(stop, large: settings.largeHud)) }
        applyLimit()
    }

    private func applyLimit() {
        // Vom Nächsten aus zählen: übereinander steht es unten, nebeneinander links.
        let signs: [UIView] = horizontal ? stack.arrangedSubviews : stack.arrangedSubviews.reversed()
        var used: CGFloat = 0
        for (index, sign) in signs.enumerated() {
            let height = sign.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize).height
            if horizontal { used = height } else { used += height + (index > 0 ? stack.spacing : 0) }
            let hide = used > availableHeight
            if sign.isHidden != hide { sign.isHidden = hide }
        }
    }

    private func sign(_ stop: RestStopAhead, large: Bool) -> UIView {
        let side: CGFloat = large ? 38 : 34
        let image: UIImage
        switch stop.kind {
        case .rest: image = BenchIcon.image(size: side * 0.66)
        case .fuel: image = Icon.image("fuelpump.fill", size: side * 0.5, weight: .bold)
        }
        let icon = UIImageView(image: image)
        icon.tintColor = .white
        icon.contentMode = .center
        icon.backgroundColor = MotorwayBarView.signBlue
        icon.layer.cornerRadius = 8
        icon.layer.shadowColor = UIColor.black.cgColor
        icon.layer.shadowOpacity = 0.3
        icon.layer.shadowRadius = 2
        icon.layer.shadowOffset = CGSize(width: 0, height: 1)
        icon.size(width: side, height: side)
        // Heller bzw. dunkler Rand statt Hintergrund, damit die Zahl auf der Karte lesbar bleibt.
        let distance = makeLabel(stop.distanceText, font: Theme.system(large ? 15 : 13, .heavy, monospaced: true), color: Theme.label)
        distance.layer.shadowColor = (Theme.isDark ? UIColor.black : UIColor.white).cgColor
        distance.layer.shadowOpacity = 1
        distance.layer.shadowRadius = 1.5
        distance.layer.shadowOffset = .zero
        distance.setContentCompressionResistancePriority(.required, for: .horizontal)
        let column = VStack([icon, distance], spacing: 2, alignment: .center)
        column.widthAnchor.constraint(greaterThanOrEqualToConstant: horizontal ? 44 : 60).isActive = true
        column.isAccessibilityElement = true
        column.accessibilityLabel = "\(stop.title), \(stop.distanceText)"
        return column
    }
}
