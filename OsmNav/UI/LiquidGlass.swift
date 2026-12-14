import UIKit
import CoreImage
import CoreMotion

/*
 * Nachgebautes „Liquid Glass“ (Apples Glas-Design) für iOS 12, iPhone 6 aufwärts.
 *
 * Echtes Glas braucht das Bild HINTER dem Glas — hier die Karte. [GlassRenderer] greift sie mit
 * `drawHierarchy` ab, aber nur wenn MapLibre wirklich neu gezeichnet hat, und höchstens mit der
 * eingestellten Bildrate (30/60). Daraus rechnet EIN Core-Image-Durchgang auf der GPU alle Glasflächen:
 *  - die Fläche ist eine abgerundete Glasplatte mit gewölbtem Rand: in der Mitte liegt das Bild
 *    deckungsgleich (nur minimal vergrößert), zum Rand hin wird das Licht stufenlos nach außen gebogen —
 *    am Rand erscheint gestaucht, was jenseits der Kante liegt (Abstandsfunktion des Rechtecks, je Pixel),
 *  - leichte Unschärfe (Regler „Milchglas“), etwas kräftigere Farben, am Rand heller (Fresnel),
 *  - Farbtrennung (Dispersion) nur direkt am Rand.
 * Darüber je Fläche nur noch eine dezente Tönung und ein dünner Lichtrand, der der Neigung folgt.
 * Klappt das Abgreifen auf einem Gerät nicht, bleibt getöntes Glas mit Lichtrand (ohne Karte dahinter).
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

    /** Schwache Geräte (A8/A9): bei 60 Bildern/s ohne Farbtrennung. */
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

    /** Farbtrennung am Rand — auf schwachen Geräten nur bei 30 Bildern/s. */
    var dispersion: Bool { !(device.isLowEnd && fps >= 60) }
}

/** Eine Glasfläche in Kartenkoordinaten (Punkte) mit ihrem Eckenradius. */
struct GlassShape: Equatable {
    let frame: CGRect
    let radius: CGFloat
}

// MARK: - Renderer

/** Greift die Karte ab und rechnet alle Glasflächen (ein Bildschirmtakt, ein GPU-Durchgang). */
final class GlassRenderer: NSObject {
    static let shared = GlassRenderer()
    /** Ein/aus oder Kartenabgriff nicht möglich — Flächen wechseln ihr Aussehen. */
    static let didChange = Notification.Name("LumoGoGlassChanged")

    /** Die Karte hinter dem Glas. */
    weak var source: UIView?
    /** Nur Glas im Hauptbildschirm zeigt die Karte — Blätter behalten ihr Aussehen. */
    weak var host: UIView?

    private(set) var config = GlassConfig()
    /** Nach wiederholten Fehlschlägen false: Glas ohne Karte dahinter (nur Tönung + Lichtrand). */
    private(set) var captureWorks = true
    var showsBackdrop: Bool { config.enabled && captureWorks }

    /** Fertig gerechnetes Glas für alle Flächen und der Kartenbereich (Punkte), den es abdeckt. */
    private(set) var output: CGImage?
    private(set) var outputFrame = CGRect.null
    /** Woher das Licht kommt (−1…1, Bildschirm; Standard: oben links). */
    private(set) var light = GlassRenderer.restingLight
    private static let restingLight = CGPoint(x: -0.45, y: -0.75)
    /** Zählt jede Lichtänderung (Flächen drehen dann ihren Lichtrand). */
    private(set) var lightGeneration = 0

    /** Zählt jedes fertig gerechnete Glasbild (Flächen übernehmen es dann). */
    private(set) var outputGeneration = 0
    /** Kernel verfügbar: Glas kommt schon abgerundet (Alpha) — Flächen brauchen keine Maske. */
    static var shapesItself: Bool { kernel != nil }

    private let surfaces = NSHashTable<GlassSurface>.weakObjects()
    private var link: CADisplayLink?
    private var mapDirty = true
    private var renderDirty = true
    /** Frühester nächster Kartenabgriff (passt sich an, wie lange ein Abgriff auf dem Gerät dauert). */
    private var nextCapture: CFTimeInterval = 0
    /** Glas wird im Hintergrund gerechnet — nie zwei gleichzeitig, der Haupt-Thread (Karte!) bleibt frei. */
    private let renderQueue = DispatchQueue(label: "lumogo.glass.render")
    private var rendering = false
    private var renderToken = 0
    private var lastShapes: [GlassShape] = []
    private var idleTicks = 0
    private var captureFailures = 0
    private var context: CGContext?
    private var captured: CGImage?
    private var capturedSize = CGSize.zero
    private let motion = CMMotionManager()
    private lazy var ciContext = CIContext(options: [.useSoftwareRenderer: false,
                                                     .workingColorSpace: NSNull(),
                                                     .outputColorSpace: NSNull()])

    func configure(_ new: GlassConfig) {
        guard new != config else { return }
        let modeChanged = new.enabled != config.enabled
        config = new
        if modeChanged {
            captureFailures = 0
            captureWorks = true
        }
        if !new.enabled {
            output = nil
            captured = nil
            context = nil
            renderToken += 1
            rendering = false
        }
        mapDirty = true
        renderDirty = true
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

    /** Glasflächen haben sich bewegt (Layout) — prüfen und ggf. neu rechnen. */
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
            // Seitlich kippen dreht das Licht waagerecht, vor/zurück (bezogen auf die übliche Haltung
            // von etwa 45°) senkrecht — der Lichtrand wandert um die Fläche.
            let target = CGPoint(x: Self.clamp(Self.restingLight.x - CGFloat(gravity.x) * 1.2),
                                 y: Self.clamp(Self.restingLight.y + CGFloat(gravity.y + 0.7) * 1.2))
            let next = CGPoint(x: self.light.x + (target.x - self.light.x) * 0.25,
                               y: self.light.y + (target.y - self.light.y) * 0.25)
            // Nur spürbare Änderungen — jede zeichnet die Lichtränder neu.
            guard abs(next.x - self.light.x) + abs(next.y - self.light.y) > 0.025 else { return }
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
        if !visible.isEmpty, showsBackdrop {
            let shapes = visible.map { $0.shape(in: source) }
            let now = CACurrentMediaTime()
            if mapDirty {
                worked = true
                if now >= nextCapture {
                    mapDirty = false
                    capture(source)
                    // Der Abgriff blockiert den Haupt-Thread, auf dem auch MapLibre zeichnet. Bei 60 fps
                    // höchstens ein Viertel der Zeit dafür (dauert er 10 ms: höchstens alle 40 ms), bei
                    // 30 fps die Hälfte — dort hat jedes Bild doppelt so viel Zeit, das Glas hinkt weniger.
                    let took = CACurrentMediaTime() - now
                    nextCapture = now + max(0.9 / Double(config.fps), took * (config.fps >= 60 ? 4 : 2))
                    renderDirty = true
                }
            }
            if renderDirty || shapes != lastShapes {
                worked = true
                if !rendering {
                    renderDirty = false
                    lastShapes = shapes
                    render(shapes)
                }
            }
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
            if captureFailures >= 8, captureWorks {
                captureWorks = false
                output = nil
                NotificationCenter.default.post(name: Self.didChange, object: nil)
            }
            return
        }
        captureFailures = 0
        captured = context.makeImage()
        capturedSize = bounds.size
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

    // MARK: Glas rechnen (GPU)

    /**
     * Glasplatte je Pixel: `shape` = Ursprung + Größe (Pixel), `params` = Eckenradius, Randbreite (Pixel),
     * Brechungsstärke, Farbtrennung. Abstand zum Rand über die Abstandsfunktion des abgerundeten
     * Rechtecks; im Randbereich ist die Platte gewölbt (Kreisprofil) — dort wird das Licht nach außen
     * gebogen, je näher am Rand, desto stärker. Rot/Blau leicht verschieden stark (Dispersion).
     */
    private static let kernel: CIKernel? = CIKernel(source: """
    kernel vec4 lumogoLiquidGlass(sampler src, vec4 shape, vec4 params)
    {
        vec2 hs = shape.zw * 0.5;
        vec2 p = destCoord() - shape.xy - hs;
        float radius = params.x;
        vec2 q = abs(p) - (hs - vec2(radius));
        vec2 outv = max(q, vec2(0.0));
        float outLen = length(outv);
        float dist = outLen + min(max(q.x, q.y), 0.0) - radius;
        vec2 axis = mix(vec2(0.0, 1.0), vec2(1.0, 0.0), step(q.y, q.x));
        vec2 corner = outv / max(outLen, 0.0001);
        vec2 normal = mix(axis, corner, step(0.0001, outLen)) * sign(p);
        float t = clamp(1.0 + dist / params.y, 0.0, 1.0);
        float bend = params.y * params.z * (1.0 - sqrt(max(1.0 - t * t, 0.0)));
        vec2 base = destCoord() - p * (0.025 * params.z);
        vec2 dir = normal * bend;
        vec4 cg = sample(src, samplerTransform(src, base + dir));
        vec4 cr = sample(src, samplerTransform(src, base + dir * (1.0 + params.w)));
        vec4 cb = sample(src, samplerTransform(src, base + dir * (1.0 - params.w)));
        vec3 color = vec3(cr.r, cg.g, cb.b);
        float lum = dot(color, vec3(0.299, 0.587, 0.114));
        color = mix(vec3(lum), color, 1.2);
        color = color + vec3(0.07 * t * t);
        float a = clamp(0.5 - dist, 0.0, 1.0);
        return vec4(clamp(color, 0.0, 1.0) * a, a);
    }
    """)

    /** Rechnet das Glas für alle Flächen im Hintergrund und übergibt es dann auf dem Haupt-Thread. */
    private func render(_ shapes: [GlassShape]) {
        guard let captured = captured, capturedSize.width > 0, capturedSize.height > 0 else {
            output = nil
            return
        }
        let mapSize = capturedSize
        let config = self.config
        let context = ciContext
        rendering = true
        renderToken += 1
        let token = renderToken
        renderQueue.async { [weak self] in
            let result = Self.renderGlass(captured, mapSize: mapSize, shapes: shapes, config: config, context: context)
            DispatchQueue.main.async {
                guard let self = self, token == self.renderToken else { return }
                self.rendering = false
                guard self.config.enabled else { return }
                self.output = result?.image
                self.outputFrame = result?.frame ?? .null
                self.outputGeneration += 1
                self.wake()
            }
        }
    }

    private static func renderGlass(_ captured: CGImage, mapSize: CGSize, shapes: [GlassShape], config: GlassConfig,
                                    context: CIContext) -> (image: CGImage, frame: CGRect)? {
        let sx = CGFloat(captured.width) / mapSize.width
        let sy = CGFloat(captured.height) / mapSize.height
        func pixelRect(_ rect: CGRect) -> CGRect {
            CGRect(x: rect.minX * sx, y: (mapSize.height - rect.maxY) * sy, width: rect.width * sx, height: rect.height * sy)
        }
        var union = CGRect.null
        for shape in shapes { union = union.union(shape.frame) }
        union = union.intersection(CGRect(origin: .zero, size: mapSize))
        guard !union.isNull, union.width >= 1, union.height >= 1 else { return nil }

        let strength = CGFloat(config.refraction)
        // Unschärfe in Pixeln (Regler „Milchglas“) — vor der Brechung, wie bei echtem mattiertem Glas.
        let sigma = Double((0.8 + 7 * CGFloat(config.frost)) * sx)
        let clamped = CIImage(cgImage: captured).clampedToExtent()
        let blurred = sigma > 0.4 ? clamped.applyingGaussianBlur(sigma: sigma) : clamped
        var result = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 0)).cropped(to: pixelRect(union))
        for shape in shapes {
            let rect = pixelRect(shape.frame)
            guard rect.width >= 1, rect.height >= 1 else { continue }
            var piece = blurred.cropped(to: rect)
            if let kernel = kernel {
                let minSide = min(shape.frame.width, shape.frame.height)
                let radius = min(shape.radius, minSide / 2) * sx
                // Breite des gewölbten Rands (Streifen am Rand). Kleine runde Knöpfe nur sanft brechen:
                // dort zeigt die Randnormale überall nach außen — stark gebrochen sah es aus wie
                // Speichen eines Lade-Kreises.
                let bezel = max(min(minSide * 0.22, 14) * sx, 1)
                let shapeStrength = strength * min(1, max(minSide - 20, 0) / 80)
                let dispersion: CGFloat = config.dispersion ? 0.22 * shapeStrength : 0
                let margin = bezel * 1.2 + 4
                let shapeVector = CIVector(x: rect.minX, y: rect.minY, z: rect.width, w: rect.height)
                let paramVector = CIVector(x: radius, y: bezel, z: shapeStrength, w: dispersion)
                if let refracted = kernel.apply(extent: rect,
                                                roiCallback: { _, area in area.insetBy(dx: -margin, dy: -margin) },
                                                arguments: [blurred, shapeVector, paramVector]) {
                    piece = refracted
                }
            }
            result = piece.cropped(to: rect).composited(over: result)
        }
        guard let image = context.createCGImage(result, from: pixelRect(union), format: .RGBA8,
                                                colorSpace: CGColorSpaceCreateDeviceRGB()) else { return nil }
        return (image, union)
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
    private let tintLayer = CALayer()
    /** Lichtrand als fertiges Bild — eine Maske würde je Fläche und Bild einen teuren Extra-Durchgang kosten. */
    private let rim = CALayer()

    private var lastFrame = CGRect.null
    private var lastOutput = -1
    private var lastLight = -1
    private var rimSize = CGSize.zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isHidden = true
        // Abschneiden an runden Ecken kostet je Fläche einen Extra-Durchgang. Das Glasbild kommt schon
        // abgerundet (Kernel), Tönung rundet selbst — nur ohne Kernel muss abgeschnitten werden.
        layer.masksToBounds = !GlassRenderer.shapesItself
        backdrop.contentsGravity = .resize
        backdrop.isHidden = true
        layer.addSublayer(backdrop)
        layer.addSublayer(tintLayer)
        rim.contentsGravity = .resize
        layer.addSublayer(rim)
        NotificationCenter.default.addObserver(self, selector: #selector(modeChanged), name: GlassRenderer.didChange, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged), name: Theme.didChange, object: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    private var radius: CGFloat { circle || capsule ? min(bounds.width, bounds.height) / 2 : cornerRadius }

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

    @objc private func themeChanged() {
        applyTint()
        lastLight = -1
    }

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

    /** Lage in der Karte (Punkte) und Eckenradius — für den Renderer. */
    func shape(in source: UIView) -> GlassShape {
        GlassShape(frame: convert(bounds, to: source), radius: radius)
    }

    // MARK: Aussehen

    private func applyTint() {
        let renderer = GlassRenderer.shared
        let frost = CGFloat(renderer.config.frost)
        // Wie Apples Glas: kaum getönt — die Unschärfe macht es lesbar; „Milchglas“ tönt kräftiger.
        var alpha = 0.04 + 0.45 * frost + (forText ? 0.08 : 0)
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
        let radius = self.radius
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.cornerRadius = radius
        backdrop.frame = bounds
        tintLayer.frame = bounds
        tintLayer.cornerRadius = radius
        rim.frame = bounds
        CATransaction.commit()
        lastFrame = .null
        lastLight = -1
        GlassRenderer.shared.surfacesMoved()
    }

    /** Vom Renderer je Takt: Ausschnitt und Lichtrand nachführen. true = es gab etwas zu tun. */
    func refresh(with renderer: GlassRenderer, source: UIView) -> Bool {
        let frame = convert(bounds, to: source)
        let image = renderer.showsBackdrop ? renderer.output : nil
        let outputFrame = renderer.outputFrame
        let outputGeneration = renderer.showsBackdrop ? renderer.outputGeneration : -2
        let contentChanged = frame != lastFrame || outputGeneration != lastOutput
        let lightChanged = renderer.lightGeneration != lastLight || bounds.size != rimSize
        guard contentChanged || lightChanged else { return false }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if contentChanged {
            if let image = image, outputFrame.width > 0, outputFrame.height > 0 {
                backdrop.contents = image
                // Genau der eigene Ausschnitt — deckungsgleich mit der Karte daneben.
                backdrop.contentsRect = CGRect(x: (frame.minX - outputFrame.minX) / outputFrame.width,
                                               y: (frame.minY - outputFrame.minY) / outputFrame.height,
                                               width: frame.width / outputFrame.width,
                                               height: frame.height / outputFrame.height)
                backdrop.isHidden = false
            } else {
                backdrop.isHidden = true
            }
        }
        if lightChanged { layoutRim(renderer.light) }
        CATransaction.commit()
        lastFrame = frame
        lastOutput = outputGeneration
        lastLight = renderer.lightGeneration
        return true
    }

    /**
     * Dünner Lichtrand wie bei Apples Glas: hell, wo das Licht auftrifft, gegenüber ein schwächerer
     * Gegenreflex (Licht, das im Glas umläuft), an den Seiten dazwischen fast nichts. Als Bild gezeichnet
     * (nur wenn sich Licht oder Größe ändern) — ohne Maske, die jedes Bild einen Extra-Durchgang kostet.
     */
    private func layoutRim(_ light: CGPoint) {
        let size = bounds.size
        rimSize = size
        guard size.width >= 1, size.height >= 1 else {
            rim.contents = nil
            return
        }
        let radius = self.radius
        let length = max(hypot(light.x, light.y), 0.001)
        let d = CGPoint(x: light.x / length * 0.5, y: light.y / length * 0.5)
        let dark = Theme.isDark
        // Ringsum sichtbar, zum Licht hin nur etwas heller — ein starker Verlauf wirkte bei runden
        // Knöpfen wie ein stehender Lade-Kreis.
        let colors = [UIColor.white.withAlphaComponent(dark ? 0.4 : 0.6).cgColor,
                      UIColor.white.withAlphaComponent(dark ? 0.2 : 0.3).cgColor,
                      UIColor.white.withAlphaComponent(dark ? 0.2 : 0.3).cgColor,
                      UIColor.white.withAlphaComponent(dark ? 0.3 : 0.45).cgColor] as CFArray
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            let cg = context.cgContext
            let path = UIBezierPath(roundedRect: CGRect(origin: .zero, size: size).insetBy(dx: 0.5, dy: 0.5),
                                    cornerRadius: max(radius - 0.5, 0)).cgPath
            cg.addPath(path)
            cg.setLineWidth(1)
            cg.replacePathWithStrokedPath()
            cg.clip()
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors,
                                            locations: [0, 0.38, 0.62, 1]) else { return }
            cg.drawLinearGradient(gradient,
                                  start: CGPoint(x: (0.5 + d.x) * size.width, y: (0.5 + d.y) * size.height),
                                  end: CGPoint(x: (0.5 - d.x) * size.width, y: (0.5 - d.y) * size.height),
                                  options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        rim.contents = image.cgImage
    }
}
