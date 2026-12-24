import UIKit

/** Fläche + Linie über x (Ersatz für Swift Charts `AreaMark`/`LineMark`). */
final class AreaLineChartView: UIView {
    var points: [(x: Double, y: Double)] = [] { didSet { setNeedsDisplay() } }
    var color: UIColor = Theme.tint { didSet { setNeedsDisplay() } }
    /** Untergrenze der y-Achse (nil = kleinster Wert − 5 %). */
    var yMin: Double?
    var yMax: Double?
    /** Rote Abschnitte (z.B. Tempo über dem Limit): Index-Bereiche in [points]. */
    var highlight: ((Int) -> Bool)?
    var highlightColor: UIColor = Theme.red
    /** Kleine graue Punkte (z.B. Tempolimit), gleiche Achsen. */
    var dots: [(x: Double, y: Double)] = [] { didSet { setNeedsDisplay() } }
    var showsYAxis = false
    var yAxisFormatter: (Double) -> String = { "\(Int($0.rounded()))" }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        contentMode = .redraw
        isOpaque = false
    }

    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ rect: CGRect) {
        guard points.count > 1, let cg = UIGraphicsGetCurrentContext() else { return }
        let xs = points.map(\.x), ys = points.map(\.y)
        let minX = xs.min()!, maxX = xs.max()!
        let rawMin = ys.min()!, rawMax = ys.max()!
        let span = max(rawMax - rawMin, 1)
        let lo = yMin ?? (rawMin - span * 0.05)
        let hi = yMax ?? (rawMax + span * 0.05)
        let axisWidth: CGFloat = showsYAxis ? 34 : 0
        let plot = CGRect(x: axisWidth, y: 2, width: bounds.width - axisWidth, height: bounds.height - 4)
        func pos(_ p: (x: Double, y: Double)) -> CGPoint {
            let fx = maxX > minX ? (p.x - minX) / (maxX - minX) : 0
            let fy = hi > lo ? (p.y - lo) / (hi - lo) : 0.5
            return CGPoint(x: plot.minX + CGFloat(fx) * plot.width, y: plot.maxY - CGFloat(min(max(fy, 0), 1)) * plot.height)
        }
        if showsYAxis {
            let font = Theme.system(9, .medium, monospaced: true)
            for value in [lo, (lo + hi) / 2, hi] {
                let y = pos((minX, value)).y
                cg.setStrokeColor(Theme.separator.cgColor)
                cg.setLineWidth(0.5)
                cg.move(to: CGPoint(x: plot.minX, y: y))
                cg.addLine(to: CGPoint(x: plot.maxX, y: y))
                cg.strokePath()
                let text = NSAttributedString(string: yAxisFormatter(value), attributes: [.font: font, .foregroundColor: Theme.secondaryLabel])
                let size = text.size()
                text.draw(at: CGPoint(x: axisWidth - size.width - 4, y: min(max(y - size.height / 2, 0), bounds.height - size.height)))
            }
        }
        let area = UIBezierPath()
        area.move(to: CGPoint(x: pos(points[0]).x, y: plot.maxY))
        for p in points { area.addLine(to: pos(p)) }
        area.addLine(to: CGPoint(x: pos(points[points.count - 1]).x, y: plot.maxY))
        area.close()
        color.withAlphaComponent(0.3).setFill()
        area.fill()

        let line = UIBezierPath()
        line.move(to: pos(points[0]))
        for p in points.dropFirst() { line.addLine(to: pos(p)) }
        line.lineWidth = 2
        line.lineJoinStyle = .round
        color.setStroke()
        line.stroke()

        if let highlight = highlight {
            highlightColor.setStroke()
            for index in 1..<points.count where highlight(index) {
                let segment = UIBezierPath()
                segment.move(to: pos(points[index - 1]))
                segment.addLine(to: pos(points[index]))
                segment.lineWidth = 2.5
                segment.lineCapStyle = .round
                segment.stroke()
            }
        }
        Theme.secondaryLabel.setFill()
        for dot in dots {
            let p = pos(dot)
            UIBezierPath(ovalIn: CGRect(x: p.x - 1, y: p.y - 1, width: 2, height: 2)).fill()
        }
    }
}

/** Säulen mit Beschriftung darunter (Ersatz für `BarMark`). */
final class BarChartView: UIView {
    struct Bar {
        let label: String
        let value: Double
        var highlighted = false
    }

    var bars: [Bar] = [] { didSet { setNeedsDisplay() } }
    var color: UIColor = Theme.tint { didSet { setNeedsDisplay() } }
    var valueFormatter: ((Double) -> String)?
    /** Nur jede n-te Beschriftung zeigen (viele Säulen). */
    var labelEvery = 1

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        contentMode = .redraw
        isOpaque = false
    }

    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ rect: CGRect) {
        guard !bars.isEmpty else { return }
        let labelFont = Theme.system(10, .medium)
        let valueFont = Theme.system(9, .semibold, monospaced: true)
        let labelHeight: CGFloat = 14
        let valueHeight: CGFloat = valueFormatter == nil ? 0 : 12
        let plotHeight = bounds.height - labelHeight - valueHeight - 2
        let maxValue = max(bars.map(\.value).max() ?? 1, 0.0001)
        let slot = bounds.width / CGFloat(bars.count)
        let barWidth = max(min(slot * 0.62, 28), 2)

        // Grundlinie
        Theme.separator.setStroke()
        let base = UIBezierPath()
        base.move(to: CGPoint(x: 0, y: valueHeight + plotHeight))
        base.addLine(to: CGPoint(x: bounds.width, y: valueHeight + plotHeight))
        base.lineWidth = 0.5
        base.stroke()

        for (index, bar) in bars.enumerated() {
            let height = CGFloat(bar.value / maxValue) * plotHeight
            let x = slot * CGFloat(index) + (slot - barWidth) / 2
            let rect = CGRect(x: x, y: valueHeight + plotHeight - height, width: barWidth, height: max(height, bar.value > 0 ? 2 : 0))
            (bar.highlighted ? color : color.withAlphaComponent(0.55)).setFill()
            UIBezierPath(roundedRect: rect, byRoundingCorners: [.topLeft, .topRight], cornerRadii: CGSize(width: 3, height: 3)).fill()
            if let formatter = valueFormatter, bar.value > 0 {
                let text = NSAttributedString(string: formatter(bar.value), attributes: [.font: valueFont, .foregroundColor: Theme.secondaryLabel])
                let size = text.size()
                if size.width <= slot + 4 {
                    text.draw(at: CGPoint(x: slot * CGFloat(index) + (slot - size.width) / 2, y: rect.minY - size.height - 1))
                }
            }
            if index % max(labelEvery, 1) == 0 {
                let text = NSAttributedString(string: bar.label, attributes: [.font: labelFont, .foregroundColor: Theme.secondaryLabel])
                let size = text.size()
                text.draw(at: CGPoint(x: slot * CGFloat(index) + (slot - size.width) / 2, y: bounds.height - labelHeight + 1))
            }
        }
    }
}
