import UIKit

/** Note als Ring. */
final class ScoreRingView: UIView {
    private let score: Int

    init(score: Int, size side: CGFloat = 58) {
        self.score = score
        super.init(frame: .zero)
        backgroundColor = .clear
        isOpaque = false
        size(width: side, height: side)
        let label = makeLabel("\(score)", font: Theme.system(side * 0.36, .bold, monospaced: true), color: Theme.label)
        label.textAlignment = .center
        addSubview(label)
        label.pin(to: self)
        isAccessibilityElement = true
        accessibilityLabel = L("Fahrstil: %lld von 100", score)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ rect: CGRect) {
        let width = bounds.width * 0.11, radius = (bounds.width - width) / 2, center = CGPoint(x: bounds.midX, y: bounds.midY)
        func ring(_ end: Double, _ color: UIColor) {
            let path = UIBezierPath(arcCenter: center, radius: radius, startAngle: -.pi / 2, endAngle: -.pi / 2 + CGFloat(end) * 2 * .pi, clockwise: true)
            path.lineWidth = width
            path.lineCapStyle = .round
            color.setStroke()
            path.stroke()
        }
        ring(1, Theme.secondaryLabel.withAlphaComponent(0.2))
        if score > 0 { ring(Double(score) / 100, UIColor(hex: DrivingStyle.colorHex(score))) }
    }
}

extension DrivingStyle {
    /** Abschnitt in den Fahrtdetails. */
    func formSection() -> FormSection {
        var rows: [FormRow] = []
        if let score = score {
            rows.append(FormRow.custom(id: "score|\(Theme.isDark)", make: {
                HStack([ScoreRingView(score: score), makeLabel(DrivingStyle.label(score), font: Theme.font(.title3, .semibold), color: Theme.label), Spacer()], spacing: 14)
                    .padded(UIEdgeInsets(top: 4, left: 0, bottom: 4, right: 0))
            }))
        } else {
            rows.append(FormRow.plain(L("Für eine Note war die Fahrt zu kurz (ab 3 km)."), id: "short").with { $0.titleColor = Theme.secondaryLabel })
        }
        for kind in DriveEvent.Kind.allCases {
            rows.append(FormRow.plain(kind.label, id: "event:\(kind.rawValue)", value: "\(count(kind))×", icon: FormIcon(kind.symbol, UIColor(hex: kind.colorHex))))
        }
        return FormSection(id: "style", header: L("Fahrstil"),
                           footer: L("Aus dem GPS geschätzt: Bremsen ab 3, Beschleunigen ab 2,5 und Kurven ab 3,5 m/s². Bleibt auf dem iPhone."), rows)
    }
}

/** Die letzten acht Wochen. */
final class DrivingStyleWeeksViewController: FormViewController {
    private let weeks: [DrivingStyle.Week]

    init(trips: [Trip]) {
        weeks = DrivingStyle.weeks(trips.compactMap { trip in trip.style.map { (date: trip.timestamp, style: $0) } })
        super.init(title: L("Fahrstil"))
    }

    required init?(coder: NSCoder) { fatalError() }

    override func makeSections() -> [FormSection] {
        guard !weeks.isEmpty else {
            return [FormSection(id: "empty", [FormRow.plain(L("Noch keine Auswertung. Sie entsteht bei neuen Fahrten mit Navigation und Profil Auto."), id: "empty")
                .with { $0.titleColor = Theme.secondaryLabel }])]
        }
        let formatter = DateFormatter()
        formatter.locale = AppLanguage.locale
        formatter.setLocalizedDateFormatFromTemplate("ddMM")
        let weeks = self.weeks
        return [
            FormSection(id: "chart", footer: L("Note je Woche, 100 = ganz ruhig gefahren."), [FormRow.custom(id: "chart", make: {
                let chart = BarChartView()
                chart.size(height: 160)
                chart.valueFormatter = { "\(Int($0.rounded()))" }
                chart.bars = weeks.map { BarChartView.Bar(label: formatter.string(from: $0.start), value: Double($0.score), highlighted: true) }
                return chart
            }, update: { ($0 as? BarChartView)?.color = Theme.tint })]),
            FormSection(id: "weeks", weeks.reversed().map { week in
                FormRow.plain(L("Woche ab %@", formatter.string(from: week.start)), id: "week:\(week.start.timeIntervalSince1970)",
                              subtitle: "\(L("%@ · %lld Ereignisse", FormatUtils.formatDistance(week.kilometers * 1000), week.events)) · \(DrivingStyle.label(week.score))")
                    .trailingView(key: "\(week.score)|\(Theme.isDark)") { ScoreRingView(score: week.score, size: 42) }
            }),
        ]
    }
}
