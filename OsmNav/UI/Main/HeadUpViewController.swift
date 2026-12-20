import UIKit

/**
 * Head-up-Anzeige: schwarzer Bildschirm mit großem Pfeil, Entfernung, Anweisung und Tempo. Nachts
 * flach aufs Armaturenbrett gelegt (Oberkante zur Scheibe) spiegelt sie sich in der Windschutzscheibe —
 * „gespiegelt“ dreht den Inhalt oben/unten, damit das Spiegelbild richtig herum lesbar ist.
 * Antippen zeigt die Knöpfe (Spiegeln, Schließen); sie verschwinden nach 4 s wieder.
 *
 * Als **Ruhe-Bildschirm** (`.rest`, wie die Vollbild-Navi von Apple Karten auf dem Sperrbildschirm — das
 * dürfen fremde Apps nicht): erscheint nach einigen Sekunden ohne Tippen bzw. nach dem Entsperren, nie
 * gespiegelt, weiße Schrift, gedimmt; vor dem nächsten Manöver (< 400 m) oder einer Warnung wieder hell.
 * Ein Tippen irgendwo bringt die Karte zurück.
 */
final class HeadUpViewController: UIViewController {
    enum Style { case headUp, rest }

    private let model: AppModel
    private let style: Style
    /** Nach dem Schließen (Ruhe-Bildschirm: Zeitpunkt für den nächsten Start zurücksetzen). */
    var onClose: (() -> Void)?
    /** Ruhe-Bildschirm: gerade hell (Manöver nah) oder gedimmt. */
    private var isBright: Bool?
    private var settings: AppSettings { model.settings }

    private let content = UIView()
    private let maneuver = ManeuverIconView()
    private let distanceLabel = UILabel()
    private let instructionLabel = UILabel()
    private let warningLabel = UILabel()
    private let roadLabel = UILabel()
    private let speedLabel = UILabel()
    private let limitLabel = UILabel()
    private let etaLabel = UILabel()

    private let controls = UIView()
    private let mirrorButton = UIButton(type: .system)
    private let closeButton = UIButton(type: .system)
    private var hideControls: DispatchWorkItem?
    private var savedBrightness: CGFloat?
    /** Quer (wenig Höhe): kleinerer Pfeil und kleinere Schrift, sonst passt nicht alles. */
    private var compact = false

    private static let green = UIColor(red: 0.3, green: 1, blue: 0.45, alpha: 1)
    private static let amber = UIColor(red: 1, green: 0.75, blue: 0.1, alpha: 1)

    init(model: AppModel, style: Style = .headUp) {
        self.model = model
        self.style = style
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
        modalTransitionStyle = .crossDissolve
    }

    required init?(coder: NSCoder) { fatalError() }

    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        buildContent()
        buildControls()
        view.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
        Changes.observe(self) { [weak self] in self?.refresh() }
        // Helligkeit gilt systemweit: beim Verlassen der App (Sperren, App-Wechsel) zurückstellen.
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(resignedActive), name: UIApplication.willResignActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(becameActive), name: UIApplication.didBecomeActiveNotification, object: nil)
        refresh()
        showControls()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // Spiegelung in der Scheibe braucht volle Helligkeit; danach wieder wie vorher.
        if savedBrightness == nil { savedBrightness = UIScreen.main.brightness }
        if style == .headUp { UIScreen.main.brightness = 1 }
        UIApplication.shared.isIdleTimerDisabled = true
        refresh()
    }

    @objc private func resignedActive() {
        guard let brightness = savedBrightness else { return }
        UIScreen.main.brightness = brightness
        savedBrightness = nil
        isBright = nil
    }

    @objc private func becameActive() {
        guard viewIfLoaded?.window != nil, savedBrightness == nil else { return }
        savedBrightness = UIScreen.main.brightness
        if style == .headUp { UIScreen.main.brightness = 1 }
        refresh()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if let brightness = savedBrightness { UIScreen.main.brightness = brightness }
        savedBrightness = nil
        isBright = nil
        UIApplication.shared.isIdleTimerDisabled = model.navigationActive && settings.keepScreenOn
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // Breitenvorgabe für den mehrzeiligen Text (sonst unter iOS 12 ein Buchstabe je Zeile).
        let width = content.bounds.width
        if width > 0, instructionLabel.preferredMaxLayoutWidth != width { instructionLabel.preferredMaxLayoutWidth = width }
        let isCompact = view.bounds.height < 500
        guard isCompact != compact else { return }
        compact = isCompact
        distanceLabel.font = Theme.system(compact ? 48 : 64, .bold, rounded: true, monospaced: true)
        instructionLabel.font = Theme.system(compact ? 22 : 26, .semibold)
        instructionLabel.numberOfLines = compact ? 1 : 2
        roadLabel.isHidden = compact
        speedLabel.font = Theme.system(compact ? 36 : 44, .bold, rounded: true, monospaced: true)
        refresh()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        Changes.stopObserving(self)
    }

    // MARK: Aufbau

    private func buildContent() {
        view.addSubview(content)
        content.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 20),
            content.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -20),
            content.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            content.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -20),
        ])

        let main = style == .rest ? UIColor.white : Self.green
        maneuver.tintColor = main
        distanceLabel.font = Theme.system(64, .bold, rounded: true, monospaced: true)
        distanceLabel.textColor = main
        distanceLabel.adjustsFontSizeToFitWidth = true
        distanceLabel.minimumScaleFactor = 0.5
        distanceLabel.textAlignment = .center
        instructionLabel.font = Theme.system(26, .semibold)
        instructionLabel.textColor = .white
        instructionLabel.numberOfLines = 2
        instructionLabel.textAlignment = .center
        instructionLabel.adjustsFontSizeToFitWidth = true
        instructionLabel.minimumScaleFactor = 0.6
        warningLabel.font = Theme.system(24, .bold)
        warningLabel.textColor = Self.amber
        warningLabel.textAlignment = .center
        warningLabel.adjustsFontSizeToFitWidth = true
        warningLabel.minimumScaleFactor = 0.6
        roadLabel.font = Theme.system(20, .medium)
        roadLabel.textColor = UIColor(white: 0.65, alpha: 1)
        roadLabel.textAlignment = .center
        roadLabel.adjustsFontSizeToFitWidth = true
        roadLabel.minimumScaleFactor = 0.6

        speedLabel.font = Theme.system(44, .bold, rounded: true, monospaced: true)
        speedLabel.textColor = .white
        limitLabel.font = Theme.system(30, .heavy, rounded: true)
        limitLabel.textColor = UIColor(red: 1, green: 0.3, blue: 0.3, alpha: 1)
        etaLabel.font = Theme.system(24, .semibold, monospaced: true)
        etaLabel.textColor = UIColor(white: 0.8, alpha: 1)
        etaLabel.textAlignment = .right
        for label in [speedLabel, limitLabel] { label.setContentHuggingPriority(.required, for: .horizontal) }

        let top = VStack([maneuver, distanceLabel], spacing: 4, alignment: .center)
        let bottom = HStack([speedLabel, limitLabel, Spacer(), etaLabel], spacing: 14, alignment: .firstBaseline)
        let stack = VStack([top, instructionLabel, roadLabel, warningLabel, Spacer(), bottom], spacing: 14, alignment: .fill)
        content.addSubview(stack)
        stack.pin(to: content)
    }

    private func buildControls() {
        controls.backgroundColor = UIColor(white: 0.15, alpha: 0.9)
        controls.layer.cornerRadius = 26
        for (button, icon) in [(mirrorButton, "arrow.up.and.down.righttriangle.up.righttriangle.down"), (closeButton, "xmark")] {
            button.setImage(Icon.image(icon, size: 18, weight: .semibold), for: .normal)
            button.tintColor = .white
            button.setTitleColor(.white, for: .normal)
            button.titleLabel?.font = Theme.font(.headline)
            button.contentEdgeInsets = UIEdgeInsets(top: 12, left: 16, bottom: 12, right: 16)
        }
        mirrorButton.addTarget(self, action: #selector(toggleMirror), for: .touchUpInside)
        closeButton.setTitle(" " + (style == .rest ? L("Zur Karte") : L("Schließen")), for: .normal)
        closeButton.addTarget(self, action: #selector(close), for: .touchUpInside)
        mirrorButton.isHidden = style == .rest
        let row = HStack([mirrorButton, closeButton], spacing: 4)
        controls.addSubview(row)
        row.pin(to: controls, insets: UIEdgeInsets(top: 2, left: 6, bottom: 2, right: 6))
        view.addSubview(controls)
        controls.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            controls.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            controls.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])
    }

    // MARK: Aktualisieren

    private func refresh() {
        guard isViewLoaded else { return }
        // Navigation beendet (Ziel erreicht, Siri …) → Anzeige schließen.
        guard model.navigationActive else {
            if presentingViewController != nil, !isBeingDismissed { dismiss(animated: true) }
            return
        }
        let mirror = style == .headUp && settings.headUpMirror
        content.transform = mirror ? CGAffineTransform(scaleX: 1, y: -1) : .identity
        mirrorButton.setTitle(" " + (mirror ? L("Gespiegelt") : L("Normal")), for: .normal)

        let hud = model.hud
        maneuver.set(hud.icon, size: compact ? 56 : 110)
        distanceLabel.text = hud.distanceText
        instructionLabel.text = hud.instruction
        if let hazard = model.hazardAhead {
            warningLabel.text = [hazard.kind.label, hazard.detail, hazard.distanceText].compactMap { $0 }.joined(separator: " ")
            warningLabel.isHidden = false
        } else if model.sunGlare {
            warningLabel.text = L("Tief stehende Sonne")
            warningLabel.isHidden = false
        } else {
            warningLabel.isHidden = true
        }
        speedLabel.text = model.speedKmh.map { "\($0)" } ?? "–"
        speedLabel.textColor = model.isSpeeding ? UIColor(red: 1, green: 0.3, blue: 0.3, alpha: 1) : .white
        if let limit = model.speedLimit?.kmhValue {
            limitLabel.text = "/ \(limit)"
            limitLabel.isHidden = false
        } else {
            limitLabel.isHidden = true
        }
        etaLabel.text = hud.etaText
        roadLabel.text = style == .rest ? hud.roadName : nil
        roadLabel.isHidden = compact || roadLabel.text?.isEmpty != false
        if style == .rest { updateBrightness(near: hud.distanceMeters < 400 || !warningLabel.isHidden) }
    }

    /** Ruhe-Bildschirm: gedimmt, kurz vor dem Manöver/einer Warnung so hell wie vorher. */
    private func updateBrightness(near: Bool) {
        guard near != isBright, let saved = savedBrightness else { return }
        isBright = near
        UIScreen.main.brightness = near ? max(saved, 0.5) : min(saved, max(saved * 0.25, 0.05))
    }

    // MARK: Knöpfe

    @objc private func tapped() {
        // Ruhe-Bildschirm: jedes Tippen bringt die Karte zurück.
        if style == .rest { close(); return }
        if controls.alpha > 0.5 { hideNow() } else { showControls() }
    }

    private func showControls() {
        UIView.animate(withDuration: 0.2) { self.controls.alpha = 1 }
        scheduleHide()
    }

    private func scheduleHide() {
        hideControls?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.hideNow() }
        hideControls = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: work)
    }

    private func hideNow() {
        hideControls?.cancel()
        UIView.animate(withDuration: 0.3) { self.controls.alpha = 0 }
    }

    @objc private func toggleMirror() {
        settings.headUpMirror.toggle()
        refresh()
        scheduleHide()
    }

    @objc private func close() {
        let onClose = self.onClose
        dismiss(animated: true) { onClose?() }
    }
}
