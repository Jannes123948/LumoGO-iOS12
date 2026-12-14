import UIKit
import CoreMotion

/*
 * Nachgebautes „Liquid Glass“ für iOS 12 (iPhone 6 aufwärts).
 *
 * Echtes Glas braucht das Bild HINTER dem Glas. Das ist hier nur die Karte: [GlassRenderer] greift sie
 * mit `drawHierarchy` ab — aber nur, wenn MapLibre wirklich ein neues Bild gezeichnet hat, und höchstens
 * mit der eingestellten Bildrate (30/60). Jede [GlassSurface] zeigt ihren Ausschnitt daraus über reine
 * GPU-Ebenen (`contentsRect`, kein Rechnen je Pixel):
 *  - Mitte leicht vergrößert (Linse), Ausschnitt verschiebt sich mit dem Licht (Brechung),
 *  - am Rand Streifen, die Karte von JENSEITS des Randes gestaucht zeigen (Licht wird um die Kante gebogen),
 *  - Tönung („Milchglas“), Lichtreflex, heller Lichtrand und rot/blaue Farbsäume (Dispersion),
 *  - Reflexe folgen der Neigung des iPhones (Bewegungssensor).
 * Klappt das Abgreifen auf einem Gerät nicht, bleiben Tönung und Lichteffekte (ohne Karte dahinter).
 */

/** iPhone-Modell → Qualitätsstufe des Glas-Effekts. */
enum GlassDevice: String, CaseIterable {
    case automatic, iPhone6, iPhone6s, iPhone7, iPhone8, iPhoneXS, iPhone11, newer

    var label: String {
        switch self {
        case .automatic: return L("Automatisch (%@)", GlassDevice.detected.label)
        case .iPhone6: return "iPhone 6 / 6 Plus"
        case .iPhone6s: return "iPhone 6s / SE (1.)"
        case .iPhone7: return "iPhone 7 / 7 Plus"
        case .iPhone8: return "iPhone 8 / X"
        case .iPhoneXS: return "iPhone XS / XR"
        case .iPhone11: return "iPhone 11 / 12"
        case .newer: return L("Neuer")
        }
    }

    var resolved: GlassDevice { self == .automatic ? Self.detected : self }

    /** Auflösung des Kartenabgriffs in Pixeln je Punkt bei 30 Bildern/s („volle Qualität“ des Modells). */
    var captureScale: CGFloat {
        switch resolved {
        case .iPhone6: return 0.5
        case .iPhone6s: return 0.75
        case .iPhone7: return 1
        case .iPhone8: return 1.25
        case .iPhoneXS: return 1.5
        default: return 2
        }
    }

    /** Schwache Geräte (A8/A9): bei 60 Bildern/s nur das Nötigste. */
    var isLowEnd: Bool { resolved == .iPhone6 || resolved == .iPhone6s }

    /** Aus der Modellkennung („iPhone7,2“ = iPhone 6). */
    static let detected: GlassDevice = {
        var info = utsname()
        uname(&info)
        var machine = withUnsafeBytes(of: info.machine) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { machine = simulated }
        guard machine.hasPrefix("iPhone"), let major = Int(machine.dropFirst(6).prefix { $0 != "," }) else { return .newer }
        switch major {
        case ...7: return .iPhone6
        case 8: return .iPhone6s
        case 9: return .iPhone7
        case 10: return .iPhone8
        case 11: return .iPhoneXS
        case 12, 13: return .iPhone11
        default: return .newer
        }
    }()
}

/** Einstellungen des Glas-Effekts (aus [AppSettings]). */
struct GlassConfig: Equatable {
    var enabled = false
    var fps = 30
    var device: GlassDevice = .automatic
    var refraction = 0.6
    var frost = 0.5
    var tiltLight = true

    init() {}

    init(_ settings: AppSettings) {
        enabled = settings.glassEffect
        fps = settings.glassFps >= 60 ? 60 : 30
        device = settings.glassDevice
        refraction = min(max(settings.glassRefraction, 0), 1)
        frost = min(max(settings.glassFrost, 0), 1)
        tiltLight = settings.glassTiltLight
    }

    /** 30 Bilder/s = volle Qualität des Modells, 60 Bilder/s = halbe Auflösung. */
    var captureScale: CGFloat { min(device.captureScale * (fps >= 60 ? 0.5 : 1), UIScreen.main.scale) }

    /** 0 = nur Linse + einfacher Rand, 1 = + Randbrechung + Farbsäume, 2 = + Lichtverlauf am Rand. */
    var quality: Int {
        if device.isLowEnd { return fps >= 60 ? 0 : 1 }
        return fps >= 60 ? 1 : 2
    }
}

// MARK: - Renderer

/** Greift die Karte ab und versorgt alle Glasflächen (eine Bildschirm-Taktung für alle). */
final class GlassRenderer: NSObject {
    static let shared = GlassRenderer()
    /** Ein/aus oder Kartenabgriff nicht möglich — Flächen wechseln ihr Aussehen. */
    static let didChange = Notification.Name("LumoGoGlassChanged")

    /** Die Karte hinter dem Glas. */
    weak var source: UIView?
    /** Nur Glas im Hauptbildschirm zeigt die Karte — Blätter behalten ihr Aussehen. */
    weak var host: UIView?

    private(set) var config = GlassConfig()
    /** Nach wiederholten Fehlschlägen false: Glas ohne Karte dahinter (nur Tönung + Licht). */
    private(set) var captureWorks = true
    var showsBackdrop: Bool { config.enabled && captureWorks }

    /** Letzter Kartenabgriff und die Größe der Karte (Punkte), auf die er sich bezieht. */
    private(set) var image: CGImage?
    private(set) var imageSize: CGSize = .zero
    /** Woher das Licht kommt (−1…1, Bildschirm; Standard: oben links). */
    private(set) var light = GlassRenderer.restingLight
    private static let restingLight = CGPoint(x: -0.35, y: -0.6)
    /** Zählt jede Lichtänderung (Flächen aktualisieren dann ihre Reflexe). */
    private(set) var lightGeneration = 0

    private let surfaces = NSHashTable<GlassSurface>.weakObjects()
    private var link: CADisplayLink?
    private var mapDirty = true
    private var idleTicks = 0
    private var captureFailures = 0
    private var context: CGContext?
    private let motion = CMMotionManager()

    func configure(_ new: GlassConfig) {
        guard new != config else { return }
        let modeChanged = new.enabled != config.enabled
        config = new
        if modeChanged {
            captureFailures = 0
            captureWorks = true
        }
        if !new.enabled {
            image = nil
            context = nil
        }
        mapDirty = true
        lightGeneration += 1
        updateRunning()
        wake()
        NotificationCenter.default.post(name: Self.didChange, object: nil)
    }

    func register(_ surface: GlassSurface) {
        surfaces.add(surface)
        updateRunning()
        wake()
    }

    func unregister(_ surface: GlassSurface) {
        surfaces.remove(surface)
        updateRunning()
    }

    /** MapLibre hat ein neues Bild gezeichnet. */
    func mapDidRender() {
        guard config.enabled else { return }
        mapDirty = true
        wake()
    }

    /** Glasflächen haben sich bewegt (Layout) — Ausschnitte neu setzen. */
    func surfacesMoved() {
        guard config.enabled else { return }
        wake()
    }

    private func wake() {
        idleTicks = 0
        link?.isPaused = false
    }

    private func updateRunning() {
        if config.enabled && surfaces.count > 0 {
            if link == nil {
                let newLink = CADisplayLink(target: self, selector: #selector(tick))
                newLink.add(to: .main, forMode: .common)
                link = newLink
            }
            link?.preferredFramesPerSecond = config.fps
            updateMotion()
        } else {
            link?.invalidate()
            link = nil
            motion.stopDeviceMotionUpdates()
        }
    }

    // MARK: Licht (Neigung)

    private func updateMotion() {
        guard config.tiltLight, motion.isDeviceMotionAvailable else {
            motion.stopDeviceMotionUpdates()
            if light != Self.restingLight {
                light = Self.restingLight
                lightGeneration += 1
            }
            return
        }
        motion.deviceMotionUpdateInterval = 1 / Double(config.fps)
        guard !motion.isDeviceMotionActive else { return }
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let self = self, let gravity = data?.gravity else { return }
            // Seitlich kippen verschiebt das Licht waagerecht, vor/zurück (bezogen auf die übliche
            // Haltung von etwa 45°) senkrecht — wie ein Reflex, der über das Glas wandert.
            let target = CGPoint(x: Self.clamp(Self.restingLight.x - CGFloat(gravity.x) * 1.1),
                                 y: Self.clamp(Self.restingLight.y + CGFloat(gravity.y + 0.7) * 1.1))
            let next = CGPoint(x: self.light.x + (target.x - self.light.x) * 0.3,
                               y: self.light.y + (target.y - self.light.y) * 0.3)
            guard abs(next.x - self.light.x) + abs(next.y - self.light.y) > 0.003 else { return }
            self.light = next
            self.lightGeneration += 1
            self.wake()
        }
    }

    private static func clamp(_ value: CGFloat) -> CGFloat { min(max(value, -1), 1) }

    // MARK: Takt

    @objc private func tick() {
        guard config.enabled, let source = source, let host = host else { return }
        let visible = surfaces.allObjects.filter { $0.isShowing(in: host) }
        var worked = false
        if !visible.isEmpty, mapDirty, showsBackdrop {
            mapDirty = false
            capture(source)
            worked = true
        }
        for surface in visible where surface.refresh(with: self, source: source) { worked = true }
        if worked {
            idleTicks = 0
        } else {
            idleTicks += 1
            // Nichts zu tun (Karte steht, nichts bewegt sich): Takt schlafen legen bis zum nächsten Anlass.
            if idleTicks > config.fps { link?.isPaused = true }
        }
    }

    // MARK: Kartenabgriff

    private func capture(_ source: UIView) {
        let bounds = source.bounds
        guard bounds.width > 1, bounds.height > 1 else { return }
        let scale = config.captureScale
        let width = max(Int(bounds.width * scale), 1)
        let height = max(Int(bounds.height * scale), 1)
        if context == nil || context?.width != width || context?.height != height {
            context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        }
        guard let context = context else { return }
        context.saveGState()
        // UIKit zeichnet von oben nach unten — Bitmap-Kontexte zählen von unten.
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: CGFloat(width) / bounds.width, y: -CGFloat(height) / bounds.height)
        context.interpolationQuality = .low
        UIGraphicsPushContext(context)
        let complete = source.drawHierarchy(in: bounds, afterScreenUpdates: false)
        UIGraphicsPopContext()
        context.restoreGState()

        if !complete || Self.isBlank(context) {
            captureFailures += 1
            // Mehrmals nichts bekommen (Gerät/MapLibre lässt sich nicht abgreifen): ohne Karte weiter.
            if captureFailures >= 8 {
                captureWorks = false
                image = nil
                NotificationCenter.default.post(name: Self.didChange, object: nil)
            }
            return
        }
        captureFailures = 0
        image = context.makeImage()
        imageSize = bounds.size
    }

    /** Ganz schwarz = nichts abgegriffen (keine Kartenfarbe ist reines Schwarz). */
    private static func isBlank(_ context: CGContext) -> Bool {
        guard let data = context.data else { return true }
        let bytes = data.assumingMemoryBound(to: UInt8.self)
        let width = context.width, height = context.height, row = context.bytesPerRow
        for fy in [0.25, 0.5, 0.75] {
            for fx in [0.25, 0.5, 0.75] {
                let offset = Int(Double(height - 1) * fy) * row + Int(Double(width - 1) * fx) * 4
                if bytes[offset] | bytes[offset + 1] | bytes[offset + 2] != 0 { return false }
            }
        }
        return true
    }
}

// MARK: - Glasfläche

/** Glas als Hintergrund einer Fläche (in [CardView] und [BlurView] eingebaut). */
final class GlassSurface: UIView {
    var cornerRadius: CGFloat = 16 { didSet { if cornerRadius != oldValue { setNeedsLayout() } } }
    var capsule = false { didSet { if capsule != oldValue { setNeedsLayout() } } }
    var circle = false { didSet { if circle != oldValue { setNeedsLayout() } } }
    /** Farbe der Tönung; die Stärke kommt aus „Milchglas“. */
    var tint: UIColor = .white { didSet { if tint != oldValue { applyTint() } } }
    /** Mit Text darauf etwas kräftiger tönen (lesbar über unruhiger Karte). */
    var forText = true { didSet { applyTint() } }
    /** Aktiv/inaktiv gewechselt — der Behälter passt seinen eigenen Hintergrund an. */
    var onModeChange: (() -> Void)?

    /** Glas wird gezeigt (Effekt an und im Hauptbildschirm). */
    private(set) var isActive = false

    private let backdrop = CALayer()
    /** Randstreifen: oben, unten, links, rechts. */
    private let edges = (0..<4).map { _ in CALayer() }
    private let tintLayer = CALayer()
    private let specular = CAGradientLayer()
    private let rimGradient = CAGradientLayer()
    private let rimMask = CAShapeLayer()
    private let rimSimple = CAShapeLayer()
    private let chromaRed = CAShapeLayer()
    private let chromaBlue = CAShapeLayer()

    private var lastFrame = CGRect.null
    private var lastImage: CGImage?
    private var lastLight = -1
    private var lastConfig = GlassConfig()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isHidden = true
        layer.masksToBounds = true
        for content in [backdrop] + edges {
            content.contentsGravity = .resize
            content.isHidden = true
            layer.addSublayer(content)
        }
        layer.addSublayer(tintLayer)
        specular.type = .radial
        layer.addSublayer(specular)
        rimMask.fillColor = nil
        rimMask.strokeColor = UIColor.black.cgColor
        rimMask.lineWidth = 1.5
        rimGradient.mask = rimMask
        layer.addSublayer(rimGradient)
        rimSimple.fillColor = nil
        rimSimple.lineWidth = 1.2
        layer.addSublayer(rimSimple)
        for (shape, color) in [(chromaRed, UIColor(red: 1, green: 0.2, blue: 0.25, alpha: 1)),
                               (chromaBlue, UIColor(red: 0.2, green: 0.55, blue: 1, alpha: 1))] {
            shape.fillColor = nil
            shape.lineWidth = 1
            shape.strokeColor = color.cgColor
            layer.addSublayer(shape)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(modeChanged), name: GlassRenderer.didChange, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged), name: Theme.didChange, object: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    // MARK: Ein/aus

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            GlassRenderer.shared.register(self)
        } else {
            GlassRenderer.shared.unregister(self)
        }
        modeChanged()
    }

    @objc private func modeChanged() {
        let renderer = GlassRenderer.shared
        let active = renderer.config.enabled && window != nil && renderer.host.map { isDescendant(of: $0) } == true
        let changed = active != isActive
        isActive = active
        isHidden = !active
        lastFrame = .null
        lastLight = -1
        applyTint()
        setNeedsLayout()
        if changed { onModeChange?() }
    }

    @objc private func themeChanged() { applyTint() }

    /** Sichtbar im Hauptbildschirm (nicht versteckt, nicht durchsichtig, Vorfahren ebenso)? */
    func isShowing(in host: UIView) -> Bool {
        guard isActive, window != nil else { return false }
        var view: UIView? = self
        while let current = view, current !== host {
            if current.isHidden || current.alpha < 0.01 { return false }
            view = current.superview
        }
        return view === host
    }

    // MARK: Aussehen

    private func applyTint() {
        let renderer = GlassRenderer.shared
        let frost = CGFloat(renderer.config.frost)
        var alpha = 0.1 + 0.7 * frost + (forText ? 0.12 : 0)
        // Ohne Karte dahinter wirkt das Glas nur über Tönung und Licht — dann deckender.
        if !renderer.showsBackdrop { alpha = max(alpha, 0.8) }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        tintLayer.backgroundColor = tint.withAlphaComponent(min(alpha, 0.95)).cgColor
        CATransaction.commit()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard isActive else { return }
        let radius = circle || capsule ? min(bounds.width, bounds.height) / 2 : cornerRadius
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.cornerRadius = radius
        tintLayer.frame = bounds
        specular.frame = bounds
        rimGradient.frame = bounds
        let path = UIBezierPath(roundedRect: bounds.insetBy(dx: 0.75, dy: 0.75), cornerRadius: max(radius - 0.75, 0)).cgPath
        rimMask.frame = bounds
        rimMask.path = path
        rimSimple.frame = bounds
        rimSimple.path = path
        let chromaPath = UIBezierPath(roundedRect: bounds.insetBy(dx: 1.5, dy: 1.5), cornerRadius: max(radius - 1.5, 0)).cgPath
        chromaRed.path = chromaPath
        chromaBlue.path = chromaPath
        CATransaction.commit()
        lastFrame = .null
        lastLight = -1
        GlassRenderer.shared.surfacesMoved()
    }

    /** Vom Renderer je Takt: Ausschnitt und Licht nachführen. true = es gab etwas zu tun. */
    func refresh(with renderer: GlassRenderer, source: UIView) -> Bool {
        let config = renderer.config
        let frame = convert(bounds, to: source)
        let image = renderer.showsBackdrop ? renderer.image : nil
        let geometryChanged = frame != lastFrame || image !== lastImage || config != lastConfig
        let lightChanged = renderer.lightGeneration != lastLight
        guard geometryChanged || lightChanged else { return false }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if geometryChanged || lightChanged { layoutBackdrop(frame: frame, image: image, renderer: renderer) }
        if lightChanged || config != lastConfig { layoutLight(renderer.light, config: config) }
        CATransaction.commit()
        lastFrame = frame
        lastImage = image
        lastLight = renderer.lightGeneration
        if config != lastConfig {
            lastConfig = config
            applyTint()
        }
        return true
    }

    /** Karte hinter dem Glas: Mitte als Linse, Ränder mit gebogenem Licht. */
    private func layoutBackdrop(frame: CGRect, image: CGImage?, renderer: GlassRenderer) {
        let size = renderer.imageSize
        guard let image = image, size.width > 0, size.height > 0, bounds.width > 0, bounds.height > 0 else {
            backdrop.isHidden = true
            edges.forEach { $0.isHidden = true }
            return
        }
        let config = renderer.config
        let strength = CGFloat(config.refraction)
        func unit(_ rect: CGRect) -> CGRect {
            CGRect(x: rect.minX / size.width, y: rect.minY / size.height,
                   width: rect.width / size.width, height: rect.height / size.height)
        }
        let isRound = circle || (capsule && min(bounds.width, bounds.height) >= max(bounds.width, bounds.height) * 0.8)
        // Linse: runde Knöpfe wölben stärker; der Ausschnitt wandert gegen das Licht (Brechung).
        let magnification = 1 + (isRound ? 0.22 : 0.07) * strength
        let inner = frame.insetBy(dx: frame.width * (1 - 1 / magnification) / 2,
                                  dy: frame.height * (1 - 1 / magnification) / 2)
        let shift = CGPoint(x: -renderer.light.x * 3 * strength, y: -renderer.light.y * 3 * strength)
        backdrop.contents = image
        backdrop.frame = bounds
        backdrop.contentsRect = unit(inner.offsetBy(dx: shift.x, dy: shift.y))
        backdrop.isHidden = false

        let useEdges = config.quality >= 1 && strength > 0.05 && !isRound
        guard useEdges else {
            edges.forEach { $0.isHidden = true }
            return
        }
        // Am Rand zeigt das Glas, was JENSEITS der Kante liegt — gestaucht, wie von einer gewölbten Kante gebogen.
        let edge = min(max(min(bounds.width, bounds.height) * 0.2, 5), 14)
        let pull = edge * (0.6 + 1.8 * strength)
        let w = bounds.width, h = bounds.height
        let rects: [(CGRect, CGRect)] = [
            (CGRect(x: 0, y: 0, width: w, height: edge),
             CGRect(x: inner.minX, y: frame.minY - pull, width: inner.width, height: edge + pull)),
            (CGRect(x: 0, y: h - edge, width: w, height: edge),
             CGRect(x: inner.minX, y: frame.maxY - edge, width: inner.width, height: edge + pull)),
            (CGRect(x: 0, y: 0, width: edge, height: h),
             CGRect(x: frame.minX - pull, y: inner.minY, width: edge + pull, height: inner.height)),
            (CGRect(x: w - edge, y: 0, width: edge, height: h),
             CGRect(x: frame.maxX - edge, y: inner.minY, width: edge + pull, height: inner.height)),
        ]
        for (band, (target, sample)) in zip(edges, rects) {
            band.contents = image
            band.frame = target
            band.contentsRect = unit(sample.offsetBy(dx: shift.x, dy: shift.y))
            band.isHidden = false
        }
    }

    /** Lichtreflex, Lichtrand und Farbsäume — alles richtet sich nach der Lichtrichtung. */
    private func layoutLight(_ light: CGPoint, config: GlassConfig) {
        let strength = CGFloat(config.refraction)
        let dark = Theme.isDark
        // Reflex: weicher heller Fleck auf der Lichtseite.
        let center = CGPoint(x: 0.5 + light.x * 0.45, y: 0.5 + light.y * 0.55)
        let radiusX = bounds.width > 0 ? min(1.2, 150 / bounds.width) : 1
        specular.startPoint = center
        specular.endPoint = CGPoint(x: center.x + radiusX, y: center.y + 1.3)
        specular.colors = [UIColor.white.withAlphaComponent(dark ? 0.16 : 0.3).cgColor, UIColor.white.withAlphaComponent(0).cgColor]

        // Rand: hell, wo das Licht auftrifft, gegenüber ein schwächerer Gegenreflex.
        let direction = CGPoint(x: light.x, y: light.y)
        let length = max(hypot(direction.x, direction.y), 0.001)
        let d = CGPoint(x: direction.x / length * 0.5, y: direction.y / length * 0.5)
        if config.quality >= 2 {
            rimGradient.isHidden = false
            rimSimple.isHidden = true
            rimGradient.startPoint = CGPoint(x: 0.5 + d.x, y: 0.5 + d.y)
            rimGradient.endPoint = CGPoint(x: 0.5 - d.x, y: 0.5 - d.y)
            rimGradient.colors = [UIColor.white.withAlphaComponent(0.9).cgColor,
                                  UIColor.white.withAlphaComponent(0.12).cgColor,
                                  UIColor.white.withAlphaComponent(0.05).cgColor,
                                  UIColor.white.withAlphaComponent(0.45).cgColor]
            rimGradient.locations = [0, 0.4, 0.65, 1]
        } else {
            rimGradient.isHidden = true
            rimSimple.isHidden = false
            rimSimple.strokeColor = UIColor.white.withAlphaComponent(dark ? 0.35 : 0.6).cgColor
        }

        // Dispersion: rote und blaue Kante leicht gegeneinander versetzt, entlang der Lichtrichtung.
        let showChroma = config.quality >= 1 && strength > 0.05
        chromaRed.isHidden = !showChroma
        chromaBlue.isHidden = !showChroma
        if showChroma {
            let offset = 0.9 * strength
            chromaRed.frame = bounds.offsetBy(dx: d.x * 2 * offset, dy: d.y * 2 * offset)
            chromaBlue.frame = bounds.offsetBy(dx: -d.x * 2 * offset, dy: -d.y * 2 * offset)
            chromaRed.opacity = Float(0.3 * strength)
            chromaBlue.opacity = Float(0.3 * strength)
        }
    }
}
