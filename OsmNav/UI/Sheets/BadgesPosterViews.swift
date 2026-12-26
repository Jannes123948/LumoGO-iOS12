import UIKit

/** Reise-Abzeichen: verdiente bunt, offene grau mit Fortschritt. */
final class BadgesViewController: FormViewController {
    private var earned: [String: Date] = [:]
    private var stats = BadgeStats(trips: [], stories: 0)

    init() { super.init(title: L("Reise-Abzeichen")) }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        BadgeStore.evaluate()
        earned = BadgeStore.earned()
        stats = BadgeStore.stats()
        super.viewDidLoad()
    }

    override func makeSections() -> [FormSection] {
        let rows = Badge.all.map { badge -> FormRow in
            let date = earned[badge.id], progress = badge.progress(stats)
            return FormRow.custom(id: "badge:\(badge.id)|\(Theme.isDark)", make: {
                let icon = SymbolBadgeView(size: 48)
                icon.set(badge.symbol, hex: date == nil ? 0x9E9E9E : badge.colorHex)
                icon.alpha = date == nil ? 0.55 : 1
                if date != nil {
                    icon.layer.borderWidth = 2.5
                    icon.layer.borderColor = SysColor.yellow.cgColor
                }
                var texts: [UIView] = [
                    makeLabel(badge.title, font: Theme.font(.subheadline, .bold), color: Theme.label, lines: 0),
                    makeLabel(badge.detail, font: Theme.font(.caption1), color: Theme.secondaryLabel, lines: 0),
                ]
                if let date = date {
                    texts.append(makeLabel(Fmt.numericDate(date), font: Theme.font(.caption1), color: Theme.tint))
                } else {
                    texts.append(makeProgressBar(progress))
                }
                return HStack([icon, VStack(texts, spacing: 3)], spacing: 14).padded(UIEdgeInsets(top: 4, left: 0, bottom: 4, right: 0))
            })
        }
        return [FormSection(id: "badges", footer: L("Grundlage ist dein Fahrtenbuch. Bundesländer, Länder und Pausen zählen ab Version 0.20.0. Verdiente Abzeichen bleiben, auch wenn du Fahrten löschst."), rows)]
    }
}

func makeProgressBar(_ value: Double) -> UIProgressView {
    let bar = UIProgressView(progressViewStyle: .default)
    bar.progress = Float(min(max(value, 0), 1))
    bar.progressTintColor = Theme.tint
    bar.trackTintColor = Theme.fill
    return bar
}

/** Poster ansehen, Titel und Farbe wählen, als Bild teilen. */
final class PosterViewController: FormViewController {
    private let trip: Trip
    private var posterTitle: String
    private var theme = 0
    private var points: [LatLon] = []

    init(trip: Trip) {
        self.trip = trip
        posterTitle = YearReview.short(trip.destinationName)
        super.init(title: L("Reise-Poster"))
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        guard trip.hasTrack == true else { return }
        let id = trip.id
        Job.run {
            let track = TripTrackStore.load(tripId: id)
            let step = max(1, track.count / 700)
            let points = track.enumerated().filter { $0.offset % step == 0 || $0.offset == track.count - 1 }.map { $0.element.point }
            DispatchQueue.main.async { [weak self] in
                self?.points = points
                self?.reload()
            }
        }
    }

    private func image() -> UIImage { PosterImage.render(trip, title: posterTitle, points: points, colors: PosterImage.themes[theme]) }

    override func makeSections() -> [FormSection] {
        let selected = theme
        return [
            FormSection(id: "image", [FormRow.custom(id: "poster", bare: true, make: {
                let view = UIImageView()
                view.contentMode = .scaleAspectFit
                view.translatesAutoresizingMaskIntoConstraints = false
                let ratio = view.heightAnchor.constraint(equalTo: view.widthAnchor, multiplier: PosterImage.size.height / PosterImage.size.width)
                ratio.priority = UILayoutPriority(999)
                ratio.isActive = true
                return view
            }, update: { [weak self] view in (view as? UIImageView)?.image = self?.image() })]),
            FormSection(id: "options", footer: L("Das Bild zeigt den Umriss deiner Strecke mit Start und Ziel. Der Titel lässt sich ändern, falls die Adresse nicht darauf stehen soll."), [
                FormRow.textField(L("Titel"), id: "title", text: Bind(get: { [weak self] in self?.posterTitle ?? "" }, set: { [weak self] in
                    self?.posterTitle = $0
                    self?.reload()
                })),
                FormRow.custom(id: "themes", make: { [weak self] in
                    HStack(PosterImage.themes.enumerated().map { index, colors in
                        let button = ActionButton(nil)
                        button.backgroundColor = UIColor(hex: colors[0])
                        button.size(width: 36, height: 36)
                        button.layer.cornerRadius = 18
                        button.accessibilityLabel = L("Farbe %lld", index + 1)
                        button.onTap = {
                            self?.theme = index
                            self?.reload()
                        }
                        return button
                    } + [Spacer()], spacing: 14)
                }, update: { view in
                    for (index, button) in ((view as? UIStackView)?.arrangedSubviews ?? []).enumerated() where button is ActionButton {
                        button.layer.borderWidth = index == selected ? 3 : 0
                        button.layer.borderColor = Theme.label.cgColor
                    }
                }),
                FormRow.button(L("Als Bild teilen")) { [weak self] in
                    guard let self = self else { return }
                    self.share([self.image()])
                }.labelIcon("square.and.arrow.up"),
            ]),
        ]
    }
}

/** Zeichnet das Reise-Poster (auf dem Bildschirm und zum Teilen dasselbe Bild). */
enum PosterImage {
    static let themes: [[UInt32]] = [[0x0B2A6B, 0x6A35C9], [0xD84315, 0xF9A825], [0x00695C, 0x43A047], [0x263238, 0x546E7A], [0xAD1457, 0xF06292]]
    static let size = CGSize(width: 340, height: 460)

    static func render(_ trip: Trip, title: String, points: [LatLon], colors: [UInt32]) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 24).addClip()
            let cg = colors.map { UIColor(hex: $0).cgColor } as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cg, locations: nil) {
                context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
            }
            // Langer Titel: kleiner, damit er in eine Zeile passt.
            let full = title.size(withAttributes: [.font: Theme.system(34, .heavy, rounded: true)]).width
            let titleSize = max(18, min(34, 34 * 296 / max(full, 1)))
            text(title, Theme.system(titleSize, .heavy, rounded: true), x: 22, y: 22, width: 296, height: 44)
            text(Fmt.date(trip.timestamp), Theme.system(15), alpha: 0.85, x: 22, y: 66, width: 296, height: 20)
            drawRoute(points, in: CGRect(x: 36, y: 108, width: 268, height: 182))

            var facts = [("\(Fmt.number(Int(((trip.drivenMeters ?? trip.distanceMeters) / 1000).rounded()))) km", L("gefahren")),
                         (FormatUtils.formatDuration(trip.durationSeconds), L("unterwegs"))]
            if let breaks = trip.breaks, breaks > 0 { facts.append(("\(breaks)", breaks == 1 ? L("Pause gemacht") : L("Pausen"))) }
            if let stories = trip.stories, stories > 0 { facts.append(("\(stories)", stories == 1 ? L("Geschichte") : L("Geschichten"))) }
            let width = 296 / CGFloat(facts.count)
            for (index, fact) in facts.enumerated() {
                let x = 22 + CGFloat(index) * width
                text(fact.0, Theme.system(facts.count > 3 ? 16 : 19, .bold, rounded: true), x: x, y: 312, width: width - 4, height: 26)
                text(fact.1, Theme.system(facts.count > 3 ? 10 : 12), alpha: 0.85, x: x, y: 338, width: width - 4, height: 16)
            }
            if let ids = trip.regions, !ids.isEmpty {
                text(ids.map { Region(id: $0).name }.joined(separator: " · "), Theme.system(13, .semibold), x: 22, y: 368, width: 296, height: 50, wraps: true)
            }
            text("LumoGo", Theme.system(12, .bold), alpha: 0.7, x: 22, y: 426, width: 296, height: 18, alignment: .right)
        }
    }

    /** Umriss der gefahrenen Strecke, eingepasst und maßstabsgerecht. */
    private static func drawRoute(_ points: [LatLon], in rect: CGRect) {
        guard points.count >= 2 else {
            let icon = Icon.image("road.lanes", size: 90, weight: .bold, color: UIColor.white.withAlphaComponent(0.5))
            icon.draw(at: CGPoint(x: rect.midX - icon.size.width / 2, y: rect.midY - icon.size.height / 2))
            return
        }
        let mean = points.map(\.latitude).reduce(0, +) / Double(points.count)
        let scale = cos(mean * .pi / 180)
        let xs = points.map { $0.longitude * scale }, ys = points.map { -$0.latitude }
        guard let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max() else { return }
        let factor = min(rect.width / CGFloat(max(maxX - minX, 1e-6)), rect.height / CGFloat(max(maxY - minY, 1e-6)))
        let path = UIBezierPath()
        for i in points.indices {
            let p = CGPoint(x: rect.midX + CGFloat(xs[i] - (minX + maxX) / 2) * factor, y: rect.midY + CGFloat(ys[i] - (minY + maxY) / 2) * factor)
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.lineWidth = 5
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        UIColor.white.setStroke()
        path.stroke()
    }

    private static func text(_ string: String, _ font: UIFont, alpha: CGFloat = 1, x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat,
                             wraps: Bool = false, alignment: NSTextAlignment = .left) {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = wraps ? .byWordWrapping : .byTruncatingTail
        style.alignment = alignment
        NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: UIColor.white.withAlphaComponent(alpha), .paragraphStyle: style])
            .draw(in: CGRect(x: x, y: y, width: width, height: height))
    }
}
