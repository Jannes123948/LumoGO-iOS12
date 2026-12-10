import UIKit

/** Farbrad (Farbton/Sättigung) + Helligkeit — Ersatz für SwiftUIs `ColorPicker` (erst ab iOS 14). */
final class ColorWheelViewController: UIViewController {
    private let onPick: (UInt32) -> Void
    private var hue: CGFloat = 0
    private var saturation: CGFloat = 0
    private var brightness: CGFloat = 1
    private let wheel = UIImageView()
    private let knob = UIView()
    private let slider = UISlider()
    private let preview = UIView()
    private let hexLabel = UILabel()
    private static var wheelImage: UIImage?

    init(initial: UInt32, onPick: @escaping (UInt32) -> Void) {
        self.onPick = onPick
        super.init(nibName: nil, bundle: nil)
        UIColor(hex: initial).getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: nil)
        title = L("Eigene Farbe aus dem Farbrad")
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.groupedBackground
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: L("Fertig"), style: .done, target: self, action: #selector(done))

        wheel.isUserInteractionEnabled = true
        wheel.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(picked(_:))))
        wheel.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(picked(_:))))
        wheel.size(width: 260, height: 260)
        knob.frame = CGRect(x: 0, y: 0, width: 28, height: 28)
        knob.layer.cornerRadius = 14
        knob.layer.borderColor = UIColor.white.cgColor
        knob.layer.borderWidth = 3
        knob.layer.shadowColor = UIColor.black.cgColor
        knob.layer.shadowOpacity = 0.35
        knob.layer.shadowRadius = 2
        knob.isUserInteractionEnabled = false
        wheel.addSubview(knob)

        slider.minimumValue = 0.05
        slider.maximumValue = 1
        slider.value = Float(brightness)
        slider.addTarget(self, action: #selector(brightnessChanged), for: .valueChanged)
        let dark = makeIcon("circle.lefthalf.filled", size: 15, color: Theme.secondaryLabel)
        let sliderRow = HStack([dark, slider, makeIcon("sun.max.fill", size: 15, color: Theme.secondaryLabel)], spacing: 10)

        preview.size(width: 44, height: 44)
        preview.layer.cornerRadius = 22
        preview.layer.borderWidth = 0.5
        preview.layer.borderColor = Theme.label.withAlphaComponent(0.2).cgColor
        hexLabel.font = Theme.system(15, .semibold, monospaced: true)
        hexLabel.textColor = Theme.secondaryLabel
        let previewRow = HStack([preview, hexLabel], spacing: 12)

        let stack = VStack([wheel, sliderRow, previewRow], spacing: 24, alignment: .center)
        sliderRow.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 24),
            sliderRow.widthAnchor.constraint(equalToConstant: 280),
        ])
        wheel.image = Self.makeWheel(side: 260)
        update()
    }

    private static func makeWheel(side: CGFloat) -> UIImage {
        if let cached = wheelImage { return cached }
        let scale = UIScreen.main.scale
        let pixels = Int(side * scale)
        let radius = CGFloat(pixels) / 2
        var data = [UInt8](repeating: 0, count: pixels * pixels * 4)
        for y in 0..<pixels {
            for x in 0..<pixels {
                let dx = CGFloat(x) - radius, dy = CGFloat(y) - radius
                let distance = sqrt(dx * dx + dy * dy)
                guard distance <= radius else { continue }
                var angle = atan2(dy, dx) / (2 * .pi)
                if angle < 0 { angle += 1 }
                let color = UIColor(hue: angle, saturation: distance / radius, brightness: 1, alpha: 1)
                var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
                color.getRed(&r, green: &g, blue: &b, alpha: nil)
                let index = (y * pixels + x) * 4
                data[index] = UInt8(r * 255)
                data[index + 1] = UInt8(g * 255)
                data[index + 2] = UInt8(b * 255)
                data[index + 3] = 255
            }
        }
        let provider = CGDataProvider(data: Data(data) as CFData)!
        let cgImage = CGImage(width: pixels, height: pixels, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: pixels * 4,
                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                              provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
        let image = UIImage(cgImage: cgImage, scale: scale, orientation: .up)
        wheelImage = image
        return image
    }

    @objc private func picked(_ recognizer: UIGestureRecognizer) {
        let point = recognizer.location(in: wheel)
        let radius = wheel.bounds.width / 2
        let dx = point.x - radius, dy = point.y - radius
        var angle = atan2(dy, dx) / (2 * .pi)
        if angle < 0 { angle += 1 }
        hue = angle
        saturation = min(sqrt(dx * dx + dy * dy) / radius, 1)
        update()
    }

    @objc private func brightnessChanged() {
        brightness = CGFloat(slider.value)
        update()
    }

    private var currentHex: UInt32 {
        UIColor(hue: hue, saturation: saturation, brightness: brightness, alpha: 1).hexValue
    }

    private func update() {
        let radius = wheel.bounds.width > 0 ? wheel.bounds.width / 2 : 130
        let angle = hue * 2 * .pi
        knob.center = CGPoint(x: radius + cos(angle) * saturation * radius, y: radius + sin(angle) * saturation * radius)
        let color = UIColor(hex: currentHex)
        knob.backgroundColor = color
        preview.backgroundColor = color
        slider.minimumTrackTintColor = color
        hexLabel.text = String(format: "#%06X", currentHex)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        update()
    }

    @objc private func done() {
        onPick(currentHex)
        dismiss(animated: true)
    }
}
