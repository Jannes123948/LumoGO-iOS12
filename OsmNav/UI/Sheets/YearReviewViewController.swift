import UIKit

/** Jahresrückblick aus dem Fahrtenbuch mit teilbarem Bild. */
final class YearReviewViewController: FormViewController {
    private let trips: [Trip]
    private let years: [Int]
    private var year: Int
    private var rendered: (year: Int, image: UIImage)?

    init(trips: [Trip]) {
        self.trips = trips
        years = YearReview.years(trips)
        year = years.first ?? Calendar.current.component(.year, from: Date())
        super.init(title: L("Jahresrückblick"))
    }

    required init?(coder: NSCoder) { fatalError() }

    private func image() -> UIImage? {
        if let rendered = rendered, rendered.year == year { return rendered.image }
        guard let review = YearReview(trips, year: year) else { return nil }
        let image = YearReviewImage.render(review)
        rendered = (year, image)
        return image
    }

    override func makeSections() -> [FormSection] {
        var sections: [FormSection] = []
        if years.count > 1 {
            sections.append(FormSection(id: "year", [
                FormRow.picker(L("Jahr"), options: years.map { ("\($0)", $0) },
                               selection: Bind(get: { [weak self] in self?.year ?? 0 }, set: { [weak self] in
                                   self?.year = $0
                                   self?.reload()
                               })),
            ]))
        }
        guard let image = image() else {
            sections.append(FormSection(id: "none", [FormRow.plain(L("Für dieses Jahr gibt es keine Fahrten."), id: "none")]))
            return sections
        }
        sections.append(FormSection(id: "image", [FormRow.custom(id: "image:\(year)", bare: true, make: {
            let view = UIImageView(image: image)
            view.contentMode = .scaleAspectFit
            view.translatesAutoresizingMaskIntoConstraints = false
            let ratio = view.heightAnchor.constraint(equalTo: view.widthAnchor, multiplier: image.size.height / image.size.width)
            ratio.priority = UILayoutPriority(999)
            ratio.isActive = true
            return view
        })]))
        sections.append(FormSection(id: "share", footer: L("Grundlage ist dein Fahrtenbuch auf diesem iPhone. Auf dem Bild stehen die Namen deines häufigsten Ziels und der längsten Fahrt."), [
            FormRow.button(L("Als Bild teilen")) { [weak self] in self?.share([image]) }.labelIcon("square.and.arrow.up"),
        ]))
        return sections
    }
}

/** Zeichnet die Karte des Jahresrückblicks (auf dem Bildschirm und zum Teilen dasselbe Bild). */
enum YearReviewImage {
    static func render(_ review: YearReview) -> UIImage {
        var lines = [("road.lanes", L("Längste Fahrt"),
                      "\(YearReview.short(review.longest.destinationName)) · \(FormatUtils.formatDistance(YearReview.length(review.longest)))")]
        if let favorite = review.favorite { lines.append(("heart.fill", L("Lieblingsziel"), "\(favorite.name) · \(favorite.count)×")) }
        lines.append(("calendar", L("Meiste Kilometer im"), review.busiestMonth))

        let size = CGSize(width: 360, height: 222 + CGFloat(lines.count) * 54)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let rect = CGRect(origin: .zero, size: size)
            UIBezierPath(roundedRect: rect, cornerRadius: 24).addClip()
            let colors = [UIColor(hex: 0x0B2A6B).cgColor, UIColor(hex: 0x6A35C9).cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: nil) {
                context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
            }
            text(L("Mein Jahr mit LumoGo"), Theme.system(17, .semibold), alpha: 0.85, x: 24, y: 22, width: 312, height: 22)
            text("\(review.year)", Theme.system(54, .heavy), x: 24, y: 42, width: 312, height: 66)
            text("\(Fmt.number(Int((review.meters / 1000).rounded()))) km", Theme.system(40, .bold), x: 24, y: 118, width: 312, height: 50)
            text(L("%lld Fahrten · %@ unterwegs", review.trips, FormatUtils.formatDuration(review.seconds)), Theme.system(15, .regular),
                 alpha: 0.85, x: 24, y: 168, width: 312, height: 20)
            for (index, line) in lines.enumerated() {
                let y = 206 + CGFloat(index) * 54
                let icon = Icon.image(line.0, size: 22, weight: .semibold, color: .white)
                icon.draw(at: CGPoint(x: 24 + (30 - icon.size.width) / 2, y: y + (40 - icon.size.height) / 2))
                text(line.1, Theme.system(12, .regular), alpha: 0.8, x: 66, y: y + 1, width: 270, height: 16)
                text(line.2, Theme.system(17, .semibold), x: 66, y: y + 17, width: 270, height: 22)
            }
        }
    }

    private static func text(_ string: String, _ font: UIFont, alpha: CGFloat = 1, x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat) {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: UIColor.white.withAlphaComponent(alpha), .paragraphStyle: style])
            .draw(in: CGRect(x: x, y: y, width: width, height: height))
    }
}
