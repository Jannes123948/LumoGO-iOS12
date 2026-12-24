import UIKit

/** Falschfahrer-Warnung: groß und rot, solange die Richtung nicht stimmt. */
final class WrongWayBannerView: UIView {
    init() {
        super.init(frame: .zero)
        backgroundColor = UIColor(red: 0.8, green: 0.05, blue: 0.05, alpha: 1)
        layer.cornerRadius = 18
        layer.borderWidth = 2
        layer.borderColor = UIColor.white.cgColor
        let icon = makeIcon("minus.circle.fill", size: 34, weight: .bold, color: .white)
        icon.setContentHuggingPriority(.required, for: .horizontal)
        icon.setContentCompressionResistancePriority(.required, for: .horizontal)
        let title = makeLabel(L("Falsche Fahrtrichtung!"), font: Theme.system(21, .heavy), color: .white)
        let detail = makeLabel(L("Vorsichtig anhalten, Warnblinker an"), font: Theme.system(15, .semibold), color: .white)
        for label in [title, detail] {
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.7
        }
        let row = HStack([icon, VStack([title, detail], spacing: 1)], spacing: 12)
        addSubview(row)
        row.pin(to: self, insets: UIEdgeInsets(top: 12, left: 16, bottom: 12, right: 16))
        isAccessibilityElement = true
        accessibilityLabel = L("Falsche Fahrtrichtung!")
    }

    required init?(coder: NSCoder) { fatalError() }
}

/** Kurz vor dem Ziel: Parkplätze in Laufweite. */
final class ParkingOfferBannerView: CardView {
    private let icon = makeIcon("parkingsign.circle.fill", size: 20)
    private let titleLabel = makeLabel(L("Parken am Ziel"), font: Theme.font(.headline))
    private let noButton = FilledButton(L("Nein"), style: .bordered, font: Theme.font(.subheadline, .semibold))
    private let rows = VStack([], spacing: 8)
    private var shown: AppModel.ParkingOffer?
    private var names: [UILabel] = []
    private var details: [UILabel] = []
    var onAccept: ((ParkingSpot) -> Void)?
    var onDecline: (() -> Void)?

    init() {
        super.init(cornerRadius: 18, shadowRadius: 4)
        icon.setContentHuggingPriority(.required, for: .horizontal)
        noButton.onTap = { [weak self] in self?.onDecline?() }
        noButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        let header = HStack([icon, titleLabel, Spacer(minLength: 4), noButton], spacing: 8)
        let stack = VStack([header, rows], spacing: 8)
        content.addSubview(stack)
        stack.pin(to: content, insets: UIEdgeInsets(top: 10, left: 12, bottom: 10, right: 12))
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(_ offer: AppModel.ParkingOffer) {
        if offer != shown {
            shown = offer
            rows.arrangedSubviews.forEach { $0.removeFromSuperview() }
            names = []
            details = []
            for spot in offer.spots.prefix(2) {
                let name = makeLabel(spot.name, font: Theme.system(15, .bold))
                let detail = makeLabel(spot.detail, font: Theme.font(.caption1))
                for label in [name, detail] {
                    label.adjustsFontSizeToFitWidth = true
                    label.minimumScaleFactor = 0.75
                }
                names.append(name)
                details.append(detail)
                let texts = VStack([name, detail], spacing: 1)
                texts.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
                let button = FilledButton(L("Hinfahren"), font: Theme.font(.subheadline, .semibold)) { [weak self] in self?.onAccept?(spot) }
                button.setContentCompressionResistancePriority(.required, for: .horizontal)
                button.setContentHuggingPriority(.required, for: .horizontal)
                rows.addArrangedSubview(HStack([texts, button], spacing: 10))
            }
        }
        icon.tintColor = Theme.tint
        titleLabel.textColor = Theme.label
        names.forEach { $0.textColor = Theme.label }
        details.forEach { $0.textColor = Theme.secondaryLabel }
    }
}
