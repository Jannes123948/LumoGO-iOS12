import UIKit

extension ParkingTimer {
    /** Blau = läuft, orange = Zeit zu gehen, rot = abgelaufen. */
    static func color(_ car: ParkedCar, expires: Date) -> UIColor {
        if Date() >= expires { return Theme.red }
        return Date() >= (car.reminder ?? expires) ? SysColor.orange : SysColor.blue
    }
}

/** Restzeit groß, Fortschritt, Losgehzeit (Zeile im Blatt „Mein Auto“). */
final class ParkingTimerStatusView: UIView {
    private let remaining = makeLabel(font: Theme.system(22, .bold, monospaced: true), lines: 0)
    private let until = makeLabel(font: Theme.font(.body))
    private let bar = UIProgressView(progressViewStyle: .default)
    private let details = makeLabel(font: Theme.font(.subheadline), lines: 0)

    init() {
        super.init(frame: .zero)
        until.setContentCompressionResistancePriority(.required, for: .horizontal)
        until.setContentHuggingPriority(.required, for: .horizontal)
        let stack = VStack([HStack([remaining, until], spacing: 8), bar, details], spacing: 8)
        addSubview(stack)
        stack.pin(to: self, insets: UIEdgeInsets(top: 4, left: 0, bottom: 4, right: 0))
    }

    required init?(coder: NSCoder) { fatalError() }

    static func detailText(_ car: ParkedCar, expires: Date) -> String {
        var lines: [String] = []
        if Date() < expires, let leave = car.reminder {
            lines.append(Date() < leave ? L("Losgehen um %@", Fmt.time(leave)) : L("Jetzt zum Auto gehen"))
        }
        if let disc = car.disc { lines.append(L("Parkscheibe auf %@", Fmt.time(disc))) }
        return lines.joined(separator: "\n")
    }

    func update(_ car: ParkedCar, expires: Date) {
        let color = ParkingTimer.color(car, expires: expires)
        remaining.text = ParkingTimer.remaining(until: expires, now: Date())
        remaining.textColor = color
        until.text = L("bis %@", Fmt.smart(expires))
        until.textColor = Theme.secondaryLabel
        bar.progressTintColor = color
        bar.trackTintColor = Theme.fill
        bar.progress = Float(min(max(Date().timeIntervalSince(car.date) / max(expires.timeIntervalSince(car.date), 1), 0), 1))
        details.text = Self.detailText(car, expires: expires)
        details.textColor = Theme.secondaryLabel
        details.isHidden = details.text?.isEmpty ?? true
    }
}

/** Restzeit der Parkuhr unter der Suchleiste; Tippen öffnet „Mein Auto“. */
final class ParkingTimerChipView: CardView {
    private let button = UIControl()
    private let icon = UIImageView(image: Icon.image("parkingsign.circle.fill", size: 24))
    private let titleLabel = makeLabel(font: Theme.font(.subheadline, .semibold))
    private let untilLabel = makeLabel(font: Theme.font(.caption1))
    private var timer: Timer?
    private var shown: (car: ParkedCar, expires: Date)?
    var onTap: (() -> Void)?

    init() {
        super.init()
        icon.contentMode = .center
        icon.setContentHuggingPriority(.required, for: .horizontal)
        untilLabel.setContentHuggingPriority(.required, for: .horizontal)
        let row = HStack([icon, titleLabel, Spacer(minLength: 4), untilLabel], spacing: 10)
        row.isUserInteractionEnabled = false
        content.addSubview(button)
        button.pin(to: content)
        content.addSubview(row)
        row.pin(to: content, insets: UIEdgeInsets(top: 10, left: 14, bottom: 10, right: 14))
        button.addTarget(self, action: #selector(tapped), for: .touchUpInside)
        button.addTarget(self, action: #selector(down), for: [.touchDown, .touchDragEnter])
        button.addTarget(self, action: #selector(up), for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit])
        button.isAccessibilityElement = true
        button.accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError() }
    deinit { timer?.invalidate() }

    /** nil = Parkuhr aus. */
    func update(_ car: ParkedCar?) {
        guard let car = car, let expires = car.expires else {
            shown = nil
            timer?.invalidate()
            timer = nil
            return
        }
        shown = (car, expires)
        if timer == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in self?.show() }
        }
        show()
    }

    private func show() {
        guard let shown = shown else { return }
        titleLabel.text = ParkingTimer.remaining(until: shown.expires, now: Date())
        titleLabel.textColor = Theme.label
        untilLabel.text = L("bis %@", Fmt.smart(shown.expires))
        untilLabel.textColor = Theme.secondaryLabel
        icon.tintColor = ParkingTimer.color(shown.car, expires: shown.expires)
        button.accessibilityLabel = "\(L("Parkuhr")), \(titleLabel.text ?? ""), \(untilLabel.text ?? "")"
    }

    @objc private func tapped() { onTap?() }
    @objc private func down() { content.backgroundColor = Theme.fill }
    @objc private func up() { UIView.animate(withDuration: 0.2) { self.content.backgroundColor = .clear } }
}
