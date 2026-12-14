import UIKit
import CoreText

/**
 * Farben, Schriften und Flächen der Oberfläche. iOS 12 kennt kein Dunkel-Design: Hell/Dunkel
 * entscheidet die App selbst ([isDark], aus „Design & Farben“); ab iOS 13 zusätzlich das System.
 * Alle eigenen Ansichten lesen ihre Farben bei jedem `refresh()` neu, so wirkt ein Wechsel sofort.
 */
enum Theme {
    /** Wird vom Hauptbildschirm gesetzt (Einstellung + ggf. Systemdesign). */
    private(set) static var isDark = false
    static let didChange = Notification.Name("LumoGoThemeDidChange")

    /** Neue Werte setzen; bei einer Änderung zeichnen sich alle Ansichten neu (`didChange`). */
    static func update(dark: Bool, tint: UIColor, accent: UIColor, buttonText: UIColor) {
        let changed = dark != isDark || tint != self.tint || accent != self.accent || buttonText != self.buttonText
        isDark = dark
        self.tint = tint
        self.accent = accent
        self.buttonText = buttonText
        if changed { NotificationCenter.default.post(name: didChange, object: nil) }
    }

    /** Effektives Design aus der Einstellung und (ab iOS 13) dem System. */
    static func resolveDark(_ theme: MapTheme, traits: UITraitCollection?) -> Bool {
        if let forced = theme.forcedDark { return forced }
        if #available(iOS 13.0, *) { return traits?.userInterfaceStyle == .dark }
        return false
    }

    // MARK: Farben (wie die Systemfarben von iOS 13+)

    static var background: UIColor { isDark ? .black : .white }
    /** Flächen über der Karte (`Color(.systemBackground)` in der SwiftUI-Fassung). */
    static var card: UIColor { isDark ? UIColor(white: 0.11, alpha: 1) : .white }
    static var secondaryBackground: UIColor { isDark ? UIColor(hex: 0x1C1C1E) : UIColor(hex: 0xF2F2F7) }
    static var groupedBackground: UIColor { isDark ? .black : UIColor(hex: 0xF2F2F7) }
    static var groupedCell: UIColor { isDark ? UIColor(hex: 0x1C1C1E) : .white }
    static var label: UIColor { isDark ? .white : .black }
    static var secondaryLabel: UIColor { isDark ? UIColor(red: 0.92, green: 0.92, blue: 0.96, alpha: 0.6) : UIColor(red: 0.24, green: 0.24, blue: 0.26, alpha: 0.6) }
    static var tertiaryLabel: UIColor { isDark ? UIColor(red: 0.92, green: 0.92, blue: 0.96, alpha: 0.3) : UIColor(red: 0.24, green: 0.24, blue: 0.26, alpha: 0.3) }
    static var separator: UIColor { isDark ? UIColor(white: 0.33, alpha: 0.6) : UIColor(red: 0.24, green: 0.24, blue: 0.26, alpha: 0.29) }
    /** Hintergrund normaler (`.bordered`) Knöpfe. */
    static var fill: UIColor { isDark ? UIColor(red: 0.46, green: 0.46, blue: 0.5, alpha: 0.24) : UIColor(red: 0.46, green: 0.46, blue: 0.5, alpha: 0.12) }
    static var material: UIBlurEffect.Style { isDark ? .dark : .extraLight }
    static let red = UIColor(red: 1, green: 0.23, blue: 0.19, alpha: 1)
    static let orange = UIColor(red: 1, green: 0.58, blue: 0, alpha: 1)
    static let green = UIColor(red: 0.2, green: 0.78, blue: 0.35, alpha: 1)
    static let blue = UIColor(red: 0, green: 0.48, blue: 1, alpha: 1)
    static let yellow = UIColor(red: 1, green: 0.8, blue: 0, alpha: 1)
    static let gray = UIColor(red: 0.56, green: 0.56, blue: 0.58, alpha: 1)

    /** Lesbare Textfarbe für Links/Schalter („tint“), aus der Oberflächenfarbe abgeleitet. */
    private(set) static var tint: UIColor = UIColor(hex: ColorKeys.defaultAccent)
    /** Oberflächenfarbe (gefüllte Knöpfe, Auswahl). */
    private(set) static var accent: UIColor = UIColor(hex: ColorKeys.defaultAccent)
    /** Schriftfarbe auf gefüllten Knöpfen. */
    private(set) static var buttonText: UIColor = .white

    // MARK: Schriften (SwiftUI-Textstile)

    static func font(_ style: UIFont.TextStyle, _ weight: UIFont.Weight? = nil) -> UIFont {
        let base = UIFont.preferredFont(forTextStyle: style)
        guard let weight = weight else { return base }
        return UIFont.systemFont(ofSize: base.pointSize, weight: weight)
    }

    static func system(_ size: CGFloat, _ weight: UIFont.Weight = .regular, rounded: Bool = false, monospaced: Bool = false) -> UIFont {
        var font = monospaced ? UIFont.monospacedDigitSystemFont(ofSize: size, weight: weight) : UIFont.systemFont(ofSize: size, weight: weight)
        if rounded, #available(iOS 13.0, *), let descriptor = font.fontDescriptor.withDesign(.rounded) {
            font = UIFont(descriptor: descriptor, size: size)
            if monospaced { font = font.monospacedDigits }
        }
        return font
    }
}

extension UIFont {
    /** Ziffern gleich breit (`.monospacedDigit()`). */
    var monospacedDigits: UIFont {
        let descriptor = fontDescriptor.addingAttributes([
            .featureSettings: [[UIFontDescriptor.FeatureKey.featureIdentifier: kNumberSpacingType,
                                UIFontDescriptor.FeatureKey.typeIdentifier: kMonospacedNumbersSelector]]
        ])
        return UIFont(descriptor: descriptor, size: pointSize)
    }
}

/** Schlüssel für den zuletzt gewünschten Sichtbarkeitszustand (siehe `setVisible`). */
private var visibilityKey = 0

private final class VisibilityState {
    var generation = 0
    var target = true
    var animating = false
}

// MARK: - Layout-Helfer

extension UIView {
    @discardableResult
    func pin(to other: UIView, insets: UIEdgeInsets = .zero) -> Self {
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            leadingAnchor.constraint(equalTo: other.leadingAnchor, constant: insets.left),
            trailingAnchor.constraint(equalTo: other.trailingAnchor, constant: -insets.right),
            topAnchor.constraint(equalTo: other.topAnchor, constant: insets.top),
            bottomAnchor.constraint(equalTo: other.bottomAnchor, constant: -insets.bottom),
        ])
        return self
    }

    @discardableResult
    func pin(to guide: UILayoutGuide, insets: UIEdgeInsets = .zero) -> Self {
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: insets.left),
            trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -insets.right),
            topAnchor.constraint(equalTo: guide.topAnchor, constant: insets.top),
            bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: -insets.bottom),
        ])
        return self
    }

    @discardableResult
    func size(width: CGFloat? = nil, height: CGFloat? = nil, priority: UILayoutPriority = .required) -> Self {
        translatesAutoresizingMaskIntoConstraints = false
        if let width = width {
            let c = widthAnchor.constraint(equalToConstant: width)
            c.priority = priority
            c.isActive = true
        }
        if let height = height {
            let c = heightAnchor.constraint(equalToConstant: height)
            c.priority = priority
            c.isActive = true
        }
        return self
    }

    @discardableResult
    func maxWidth(_ width: CGFloat) -> Self {
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(lessThanOrEqualToConstant: width).isActive = true
        return self
    }

    /** Wickelt die Ansicht mit Innenabstand in einen Behälter (`.padding`). */
    func padded(_ insets: UIEdgeInsets) -> UIView {
        let wrapper = UIView()
        wrapper.addSubview(self)
        pin(to: wrapper, insets: insets)
        return wrapper
    }

    /** Mittig in voller Breite (für Pillen in einem vertikalen Stapel). */
    func centeredRow() -> UIView {
        let wrapper = PassThroughView()
        wrapper.addSubview(self)
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            centerXAnchor.constraint(equalTo: wrapper.centerXAnchor),
            leadingAnchor.constraint(greaterThanOrEqualTo: wrapper.leadingAnchor),
            topAnchor.constraint(equalTo: wrapper.topAnchor),
            bottomAnchor.constraint(equalTo: wrapper.bottomAnchor),
        ])
        return wrapper
    }

    /** Rechtsbündig mit Höchstbreite. */
    func trailingRow(maxWidth: CGFloat) -> UIView {
        let wrapper = PassThroughView()
        wrapper.addSubview(self)
        translatesAutoresizingMaskIntoConstraints = false
        let fill = widthAnchor.constraint(equalTo: wrapper.widthAnchor)
        fill.priority = .defaultHigh
        NSLayoutConstraint.activate([
            trailingAnchor.constraint(equalTo: wrapper.trailingAnchor),
            leadingAnchor.constraint(greaterThanOrEqualTo: wrapper.leadingAnchor),
            widthAnchor.constraint(lessThanOrEqualToConstant: maxWidth),
            fill,
            topAnchor.constraint(equalTo: wrapper.topAnchor),
            bottomAnchor.constraint(equalTo: wrapper.bottomAnchor),
        ])
        return wrapper
    }

    /** Nächster View-Controller in der Responder-Kette (zum Präsentieren aus Ansichten heraus). */
    var hostViewController: UIViewController? {
        var responder: UIResponder? = self
        while let next = responder?.next {
            if let controller = next as? UIViewController { return controller }
            responder = next
        }
        return nil
    }

    /**
     * Ein-/Ausblenden mit Überblendung (die SwiftUI-`transition(.opacity)`). Animiert nur, wenn die
     * Ansicht auf dem Bildschirm ist; schnelle Wechsel hintereinander enden immer im zuletzt gewünschten Zustand.
     */
    func setVisible(_ visible: Bool, animated: Bool = true) {
        let state = objc_getAssociatedObject(self, &visibilityKey) as? VisibilityState ?? {
            let new = VisibilityState()
            objc_setAssociatedObject(self, &visibilityKey, new, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            return new
        }()
        guard animated, window != nil else {
            state.generation += 1
            state.animating = false
            layer.removeAllAnimations()
            isHidden = !visible
            alpha = 1
            return
        }
        // Läuft schon eine Überblendung zum selben Ziel, nicht neu starten.
        if state.animating && state.target == visible { return }
        if !state.animating && isHidden == !visible { return }
        state.generation += 1
        state.target = visible
        state.animating = true
        let generation = state.generation
        if visible && isHidden { alpha = 0; isHidden = false }
        UIView.animate(withDuration: 0.2, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
            self.alpha = visible ? 1 : 0
        }, completion: { _ in
            // Nur der letzte Aufruf entscheidet.
            guard state.generation == generation else { return }
            state.animating = false
            self.isHidden = !visible
            self.alpha = 1
        })
    }

    /** `isHidden` in einem Stapel setzen; animiert nur auf dem Bildschirm (vorher wäre das unzuverlässig). */
    func setHidden(_ hidden: Bool, animated: Bool) {
        guard isHidden != hidden else { return }
        if animated, window != nil {
            UIView.animate(withDuration: 0.25) { self.isHidden = hidden }
        } else {
            isHidden = hidden
        }
    }
}

/** Behälter, der Berührungen auf freien Flächen an die Karte darunter durchreicht. */
class PassThroughView: UIView {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit === self ? nil : hit
    }
}

final class PassThroughStackView: UIStackView {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit === self ? nil : hit
    }
}

func HStack(_ views: [UIView], spacing: CGFloat = 8, alignment: UIStackView.Alignment = .center) -> UIStackView {
    let stack = PassThroughStackView(arrangedSubviews: views)
    stack.axis = .horizontal
    stack.spacing = spacing
    stack.alignment = alignment
    return stack
}

func VStack(_ views: [UIView], spacing: CGFloat = 8, alignment: UIStackView.Alignment = .fill) -> UIStackView {
    let stack = PassThroughStackView(arrangedSubviews: views)
    stack.axis = .vertical
    stack.spacing = spacing
    stack.alignment = alignment
    return stack
}

/** Dehnbarer Zwischenraum (`Spacer()`). */
func Spacer(minLength: CGFloat = 0) -> UIView {
    let view = PassThroughView()
    view.setContentHuggingPriority(UILayoutPriority(1), for: .horizontal)
    view.setContentHuggingPriority(UILayoutPriority(1), for: .vertical)
    view.setContentCompressionResistancePriority(UILayoutPriority(1), for: .horizontal)
    view.setContentCompressionResistancePriority(UILayoutPriority(1), for: .vertical)
    if minLength > 0 {
        view.translatesAutoresizingMaskIntoConstraints = false
        view.widthAnchor.constraint(greaterThanOrEqualToConstant: minLength).isActive = true
    }
    return view
}

func makeLabel(_ text: String? = nil, font: UIFont = Theme.font(.body), color: UIColor? = nil, lines: Int = 1) -> UILabel {
    let label = UILabel()
    label.text = text
    label.font = font
    label.textColor = color ?? Theme.label
    label.numberOfLines = lines
    return label
}

func makeIcon(_ name: String, size: CGFloat = 17, weight: UIFont.Weight = .regular, color: UIColor? = nil) -> UIImageView {
    let view = UIImageView(image: Icon.image(name, size: size, weight: weight))
    view.contentMode = .center
    view.tintColor = color
    view.setContentHuggingPriority(.required, for: .horizontal)
    view.setContentCompressionResistancePriority(.required, for: .horizontal)
    return view
}

/** Symbol + Text (`Label(…, systemImage:)`). */
final class IconLabel: UIView {
    let icon = UIImageView()
    let label = UILabel()
    private var iconName = ""
    private var iconSize: CGFloat = 17

    init(_ text: String, icon name: String, font: UIFont = Theme.font(.body), color: UIColor? = nil, spacing: CGFloat = 6) {
        super.init(frame: .zero)
        icon.contentMode = .center
        icon.setContentHuggingPriority(.required, for: .horizontal)
        icon.setContentCompressionResistancePriority(.required, for: .horizontal)
        label.font = font
        let stack = UIStackView(arrangedSubviews: [icon, label])
        stack.spacing = spacing
        stack.alignment = .center
        addSubview(stack)
        stack.pin(to: self)
        set(text, icon: name, font: font)
        setColor(color ?? Theme.label)
    }

    required init?(coder: NSCoder) { fatalError() }

    func set(_ text: String, icon name: String, font: UIFont? = nil) {
        if let font = font { label.font = font }
        label.text = text
        let size = label.font.pointSize * 0.95
        if name != iconName || size != iconSize {
            iconName = name
            iconSize = size
            icon.image = Icon.image(name, size: size, weight: .medium)
        }
    }

    func setColor(_ color: UIColor) {
        label.textColor = color
        icon.tintColor = color
    }
}

// MARK: - Glas-Ersatz

/** Panel über der Karte: weiße/dunkle Fläche, Radius 16, weicher Schatten (`.glassCard()`). */
class CardView: UIView {
    let content = UIView()
    /** Glas-Effekt (nur im Hauptbildschirm und wenn eingeschaltet, siehe LiquidGlass.swift). */
    let glass = GlassSurface()
    var cornerRadius: CGFloat = 16 { didSet { applyStyle() } }
    var fillColor: UIColor? { didSet { applyStyle() } }
    var shadowRadius: CGFloat = 6 { didSet { applyStyle() } }
    var capsule = false { didSet { setNeedsLayout() } }

    init(cornerRadius: CGFloat = 16, shadowRadius: CGFloat = 6) {
        self.cornerRadius = cornerRadius
        self.shadowRadius = shadowRadius
        super.init(frame: .zero)
        addSubview(glass)
        glass.pin(to: self)
        glass.onModeChange = { [weak self] in self?.applyStyle() }
        addSubview(content)
        content.pin(to: self)
        content.clipsToBounds = true
        applyStyle()
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged), name: Theme.didChange, object: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func themeChanged() { applyStyle() }

    func applyStyle() {
        let fill = fillColor ?? Theme.card
        glass.tint = fill.withAlphaComponent(1)
        glass.cornerRadius = cornerRadius
        glass.capsule = capsule
        // Mit Glas ist die Fläche selbst durchsichtig — Tönung und Licht kommen vom Glas darunter.
        content.backgroundColor = glass.isActive ? .clear : fill
        content.layer.cornerRadius = capsule ? bounds.height / 2 : cornerRadius
        if #available(iOS 13.0, *) { content.layer.cornerCurve = .continuous }
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = shadowRadius > 0 ? 0.22 : 0
        layer.shadowRadius = shadowRadius / 2
        layer.shadowOffset = CGSize(width: 0, height: shadowRadius > 0 ? 2 : 0)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if capsule { content.layer.cornerRadius = bounds.height / 2 }
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: content.layer.cornerRadius).cgPath
    }
}

/** Fläche mit Unschärfe (`.regularMaterial`/`.thinMaterial`). */
final class BlurView: UIView {
    private let effectView = UIVisualEffectView(effect: nil)
    /** Glas-Effekt statt Unschärfe (wenn eingeschaltet, siehe LiquidGlass.swift). */
    private let glass = GlassSurface()
    var cornerRadius: CGFloat = 0 { didSet { setNeedsLayout() } }
    var capsule = false { didSet { setNeedsLayout() } }
    var circle = false { didSet { setNeedsLayout() } }
    var contentView: UIView { effectView.contentView }

    init(shadowRadius: CGFloat = 0) {
        super.init(frame: .zero)
        addSubview(glass)
        glass.pin(to: self)
        glass.forText = false
        glass.onModeChange = { [weak self] in self?.applyStyle() }
        addSubview(effectView)
        effectView.pin(to: self)
        effectView.clipsToBounds = true
        if shadowRadius > 0 {
            layer.shadowColor = UIColor.black.cgColor
            layer.shadowOpacity = 0.22
            layer.shadowRadius = shadowRadius / 2
            layer.shadowOffset = CGSize(width: 0, height: 2)
        }
        applyStyle()
        NotificationCenter.default.addObserver(self, selector: #selector(applyStyle), name: Theme.didChange, object: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc func applyStyle() {
        glass.tint = Theme.card
        // Mit Glas keine System-Unschärfe (sie würde das Glas verdecken und kostet zusätzlich).
        effectView.effect = glass.isActive ? nil : UIBlurEffect(style: Theme.material)
        // Mit Glas nichts abschneiden: runde Masken kosten je Knopf einen Extra-Durchgang (iPhone 6, 60 fps).
        effectView.clipsToBounds = !glass.isActive
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let radius = circle || capsule ? min(bounds.width, bounds.height) / 2 : cornerRadius
        effectView.layer.cornerRadius = radius
        glass.circle = circle
        glass.capsule = capsule
        glass.cornerRadius = radius
        if layer.shadowOpacity > 0 {
            layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: radius).cgPath
        }
    }
}

/** Runder, schwebender Kartenknopf (48 pt, Unschärfe, Schatten). */
final class MapButton: UIControl {
    private let blur = BlurView(shadowRadius: 3)
    private let imageView = UIImageView()
    private let textLabel = UILabel()
    private let action: () -> Void

    init(symbol: String? = nil, text: String? = nil, accessibility: String? = nil, action: @escaping () -> Void) {
        self.action = action
        super.init(frame: .zero)
        blur.circle = true
        blur.isUserInteractionEnabled = false
        addSubview(blur)
        blur.pin(to: self)
        imageView.contentMode = .center
        textLabel.font = Theme.system(15, .bold)
        textLabel.textAlignment = .center
        for view in [imageView, textLabel] {
            blur.contentView.addSubview(view)
            view.pin(to: blur.contentView)
        }
        size(width: 48, height: 48)
        set(symbol: symbol, text: text)
        accessibilityLabel = accessibility
        isAccessibilityElement = true
        accessibilityTraits = .button
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
        refresh()
        NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: Theme.didChange, object: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    func set(symbol: String?, text: String?) {
        imageView.image = symbol.map { Icon.image($0, size: 18, weight: .semibold) }
        textLabel.text = text
        if accessibilityLabel == nil { accessibilityLabel = text }
    }

    @objc func refresh() {
        imageView.tintColor = Theme.tint
        textLabel.textColor = Theme.tint
    }

    override var isHighlighted: Bool { didSet { alpha = isHighlighted ? 0.6 : 1 } }

    @objc private func tapped() { action() }
}

/** Knopf mit Handler-Closure (statt Target/Action). */
class ActionButton: UIButton {
    var onTap: (() -> Void)?

    // Handler in jedem Erzeugungsweg anhängen (auch `ActionButton(nil)` und `init(type:)` laufen hier durch).
    override init(frame: CGRect) {
        super.init(frame: frame)
        addTarget(self, action: #selector(handleTap), for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        addTarget(self, action: #selector(handleTap), for: .touchUpInside)
    }

    convenience init(_ title: String? = nil, icon: String? = nil, font: UIFont = Theme.font(.body), action: (() -> Void)? = nil) {
        self.init(type: .system)
        onTap = action
        titleLabel?.font = font
        setTitle(title, for: .normal)
        if let icon = icon {
            setImage(Icon.image(icon, size: font.pointSize * 0.95, weight: .medium), for: .normal)
            if title != nil {
                imageEdgeInsets = UIEdgeInsets(top: 0, left: -3, bottom: 0, right: 3)
                titleEdgeInsets = UIEdgeInsets(top: 0, left: 3, bottom: 0, right: -3)
            }
        }
    }

    @objc private func handleTap() { onTap?() }
}

/**
 * Gefüllter Knopf in der Oberflächenfarbe mit der eingestellten Knopfschrift
 * (`adaptiveButtonStyle(prominent: true)`) bzw. grauer `.bordered`-Knopf.
 */
final class FilledButton: UIControl {
    enum Style { case prominent, bordered, destructive }
    let style: Style
    private let label = UILabel()
    private let imageView = UIImageView()
    private let spinner = UIActivityIndicatorView(style: .white)
    private let stack: UIStackView
    private let large: Bool
    private var iconName: String?
    var onTap: (() -> Void)?
    /** Nur starten/stoppen: `hidesWhenStopped` blendet den Kreisel selbst aus. */
    var loading = false { didSet { loading ? spinner.startAnimating() : spinner.stopAnimating() } }

    init(_ title: String, icon: String? = nil, style: Style = .prominent, large: Bool = false, font: UIFont? = nil, action: (() -> Void)? = nil) {
        self.style = style
        self.large = large
        onTap = action
        stack = UIStackView(arrangedSubviews: [spinner, imageView, label])
        super.init(frame: .zero)
        stack.spacing = 6
        stack.alignment = .center
        stack.isUserInteractionEnabled = false
        // iOS 12: `hidesWhenStopped = false` macht einen gestoppten Kreisel wieder SICHTBAR — er stand
        // dann still vor jedem Knopf-Symbol („Auf der Route“, „Mehr“, „Starten“). Ausblenden übernimmt
        // jetzt der Kreisel selbst.
        spinner.hidesWhenStopped = true
        spinner.stopAnimating()
        label.font = font ?? (style == .bordered ? Theme.font(.body) : Theme.font(.body, .semibold))
        label.textAlignment = .center
        imageView.contentMode = .center
        imageView.setContentHuggingPriority(.required, for: .horizontal)
        addSubview(stack)
        stack.translatesAutoresizingMaskIntoConstraints = false
        let h: CGFloat = large ? 16 : 12, v: CGFloat = large ? 14 : 8
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: h),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: v),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -v),
        ])
        layer.cornerRadius = large ? 12 : 8
        if #available(iOS 13.0, *) { layer.cornerCurve = .continuous }
        set(title, icon: icon)
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
        isAccessibilityElement = true
        accessibilityTraits = .button
        refresh()
        NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: Theme.didChange, object: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    func set(_ title: String, icon: String? = nil) {
        label.text = title
        accessibilityLabel = title
        if icon != iconName {
            iconName = icon
            imageView.image = icon.map { Icon.image($0, size: label.font.pointSize * 0.95, weight: .semibold) }
            imageView.isHidden = icon == nil
        }
    }

    @objc func refresh() {
        switch style {
        case .prominent:
            backgroundColor = Theme.accent
            label.textColor = Theme.buttonText
            layer.borderWidth = 0.5
            layer.borderColor = Theme.label.withAlphaComponent(0.15).cgColor
        case .bordered:
            backgroundColor = Theme.fill
            label.textColor = Theme.tint
            layer.borderWidth = 0
        case .destructive:
            backgroundColor = Theme.fill
            label.textColor = Theme.red
            layer.borderWidth = 0
        }
        imageView.tintColor = label.textColor
        spinner.color = label.textColor
        alpha = isEnabled ? (isHighlighted ? 0.75 : 1) : 0.45
    }

    override var isEnabled: Bool { didSet { refresh() } }
    override var isHighlighted: Bool { didSet { refresh() } }

    @objc private func tapped() { onTap?() }
}

/** Kapsel mit Symbol und Text (Hinweise über der Karte). */
final class PillView: UIView {
    let label = UILabel()
    let icon = UIImageView()
    private let background: UIView

    init(blur: Bool) {
        background = blur ? BlurView() : UIView()
        super.init(frame: .zero)
        addSubview(background)
        background.pin(to: self)
        icon.contentMode = .center
        icon.setContentHuggingPriority(.required, for: .horizontal)
        label.numberOfLines = 0
        let stack = UIStackView(arrangedSubviews: [icon, label])
        stack.spacing = 6
        stack.alignment = .center
        addSubview(stack)
        stack.pin(to: self, insets: UIEdgeInsets(top: 6, left: 12, bottom: 6, right: 12))
        (background as? BlurView)?.capsule = true
    }

    required init?(coder: NSCoder) { fatalError() }

    func set(_ text: String, icon name: String?, font: UIFont, color: UIColor, fill: UIColor? = nil) {
        label.text = text
        label.font = font
        label.textColor = color
        icon.image = name.map { Icon.image($0, size: font.pointSize, weight: .semibold) }
        icon.isHidden = name == nil
        icon.tintColor = color
        if let fill = fill { background.backgroundColor = fill }
        updateMaxWidth()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateMaxWidth()
        if !(background is BlurView) {
            background.layer.cornerRadius = bounds.height / 2
        }
    }

    /**
     * Mehrzeilig erst am Rand: Ohne Vorgabe rechnet UILabel unter iOS 12 mit Breite 0 und bricht nach
     * JEDEM Buchstaben um — der Hinweis wurde zur hohen Säule („K o m p l e t t …“) und schob alles nach unten.
     * Breite vom Fenster, nicht vom Behälter: Der ist beim Einblenden (versteckte Zeile in der Spalte)
     * erst 0 bzw. schmal — dann blieb die Höchstbreite auf 60 pt hängen und „Komplett offline“ wurde
     * zu „…“ hinter dem WLAN-Symbol, bis die App neu startete.
     */
    private func updateMaxWidth() {
        let outer = (window?.bounds.width ?? UIScreen.main.bounds.width) - 32
        let iconWidth = icon.isHidden ? 0 : icon.intrinsicContentSize.width + 6
        let width = max(outer - 24 - iconWidth, 60)
        guard abs(label.preferredMaxLayoutWidth - width) > 0.5 else { return }
        label.preferredMaxLayoutWidth = width
        label.invalidateIntrinsicContentSize()
    }
}

/** Trennlinie (`Divider()`). */
func makeDivider() -> UIView {
    let line = UIView()
    line.backgroundColor = Theme.separator
    line.size(height: 1 / UIScreen.main.scale)
    return line
}
