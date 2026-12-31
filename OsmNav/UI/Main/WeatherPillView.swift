import UIKit

/**
 * Wetter-Pille unter der Navigationsleiste (wie der Mini-Player bei Musik): Wetter jetzt, dazu die nächste
 * Info — Regen auf der Strecke bzw. Wetter am Ziel, sonst in einer Stunde. Der Wetter-Knopf blendet sie ein
 * und aus; Tippen öffnet das große Wetter-Blatt.
 */
final class WeatherPillView: CardView {
    var onOpen: (() -> Void)?

    private let badge = WeatherBadgeView(size: 38)
    private let titleLabel = makeLabel(font: Theme.font(.subheadline, .semibold))
    private let detailLabel = makeLabel(font: Theme.font(.caption1))

    init() {
        super.init(cornerRadius: 26, shadowRadius: 6)
        capsule = true
        // So breit wie die Suchleiste (begrenzt durch den Rand der Zeile).
        let width = widthAnchor.constraint(equalToConstant: 4000)
        width.priority = .defaultHigh
        width.isActive = true
        for label in [titleLabel, detailLabel] {
            label.lineBreakMode = .byTruncatingTail
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            label.setContentHuggingPriority(.defaultLow, for: .horizontal)
        }
        let texts = VStack([titleLabel, detailLabel], spacing: 0, alignment: .fill)
        let row = HStack([badge, texts], spacing: 10)
        content.addSubview(row)
        row.pin(to: content, insets: UIEdgeInsets(top: 5, left: 8, bottom: 5, right: 16))
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
        isAccessibilityElement = true
        accessibilityTraits = .button
        showLoading()
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func tapped() { onOpen?() }

    func showLoading() {
        badge.set(code: 3)
        titleLabel.text = L("Wetter wird geladen …")
        detailLabel.text = L("Tippen für Details")
        refreshColors()
    }

    func showError() {
        titleLabel.text = L("Wetter nicht verfügbar")
        detailLabel.text = L("Tippen für Details")
        refreshColors()
    }

    /** [route] = Wetter entlang der Strecke (falls vorhanden). */
    func update(now: RouteWeatherPoint, inOneHour: RouteWeatherPoint?, route: RouteWeather?, navigating: Bool) {
        badge.set(code: now.weatherCode)
        titleLabel.text = "\(Int(now.temperature.rounded()))° · \(WeatherCode.text(now.weatherCode))"
        var detail: String?
        if let wet = route?.firstWet, wet.alongMeters > 500 {
            detail = L("Regen ab %@ (km %lld)", Fmt.time(wet.time), Int((wet.alongMeters / 1000).rounded()))
        } else if let destination = route?.destination, route?.points.count ?? 0 > 1 {
            detail = L("Am Ziel %lld° · %@", Int(destination.temperature.rounded()), WeatherCode.text(destination.weatherCode))
        } else if let next = inOneHour {
            detail = L("In 1 Std. %lld° · %@", Int(next.temperature.rounded()), WeatherCode.text(next.weatherCode))
        }
        detailLabel.text = detail
        detailLabel.isHidden = detail == nil
        accessibilityLabel = [titleLabel.text, detail].compactMap { $0 }.joined(separator: ", ")
        refreshColors()
    }

    private func refreshColors() {
        titleLabel.textColor = Theme.label
        detailLabel.textColor = Theme.secondaryLabel
    }
}

/** Wetter in der Navi-Leiste (Neues Widget-Design): Symbol, darunter die Temperatur; Tippen öffnet das Wetter-Blatt. */
final class BarWeatherView: UIControl {
    static let width: CGFloat = 42

    private let icon = UIImageView()
    private let label = makeLabel(font: Theme.font(.subheadline, .bold))

    init() {
        super.init(frame: .zero)
        icon.contentMode = .center
        icon.size(height: 26)
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.7
        let stack = VStack([icon, label], spacing: 2)
        // Der ganze Bereich ist der Knopf.
        stack.isUserInteractionEnabled = false
        addSubview(stack)
        stack.pin(to: self)
        size(width: Self.width)
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError() }

    /** nil = noch kein Wetter geladen: blasse Wolke und „–“. */
    func update(_ now: RouteWeatherPoint?, color: UIColor) {
        icon.image = Icon.image(WeatherCode.symbol(now?.weatherCode ?? 3), size: 23, weight: .semibold)
        icon.tintColor = color
        icon.alpha = now == nil ? 0.5 : 1
        label.textColor = color
        label.text = now.map { "\(Int($0.temperature.rounded()))°" } ?? "–"
        accessibilityLabel = now.map { "\(L("Wetter")), \(Int($0.temperature.rounded()))°, \(WeatherCode.text($0.weatherCode))" } ?? L("Wetter")
    }
}
