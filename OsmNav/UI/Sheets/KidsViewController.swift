import UIKit

/** „Wann sind wir da?“ — eine Figur wandert zum Ziel, darunter die Restzeit in Trickfilm-Folgen. */
final class KidsViewController: UIViewController {
    private let model: AppModel
    private let road = WindingRoadView()
    private let answer = makeLabel(font: Theme.system(20, .bold, rounded: true), color: .white, lines: 0)
    private let gradient = CAGradientLayer()
    private var figureButtons: [ActionButton] = []
    private static let figures = ["🦊", "🐢", "🚀", "🦄", "🚗", "🐶", "🦖", "🐧"]

    init(model: AppModel) {
        self.model = model
        super.init(nibName: nil, bundle: nil)
        title = L("Wann sind wir da?")
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: L("Fertig"), style: .done, target: self, action: #selector(close))
        gradient.colors = [UIColor(hex: 0x1976D2).cgColor, UIColor(hex: 0x2E9E5B).cgColor]
        view.layer.addSublayer(gradient)
        answer.textAlignment = .center
        let read = FilledButton(L("Vorlesen"), icon: "speaker.wave.2.fill", large: true) { [weak self] in self?.model.answerKids() }
        for (index, figure) in Self.figures.enumerated() {
            let button = ActionButton(figure, font: UIFont.systemFont(ofSize: 30)) { [weak self] in self?.model.settings.kidsFigure = figure }
            button.tag = index
            button.layer.cornerRadius = 12
            figureButtons.append(button)
        }
        let figures = HStack(figureButtons, spacing: 4)
        figures.distribution = .fillEqually
        let stack = VStack([road, answer, read, figures], spacing: 14)
        view.addSubview(stack)
        stack.pin(to: view.safeAreaLayoutGuide, insets: UIEdgeInsets(top: 12, left: 16, bottom: 12, right: 16))
        road.setContentHuggingPriority(UILayoutPriority(1), for: .vertical)
        road.setContentCompressionResistancePriority(UILayoutPriority(1), for: .vertical)
        Changes.observe(self) { [weak self] in self?.refresh() }
        refresh()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        gradient.frame = view.bounds
    }

    private func refresh() {
        road.set(progress: min(max(model.journey.progress, 0), 1), figure: model.settings.kidsFigure)
        answer.text = JourneyTracker.kidsAnswer(seconds: model.journey.remainingSeconds)
        for button in figureButtons {
            button.backgroundColor = UIColor.white.withAlphaComponent(Self.figures[button.tag] == model.settings.kidsFigure ? 0.45 : 0)
        }
    }

    @objc private func close() { dismiss(animated: true) }
}

/** Straße mit Kurven von unten (Start) nach oben (Ziel) und die wandernde Figur. */
private final class WindingRoadView: UIView {
    private var progress = 0.0
    private let figure = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        contentMode = .redraw
        figure.font = UIFont.systemFont(ofSize: 56)
        addSubview(figure)
        isAccessibilityElement = false
    }

    required init?(coder: NSCoder) { fatalError() }

    private var road: CGRect { CGRect(x: 0, y: 34, width: bounds.width, height: max(bounds.height - 68, 10)) }

    private func point(_ t: Double) -> CGPoint {
        CGPoint(x: road.midX + CGFloat(sin(t * 3 * .pi)) * road.width * 0.34, y: road.maxY - CGFloat(t) * road.height)
    }

    func set(progress: Double, figure symbol: String) {
        figure.text = symbol
        figure.sizeToFit()
        guard abs(progress - self.progress) > 0.0005 else { return }
        self.progress = progress
        setNeedsDisplay()
        UIView.animate(withDuration: 1.5) { self.figure.center = self.point(progress) }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        figure.center = point(progress)
    }

    override func draw(_ rect: CGRect) {
        func stroke(_ end: Double, _ width: CGFloat, _ color: UIColor, dash: [CGFloat] = []) {
            let path = UIBezierPath()
            path.move(to: point(0))
            for i in 1...120 { path.addLine(to: point(Double(i) / 120 * end)) }
            path.lineWidth = width
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            if !dash.isEmpty { path.setLineDash(dash, count: dash.count, phase: 0) }
            color.setStroke()
            path.stroke()
        }
        stroke(1, 26, UIColor.white.withAlphaComponent(0.45))
        if progress > 0.001 { stroke(progress, 26, SysColor.yellow) }
        stroke(1, 3, .white, dash: [10, 14])
        func emoji(_ text: String, _ size: CGFloat, at t: Double) {
            let string = NSAttributedString(string: text, attributes: [.font: UIFont.systemFont(ofSize: size), .foregroundColor: UIColor.white])
            let box = string.size(), p = point(t)
            string.draw(at: CGPoint(x: p.x - box.width / 2, y: p.y - box.height / 2))
        }
        for quarter in 1..<4 {
            let t = Double(quarter) / 4
            emoji(t <= progress ? "⭐️" : "☆", 30, at: t)
        }
        emoji("🏠", 42, at: 0)
        emoji("🏁", 42, at: 1)
    }
}
