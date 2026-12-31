import UIKit
import UIKit.UIGestureRecognizerSubclass
import MapLibre

/** Meldet jede Berührung, ohne selbst etwas zu erkennen oder andere Gesten zu stören. */
private final class TouchWatcher: UIGestureRecognizer {
    var onTouch: (() -> Void)?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        onTouch?()
        state = .failed
    }
}

/** Hauptbildschirm: Karte + Suchleiste/Ziele oben, Routen-Panel unten, Knöpfe an den Seiten. */
final class MainViewController: UIViewController {
    let model: AppModel
    private var settings: AppSettings { model.settings }

    private var mapView: MLNMapView?
    /** Jahreszeiten-Deko über der Karte, unter allen Bedienelementen. */
    private let seasonalView = SeasonalEffectView()
    /** Figur der Jahreszeit auf der Navi-Leiste (wackelt mit dem iPhone). */
    private let navMascot = SeasonalMascotView(fontSize: 26)
    private let column = PassThroughStackView()
    private var columnTrailing: NSLayoutConstraint!

    // Querformat in der Navigation (wie in der iOS-16-Version): `column` wird zur schmalen Navi-Spalte
    // links, Hinweise und Knöpfe wandern in `sideColumn` rechts daneben über die freie Karte.
    private let sideColumn = PassThroughStackView()
    private let sideSpacer = Spacer()
    private lazy var sideButtons = VStack([], spacing: 10, alignment: .trailing)
    private lazy var sideRow = HStack([Spacer(), sideButtons], spacing: 8, alignment: .bottom)
    private var columnWidth: NSLayoutConstraint!
    private var sideConstraints: [NSLayoutConstraint] = []
    private var landscapeApplied = false
    /** Reihenfolge der Hauptspalte (zum Zurückbauen ins Hochformat). */
    private lazy var columnOrder: [UIView] = [
        wrongWayBanner, hud, demoBar, rescueBanner, hazardRow, weatherAheadRow, jamBanner, parkingBanner, sunGlareRow, deadReckoningRow, motorwayRow,
        searchPanel, miniPlayerRow, weatherPillRow, borderBanner, guideBanner, arrivalCard, rainRow, offlineRow, pickingRow,
        topSpacer, bottomRow, etaBanner, roadRow, navActions, navBottomBar, notePickCard, routePanel,
    ]
    /** Davon im Querformat rechts, von oben nach unten. */
    private lazy var sideRows: [UIView] = [
        wrongWayBanner, demoBar, rescueBanner, hazardRow, weatherAheadRow, jamBanner, parkingBanner, etaBanner, sunGlareRow, deadReckoningRow, motorwayRow,
        miniPlayerRow, weatherPillRow, borderBanner, guideBanner, rainRow, sideSpacer, sideRow, navActions,
    ]

    // Oben
    private let hud = NavHudPanel()
    private let hazardPill = HazardPillView()
    private lazy var hazardRow = hazardPill.centeredRow()
    private let jamBanner = JamDetourBannerView()
    private let wrongWayBanner = WrongWayBannerView()
    private let parkingBanner = ParkingOfferBannerView()
    // Probefahrt, Rettungsgasse, Unwetter, Grenzschild, Reiseführer, Ankunft
    private lazy var demoBar = DemoDriveBarView(model: model)
    private lazy var rescueBanner = RescueLaneBannerView { [weak self] in self?.model.dismissRescueLane() }
    private lazy var weatherAheadPill = WeatherAheadPillView { [weak self] in self?.model.openWeatherWarnings() }
    private lazy var weatherAheadRow = weatherAheadPill.centeredRow()
    private lazy var borderBanner = BorderBannerView { [weak self] in self?.model.journey.dismissBorder() }
    private lazy var guideBanner = GuideBannerView { [weak self] in self?.model.guide.stop() }
    private let arrivalCard = ArrivalCardView()
    private var lastGuideKey: String?
    private let rainPill = PillView(blur: false)
    private lazy var rainRow = rainPill.centeredRow()
    private let deadReckoningPill = PillView(blur: false)
    private lazy var deadReckoningRow = deadReckoningPill.centeredRow()
    private let sunGlarePill = PillView(blur: false)
    private lazy var sunGlareRow = sunGlarePill.centeredRow()
    private let motorwayBar = MotorwayBarView()
    private lazy var motorwayRow = motorwayBar.trailingRow(maxWidth: 340)
    private lazy var searchPanel = SearchPanelView(model: model, onOpenDownloads: { [weak self] in self?.show(.offline) })
    private let offlinePill = PillView(blur: true)
    private lazy var offlineRow = offlinePill.centeredRow()
    private let pickingPill = PillView(blur: true)
    private lazy var pickingRow = pickingPill.centeredRow()

    // Unten
    private let speedIndicator = SpeedIndicatorView()
    private let leftColumn = PassThroughStackView()
    private let leftButtons = PassThroughStackView()
    private let rightButtons = PassThroughStackView()
    private lazy var carButton = MapButton(symbol: "car.fill", accessibility: L("Mein Auto")) { [weak self] in self?.show(.parking) }
    private lazy var nearbyButton = MapButton(symbol: "location.magnifyingglass", accessibility: L("In der Nähe")) { [weak self] in self?.show(.nearby) }
    private lazy var favoritesButton = MapButton(symbol: "star.fill", accessibility: L("Favoriten")) { [weak self] in self?.show(.favorites) }
    private lazy var markersButton = MapButton(symbol: "mappin.and.ellipse", accessibility: L("Markierungen")) { [weak self] in self?.show(.markers) }
    private lazy var offlineButton = MapButton(symbol: "icloud.and.arrow.down", accessibility: L("Offline-Karten")) { [weak self] in self?.show(.offline) }
    private lazy var journeyButton = MapButton(symbol: "headphones", accessibility: L("Reiseführer & Fahrt")) { [weak self] in self?.showJourneyMenu() }
    private lazy var settingsButton = MapButton(symbol: "gearshape.fill", accessibility: L("Einstellungen")) { [weak self] in self?.show(.settings) }
    private lazy var osmButton = MapButton(symbol: "exclamationmark.bubble.fill", accessibility: "OpenStreetMap") { [weak self] in self?.show(.osm) }
    // OpenStreetMap: „Kartenfehler melden“ (Pin in der Bildmitte + Leiste unten), Hinweis-Blatt, Tempolimit-Formular.
    private let notePin = UIImageView()
    private let notePickCard = NotePickCard()
    private weak var noteSheet: UIViewController?
    private weak var speedFixSheet: UIViewController?
    private var lastNotesKey: String?
    private var lastRainRadar: Bool?
    private var lastRainArea: String?
    // Neues Design in der Navigation: Aktionsfeld über der Navi-Leiste.
    private let navActions = NavActionsPanel()
    private var navActionsShown = false
    /** So viel verdeckt das offene Aktionsfeld unten (0 = zu) → Pfeil und Straßenname rücken darüber. */
    private var menuCover: CGFloat = 0
    /** Wird bei wenig Platz (kleine iPhones, offene Panels) von hinten nach vorn ausgeblendet. */
    private lazy var optionalButtons: [MapButton] = [favoritesButton, nearbyButton, offlineButton, markersButton, osmButton]
    private let topSpacer = Spacer()
    private var wantsWeatherButton = true
    private var wantsThreeDButton = true
    private var wantsHeadUpButton = false
    private let restStopSigns = RestStopSignsView()
    private lazy var bottomRow = HStack([leftColumn, Spacer(), rightButtons], spacing: 8, alignment: .bottom)
    private let compassButton = CompassButton()
    private lazy var weatherButton = MapButton(symbol: "cloud.sun.fill", accessibility: L("Wetter")) { [weak self] in self?.toggleWeatherPill() }
    private let weatherPill = WeatherPillView()
    private lazy var weatherPillRow = weatherPill.centeredRow()
    private var weatherPillShown = false
    private var weatherLoading = false
    private var weatherLoadedAt = Date.distantPast
    private var weatherNow: (now: RouteWeatherPoint, inOneHour: RouteWeatherPoint)?
    private var weatherFailed = false
    private lazy var threeDButton = MapButton(text: "3D") { [weak self] in self?.model.toggle3D() }
    private lazy var headUpButton = MapButton(text: "HUD", accessibility: L("Head-up-Anzeige")) { [weak self] in self?.showHeadUp() }
    private lazy var musicButton = MapButton(symbol: "music.note", accessibility: L("Musik")) { [weak self] in self?.toggleMiniPlayer() }
    private let miniPlayer = MiniPlayerView()
    private lazy var miniPlayerRow = miniPlayer.centeredRow()
    private var miniPlayerShown = false
    private var wantsMusicButton = true
    private lazy var locateButton = MapButton(symbol: "location.fill") { [weak self] in self?.model.recenter() }
    /** Neues Design: ein Knopf statt der linken Spalte (Favoriten, In der Nähe, Musik, Wetter, Einstellungen …). */
    private lazy var moreButton = MapButton(symbol: "square.grid.2x2.fill", accessibility: L("Mehr")) { [weak self] in self?.showMoreMapMenu() }
    private lazy var etaBanner = EtaShiftBanner(model: model)
    private let roadPill = RoadNamePill()
    private lazy var roadRow = roadPill.centeredRow()
    private lazy var navBottomBar = NavBottomBar(model: model)
    private lazy var routePanel = RoutePanelView(model: model)

    // Schwebend
    private let floatingRoadPill = RoadNamePill()
    private var floatingRoadX: NSLayoutConstraint!
    private var floatingRoadY: NSLayoutConstraint!
    private var floatingRoadWidth: NSLayoutConstraint!
    /** true = unter dem Pfeil (Navigation), false = unten zwischen den Knöpfen. */
    private var floatingRoadUnderPuck = false
    private var floatingRoadCenterY: CGFloat {
        floatingRoadUnderPuck
            ? MapController.puckY(height: view.bounds.height, covered: menuCover) + MapController.puckLabelOffset + 18
            : view.bounds.height - view.safeAreaInsets.bottom - 8 - 24
    }
    private let toastLabel = UILabel()
    private let toastBox = UIView()
    private lazy var toastBottom = toastBox.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -140)

    // Blätter
    private var activeSheet: ActiveSheet?
    private weak var activeSheetController: UIViewController?
    private weak var poiSheet: UIViewController?
    private weak var favoriteSheet: UIViewController?
    private weak var instructionsSheet: UIViewController?
    private var markerDialogShown: String?
    private var alertShown = false
    private var lastParkingMemory: Bool?
    private var lastFavoritesOnMap: Bool?
    private var lastNavigationActive = false

    init(model: AppModel) {
        self.model = model
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var preferredStatusBarStyle: UIStatusBarStyle { Theme.isDark ? .lightContent : .default }

    override func viewDidLoad() {
        super.viewDidLoad()
        applyTheme()
        let map = model.map.makeMapView(engine: settings.mapEngine, dark: Theme.isDark)
        map.frame = view.bounds
        view.addSubview(map)
        mapView = map
        // Glas-Effekt: die Karte ist das, was hinter dem Glas liegt; Glas zählt nur in diesem Bildschirm.
        GlassRenderer.shared.source = map
        GlassRenderer.shared.host = view
        seasonalView.frame = view.bounds
        seasonalView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(seasonalView)

        buildOverlay()
        Changes.observe(self) { [weak self] in self?.refresh() }
        NotificationCenter.default.addObserver(self, selector: #selector(becameActive), name: UIApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(enteredBackground), name: UIApplication.didEnterBackgroundNotification, object: nil)
        let watcher = TouchWatcher(target: nil, action: nil)
        watcher.cancelsTouchesInView = false
        watcher.delaysTouchesBegan = false
        watcher.delaysTouchesEnded = false
        watcher.onTouch = { [weak self] in self?.lastTouch = Date() }
        view.addGestureRecognizer(watcher)
        restTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.checkRestScreen() }
        refresh()
        model.start()
        model.checkSharedInbox()
        showSeasonGreeting()
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        refresh()
    }

    @objc private func becameActive() {
        // Ort aus einer anderen App geteilt, während LumoGo im Hintergrund war; Systemdesign evtl. geändert.
        model.checkSharedInbox()
        refresh()
        showSeasonGreeting()
        // Nach dem Entsperren während der Navigation gleich die Vollbild-Navi (wie Apple Karten).
        if wasInBackground, settings.restScreenOnUnlock { showRestScreen() }
        wasInBackground = false
        lastTouch = Date()
    }

    /** Feiertagsgruß (Weihnachten, Silvester, Neujahr, Ostern, Halloween) einmal am Tag. */
    private func showSeasonGreeting() {
        SeasonalAppIcon.update(enabled: settings.seasonalDecor && settings.seasonalAppIcon)
        guard settings.seasonalDecor, let text = Season.pendingGreeting() else { return }
        model.showToast(text)
    }

    @objc private func enteredBackground() {
        wasInBackground = true
    }

    // MARK: Ruhe-Bildschirm

    private var lastTouch = Date()
    private var wasInBackground = false
    private var restTimer: Timer?

    /** Nach [restScreenSeconds] ohne Tippen während der Navigation auf den Ruhe-Bildschirm wechseln. */
    private func checkRestScreen() {
        let seconds = settings.restScreenSeconds
        guard seconds > 0, model.navigationActive, presentedViewController == nil,
              UIApplication.shared.applicationState == .active,
              Date().timeIntervalSince(lastTouch) >= Double(seconds) else { return }
        showRestScreen()
    }

    private func showRestScreen() {
        guard model.navigationActive, presentedViewController == nil else { return }
        let rest = HeadUpViewController(model: model, style: .rest)
        rest.onClose = { [weak self] in self?.lastTouch = Date() }
        present(rest, animated: true)
    }

    // MARK: Aufbau

    private func buildOverlay() {
        column.axis = .vertical
        column.spacing = 8
        view.addSubview(column)
        column.translatesAutoresizingMaskIntoConstraints = false
        sideColumn.axis = .vertical
        sideColumn.spacing = 8
        sideColumn.isHidden = true
        view.addSubview(sideColumn)
        sideColumn.translatesAutoresizingMaskIntoConstraints = false
        let safe = view.safeAreaLayoutGuide
        columnTrailing = column.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -12)
        columnWidth = column.widthAnchor.constraint(equalToConstant: 300)
        sideConstraints = [
            columnWidth,
            sideColumn.leadingAnchor.constraint(equalTo: column.trailingAnchor, constant: 12),
            sideColumn.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -12),
            sideColumn.topAnchor.constraint(equalTo: safe.topAnchor, constant: 8),
            sideColumn.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -8),
        ]
        NSLayoutConstraint.activate([
            column.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 12),
            column.topAnchor.constraint(equalTo: safe.topAnchor, constant: 8),
            column.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -8),
            columnTrailing,
        ])

        leftButtons.axis = .vertical
        leftButtons.spacing = 10
        for button in [carButton, nearbyButton, favoritesButton, markersButton, offlineButton, osmButton, settingsButton] {
            leftButtons.addArrangedSubview(button)
        }
        leftColumn.axis = .vertical
        leftColumn.spacing = 10
        leftColumn.alignment = .leading
        leftColumn.addArrangedSubview(restStopSigns)
        leftColumn.addArrangedSubview(speedIndicator)
        leftColumn.addArrangedSubview(leftButtons)

        compassButton.onTap = { [weak self] in self?.model.compassTapped() }
        rightButtons.axis = .vertical
        rightButtons.spacing = 10
        for button in [compassButton, moreButton, journeyButton, headUpButton, musicButton, weatherButton, threeDButton, locateButton] { rightButtons.addArrangedSubview(button) }

        jamBanner.onAccept = { [weak self] in self?.model.acceptJamDetour() }
        jamBanner.onDecline = { [weak self] in self?.model.declineJamDetour() }
        parkingBanner.onAccept = { [weak self] in self?.model.acceptParkingOffer($0) }
        parkingBanner.onDecline = { [weak self] in self?.model.declineParkingOffer() }
        arrivalCard.onClose = { [weak self] in self?.model.journey.arrival = nil }
        arrivalCard.onPoster = { [weak self] trip in
            self?.model.journey.arrival = nil
            self?.presentSheet(PosterViewController(trip: trip))
        }
        // Musik und Wetter immer unter der Suchleiste (in der Navigation unter dem Pfeil-Banner).
        for view in columnOrder {
            column.addArrangedSubview(view)
        }
        navActions.isHidden = true
        notePickCard.isHidden = true
        notePickCard.onCancel = { [weak self] in self?.model.notePicking = false }
        notePickCard.onNext = { [weak self] in self?.askNoteText() }
        navActions.onAction = { [weak self] in self?.setNavActions(false) }
        navBottomBar.onMusic = { [weak self] in self?.show(.music) }
        navBottomBar.onWeather = { [weak self] in self?.show(.weather) }
        navBottomBar.onExpand = { [weak self] open in
            guard let self = self else { return }
            // Griff antippen (nil) = umschalten, Wischen = gezielt auf/zu.
            self.setNavActions(open ?? !self.navActionsShown)
        }
        speedIndicator.onSignTap = { [weak self] in
            guard let self = self, self.settings.osmSpeedFix else { return }
            self.model.speedSignTapped()
        }
        navMascot.isHidden = true
        view.addSubview(navMascot)
        navMascot.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            navMascot.trailingAnchor.constraint(equalTo: navBottomBar.trailingAnchor, constant: -22),
            navMascot.bottomAnchor.constraint(equalTo: navBottomBar.topAnchor, constant: 4),
        ])
        notePin.image = Icon.image("mappin", size: 40, weight: .bold, color: Theme.red)
        notePin.isHidden = true
        notePin.isUserInteractionEnabled = false
        view.addSubview(notePin)
        notePin.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            notePin.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            notePin.bottomAnchor.constraint(equalTo: view.centerYAnchor),
        ])
        // Routen-Panel höchstens gut die Hälfte der Höhe, damit die Route auf der Karte sichtbar bleibt.
        routePanel.heightAnchor.constraint(lessThanOrEqualTo: column.heightAnchor, multiplier: 0.55).isActive = true
        // Alles, was nur zeitweise erscheint, startet unsichtbar — sonst stehen beim Start leere Balken da.
        for view in [demoBar, rescueBanner, weatherAheadRow, borderBanner, guideBanner, arrivalCard, journeyButton, wrongWayBanner, parkingBanner, rainRow, hud, miniPlayerRow, weatherPillRow, hazardRow, jamBanner, sunGlareRow, deadReckoningRow, motorwayRow, offlineRow, pickingRow,
                     etaBanner, roadRow, navBottomBar, routePanel, speedIndicator, carButton, compassButton,
                     headUpButton, musicButton, restStopSigns, moreButton] {
            view.isHidden = true
        }

        // Straßenname direkt unter dem Pfeil (die Kamera hält den Pfeil beim Folgen fest).
        view.addSubview(floatingRoadPill)
        floatingRoadPill.translatesAutoresizingMaskIntoConstraints = false
        floatingRoadY = floatingRoadPill.centerYAnchor.constraint(equalTo: view.topAnchor)
        floatingRoadWidth = floatingRoadPill.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, constant: -120)
        floatingRoadX = floatingRoadPill.centerXAnchor.constraint(equalTo: view.centerXAnchor)
        NSLayoutConstraint.activate([
            floatingRoadX,
            floatingRoadWidth,
            floatingRoadY,
        ])
        floatingRoadPill.isHidden = true

        toastBox.backgroundColor = UIColor.black.withAlphaComponent(0.8)
        toastBox.isUserInteractionEnabled = false
        toastLabel.font = Theme.font(.subheadline)
        toastLabel.textColor = .white
        toastLabel.numberOfLines = 0
        toastLabel.textAlignment = .center
        toastBox.addSubview(toastLabel)
        toastLabel.pin(to: toastBox, insets: UIEdgeInsets(top: 10, left: 16, bottom: 10, right: 16))
        view.addSubview(toastBox)
        toastBox.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            toastBox.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            toastBox.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, constant: -40),
            toastBottom,
        ])
        toastBox.isHidden = true
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if columnWidth.constant != navColumnWidth { columnWidth.constant = navColumnWidth }
        model.map.setLeftInset(landscapeInset)
        updateMenuCover()
        model.map.layoutChanged()
        placeFloatingRoad()
        toastBox.layer.cornerRadius = toastBox.bounds.height / 2
        // Breitenvorgabe für den mehrzeiligen Text (sonst unter iOS 12 ein Buchstabe je Zeile).
        let toastWidth = view.bounds.width - 40 - 32
        if toastWidth > 0, toastLabel.preferredMaxLayoutWidth != toastWidth { toastLabel.preferredMaxLayoutWidth = toastWidth }
        fitButtons()
        reportRouteOverlay()
        GlassRenderer.shared.surfacesMoved()
    }

    // MARK: Querformat

    /** iPhone quer während der Navigation. */
    private var landscapeNav: Bool { traitCollection.verticalSizeClass == .compact && model.navigationActive }

    private var safeWidth: CGFloat { view.bounds.width - view.safeAreaInsets.left - view.safeAreaInsets.right }

    /** Breite der Navi-Spalte (gleiche Rechnung wie in der iOS-16-Version). */
    private var navColumnWidth: CGFloat { min(400, max(300, safeWidth * 0.42)) }

    /** So weit rückt die Kartenmitte nach rechts, damit der Pfeil neben der Navi-Spalte steht. */
    private var landscapeInset: CGFloat { landscapeApplied ? navColumnWidth + 12 : 0 }

    /** Zwischen Hoch- und Querformat-Aufteilung wechseln (nur bei Änderung). */
    private func applyNavLayout() {
        let on = landscapeNav
        guard on != landscapeApplied else { return }
        landscapeApplied = on
        // Offenes Aktionsfeld schließen — es ist für das andere Format gebaut.
        navActionsShown = false
        navActions.isHidden = true
        sideRow.isHidden = false
        speedIndicator.sideBySide = on
        // Rast- und Tanksymbole: im Hochformat über dem Tempo, im Querformat rechts daneben.
        restStopSigns.horizontal = on
        leftColumn.axis = on ? .horizontal : .vertical
        leftColumn.alignment = on ? .bottom : .leading
        leftColumn.removeArrangedSubview(restStopSigns)
        leftColumn.insertArrangedSubview(restStopSigns, at: on ? 1 : 0)
        if on {
            for item in sideRows {
                column.removeArrangedSubview(item)
                sideColumn.addArrangedSubview(item)
            }
            bottomRow.removeArrangedSubview(rightButtons)
            sideButtons.addArrangedSubview(rightButtons)
            columnTrailing.isActive = false
            NSLayoutConstraint.activate(sideConstraints)
        } else {
            for (index, item) in columnOrder.enumerated() where !column.arrangedSubviews.contains(item) {
                sideColumn.removeArrangedSubview(item)
                column.insertArrangedSubview(item, at: index)
            }
            sideButtons.removeArrangedSubview(rightButtons)
            bottomRow.addArrangedSubview(rightButtons)
            NSLayoutConstraint.deactivate(sideConstraints)
            columnTrailing.isActive = true
        }
        sideColumn.isHidden = !on
    }

    /** „Neues Widget-Design“: Musik und Wetter sitzen während der Navigation in der unteren Leiste. */
    private var widgetsInBar: Bool { settings.barWidgets && model.navigationActive }

    /** Höhe von Aktionsfeld (und im Hochformat Leiste) samt Abständen und unterem Rand. */
    private func updateMenuCover() {
        var cover: CGFloat = 0
        if navActionsShown {
            let host = landscapeApplied ? sideColumn : column
            let parts: [UIView] = landscapeApplied ? [navActions] : [navActions, navBottomBar]
            for part in parts {
                cover += 8 + part.systemLayoutSizeFitting(CGSize(width: host.bounds.width, height: 0),
                                                          withHorizontalFittingPriority: .required,
                                                          verticalFittingPriority: .fittingSizeLevel).height
            }
            cover += view.safeAreaInsets.bottom
        } else if widgetsInBar, !landscapeApplied {
            // Mit Musikzeile ist die Leiste höher: Der Straßenname unter dem Pfeil bleibt darüber.
            cover = 8 + view.safeAreaInsets.bottom
                + navBottomBar.systemLayoutSizeFitting(CGSize(width: column.bounds.width, height: 0),
                                                       withHorizontalFittingPriority: .required,
                                                       verticalFittingPriority: .fittingSizeLevel).height
        }
        menuCover = cover
        model.map.setCovered(cover)
    }

    /** Straßenname: Mitte und Breite des freien Kartenbereichs, unter dem Pfeil bzw. am unteren Rand. */
    private func placeFloatingRoad() {
        floatingRoadX.constant = landscapeInset / 2
        floatingRoadY.constant = floatingRoadCenterY
        guard landscapeApplied else {
            floatingRoadWidth.constant = floatingRoadUnderPuck ? -120 : -180
            return
        }
        // Zwischen Navi-Spalte links und Knöpfen (48 pt) rechts, mittig zum Pfeil.
        let x = view.bounds.width / 2 + landscapeInset / 2
        let left = x - (view.safeAreaInsets.left + 12 + navColumnWidth + 8)
        let right = view.bounds.width - x - (view.safeAreaInsets.right + 12 + 48 + 8)
        floatingRoadWidth.constant = max(100, 2 * min(left, right)) - view.bounds.width
    }

    /** Unterkante der oberen Karten und Oberkante des Routen-Panels → freier Bereich für das Einpassen der Route. */
    private func reportRouteOverlay() {
        guard !routePanel.isHidden else { return }
        var top: CGFloat = 0
        for item in column.arrangedSubviews {
            if item === topSpacer { break }
            if !item.isHidden { top = max(top, item.convert(item.bounds, to: view).maxY) }
        }
        let bottom = view.bounds.height - routePanel.convert(routePanel.bounds, to: view).minY
        model.setRouteOverlay(top: top > 0 ? top : nil, bottom: bottom > 0 ? bottom : nil)
    }

    /**
     * Auf kleinen iPhones (z. B. iPhone 6/7/8, 667 pt) passen Tempo-Anzeige + sechs Knöpfe nicht neben
     * Suchliste oder Routen-Panel — Auto Layout würde dann Ansichten übereinanderschieben. Deshalb
     * nur so viele der weniger wichtigen Knöpfe zeigen, wie Platz ist.
     */
    private func fitButtons() {
        // Im Querformat stehen die Knöpfe in der rechten Spalte.
        let host = landscapeApplied ? sideColumn : column
        let buttonRow = landscapeApplied ? sideRow : bottomRow
        let spacer = landscapeApplied ? sideSpacer : topSpacer
        let width = host.bounds.width
        guard width > 0 else { return }
        func height(_ view: UIView) -> CGFloat {
            view.systemLayoutSizeFitting(CGSize(width: width, height: 0),
                                         withHorizontalFittingPriority: .required,
                                         verticalFittingPriority: .fittingSizeLevel).height
        }
        let others = host.arrangedSubviews.filter { !$0.isHidden && $0 !== buttonRow && $0 !== spacer }
        // Abstände: zwischen allen sichtbaren Teilen der Spalte (inkl. Zwischenraum und unterer Reihe).
        // Das Routen-Panel ist auf 55 % begrenzt (Inhalt scrollt) — mit dieser Höhe rechnen.
        let used = others.reduce(0) { $0 + ($1 === routePanel ? min(height($1), host.bounds.height * 0.55) : height($1)) }
            + host.spacing * CGFloat(others.count + 1)
        let rowHeight = host.bounds.height - used
        let slot: CGFloat = 48 + leftButtons.spacing

        // Rast- und Tanksymbole links: so viele, wie über dem Tempo Platz haben (im Querformat daneben).
        let speedHeight = speedIndicator.isHidden ? 0 : height(speedIndicator) + leftColumn.spacing
        restStopSigns.availableHeight = landscapeApplied ? .greatestFiniteMagnitude : max(0, rowHeight - speedHeight)

        // Rechts: Kompass + Standort immer, dann HUD (Navigation), 3D, zuletzt Wetter.
        let rightEssentials: [UIView] = [compassButton, moreButton, journeyButton, locateButton]
        let rightFixed = rightEssentials.filter { !$0.isHidden }.count
        var rightRoom = Int(((rowHeight + rightButtons.spacing) / slot).rounded(.down)) - rightFixed
        let showHeadUp = wantsHeadUpButton && rightRoom > 0
        if showHeadUp { rightRoom -= 1 }
        if headUpButton.isHidden == showHeadUp { headUpButton.isHidden = !showHeadUp }
        let showMusic = wantsMusicButton && rightRoom > 0
        if showMusic { rightRoom -= 1 }
        if musicButton.isHidden == showMusic { musicButton.isHidden = !showMusic }
        let showThreeD = wantsThreeDButton && rightRoom > 0
        if showThreeD { rightRoom -= 1 }
        let showWeather = wantsWeatherButton && rightRoom > 0
        if threeDButton.isHidden == showThreeD { threeDButton.isHidden = !showThreeD }
        if weatherButton.isHidden == showWeather { weatherButton.isHidden = !showWeather }

        guard !leftButtons.isHidden else { return }
        var available = rowHeight
        if !speedIndicator.isHidden { available -= height(speedIndicator) + leftColumn.spacing }
        let fixed = [carButton, settingsButton].filter { !$0.isHidden }.count
        let fits = Int(((available + leftButtons.spacing) / slot).rounded(.down)) - fixed
        let shown = max(0, min(optionalButtons.count, fits))
        let osmEnabled = settings.osmReport || settings.osmNotesOnMap || settings.osmSpeedFix
        for (index, button) in optionalButtons.enumerated() {
            let hide = index >= shown || (button === osmButton && !osmEnabled)
            if button.isHidden != hide { button.isHidden = hide }
        }
    }

    // MARK: Design

    private func applyTheme() {
        var systemDark = false
        if #available(iOS 13.0, *) { systemDark = UIScreen.main.traitCollection.userInterfaceStyle == .dark }
        let dark = settings.mapTheme.forcedDark ?? systemDark
        Theme.update(dark: dark,
                     tint: UIColor(hex: settings.textTintHex(dark: dark)),
                     accent: settings.accent,
                     buttonText: settings.buttonText)
        if let window = view.window {
            window.tintColor = Theme.tint
            if #available(iOS 13.0, *) { window.overrideUserInterfaceStyle = dark ? .dark : .light }
        }
        setNeedsStatusBarAppearanceUpdate()
    }

    // MARK: Aktualisieren

    /** Pfeil steht fest unten im Bild → Namensleiste direkt darunter; sonst über der Ankunftsleiste. */
    private var roadNameUnderPuck: Bool { settings.navPuckLow && model.followEnabled }

    /** Namensleiste ohne Navigation: nur solange die Karte dem Pfeil folgt. */
    private var freeRoadName: String? {
        guard !model.navigationActive, !model.notePicking, settings.roadNameFreeMode, model.followEnabled, model.waypoints.isEmpty,
              !model.showSearchResults else { return nil }
        return model.freeRoadName
    }

    /** Kompass nur in der drehbaren Karte: frei bei gedrehter Karte, in der Navigation immer. */
    private var showCompass: Bool {
        settings.showCompassButton && model.mapRotatable &&
            (model.navigationActive || abs(model.mapDirection) >= 1 && abs(model.mapDirection - 360) >= 1)
    }

    /** Zuletzt angewandter Schalter fürs Homescreen-Symbol (nur bei Änderung neu setzen). */
    private var seasonIconOn: Bool?

    func refresh() {
        let iconOn = settings.seasonalDecor && settings.seasonalAppIcon
        if seasonIconOn != nil, seasonIconOn != iconOn { SeasonalAppIcon.update(enabled: iconOn) }
        seasonIconOn = iconOn
        guard isViewLoaded else { return }
        applyTheme()
        GlassRenderer.shared.configure(GlassConfig(settings))
        // Bildrate der Karte (wählbar, mit und ohne Glas; mit Glas: 30 = volle Glas-Qualität).
        model.map.framesPerSecond = settings.glassFps
        model.map.setStyle(engine: settings.mapEngine, dark: Theme.isDark)
        model.map.apply(MapAppearance(
            emphasizeStreetNames: settings.emphasizeStreetNames,
            widerMotorways: settings.widerMotorways,
            // iPhone 6/6s schaffen 60 fps mit 3D-Gebäuden nicht gleichmäßig → dort bei 60 fps ohne.
            buildings3D: settings.buildings3D && !(settings.glassFps >= 60 && GlassDevice.detected.isLowEnd),
            busStops: settings.busStops,
            railStops: settings.railStops,
            routeColor: settings.routeHex,
            puckColor: settings.puckHex,
            osmRotatable: settings.osmRotatable
        ))

        let nav = model.navigationActive
        let animate = nav != lastNavigationActive
        lastNavigationActive = nav
        let changes = { self.updateOverlay(nav: nav) }
        if animate {
            UIView.transition(with: column, duration: 0.2, options: [.transitionCrossDissolve, .allowUserInteraction], animations: changes)
        } else {
            changes()
        }
        updateFloating(nav: nav)
        updateToast()
        view.setNeedsLayout()
        handleSettingChanges()
        handleSheets()
    }

    private func updateOverlay(nav: Bool) {
        applyNavLayout()
        hud.isHidden = !nav
        if nav { hud.update(model, settings, narrow: landscapeApplied) }

        if nav, let hazard = model.hazardAhead {
            hazardPill.update(hazard, settings: settings)
            hazardRow.setVisible(true)
        } else {
            hazardRow.setVisible(false)
        }
        if nav, let offer = model.jamDetourOffer {
            jamBanner.update(offer, settings: settings)
            jamBanner.setVisible(true)
        } else {
            jamBanner.setVisible(false)
        }
        wrongWayBanner.setVisible(model.wrongWay)
        updateCompanions(nav: nav)
        if nav, let offer = model.parkingOffer {
            parkingBanner.update(offer)
            parkingBanner.setVisible(true)
        } else {
            parkingBanner.setVisible(false)
        }
        if settings.rainRadar, model.rainRadarTime != nil || model.rainRadarLoading {
            // Quellenangabe ist Pflicht (Geodaten des Deutschen Wetterdienstes).
            rainPill.set(model.rainRadarTime.map { L("Regen %@ · Quelle: Deutscher Wetterdienst", Fmt.time($0)) } ?? L("Regenradar lädt …"),
                         icon: "cloud.rain.fill", font: Theme.font(.caption2, .semibold), color: Theme.label, fill: Theme.groupedCell)
            rainRow.setVisible(true)
        } else {
            rainRow.setVisible(false)
        }
        if nav, model.sunGlare {
            sunGlarePill.set(L("Tief stehende Sonne – Blendgefahr"), icon: "sun.max.fill",
                             font: Theme.font(.footnote, .semibold), color: .black,
                             fill: UIColor(red: 1, green: 0.72, blue: 0.2, alpha: 1))
            sunGlareRow.setVisible(true)
        } else {
            sunGlareRow.setVisible(false)
        }
        if nav, let reckoning = model.deadReckoning {
            deadReckoningPill.set(reckoning.inTunnel ? L("Tunnel – Position geschätzt") : L("Kein GPS – Position geschätzt"),
                                  icon: reckoning.inTunnel ? "road.lanes" : "location.slash.fill",
                                  font: Theme.font(.footnote, .semibold), color: settings.hudText,
                                  fill: settings.hudBackground.withAlphaComponent(CGFloat(settings.hudOpacity)))
            deadReckoningRow.setVisible(true)
        } else {
            deadReckoningRow.setVisible(false)
        }
        if nav, !model.motorwayAhead.isEmpty {
            motorwayBar.update(model.motorwayAhead, settings: settings)
            motorwayRow.setHidden(false, animated: true)
        } else {
            motorwayRow.setHidden(true, animated: true)
        }

        searchPanel.isHidden = nav
        if !nav { searchPanel.refresh() }
        seasonalView.set(settings.seasonalDecor && settings.seasonalMapParticles && !nav ? Season.current() : nil)
        let showMascot = nav && settings.seasonalDecor && settings.seasonalNavMascot
        if showMascot, navMascot.mascot != Season.current().mascot {
            navMascot.mascot = Season.current().mascot
            navMascot.invalidateIntrinsicContentSize()
        }
        if navMascot.isHidden == showMascot { navMascot.isHidden = !showMascot }
        let offline = settings.offlineMapsOnly || settings.fullyOffline
        offlineRow.isHidden = nav || !offline
        if offline {
            offlinePill.set(settings.fullyOffline ? L("Komplett offline") : L("Nur Offline-Karten"), icon: "wifi.slash",
                            font: Theme.font(.caption1, .semibold), color: Theme.label)
        }
        pickingRow.isHidden = nav || !model.pickingFavoriteLocation
        let picking = model.notePicking && !nav
        notePin.isHidden = !picking
        notePickCard.isHidden = !picking
        if model.pickingFavoriteLocation {
            pickingPill.set(L("Lange auf die Karte drücken, um den Favoriten zu setzen"), icon: "hand.tap",
                            font: Theme.font(.footnote), color: Theme.label)
        }

        // Unten links: Tempo + Knöpfe (frei) bzw. nur Tempo (Navigation).
        speedIndicator.update(model, settings)
        if nav {
            leftButtons.isHidden = true
            speedIndicator.isHidden = !(settings.showSpeedLimit || settings.showCurrentSpeed) || !speedIndicator.hasContent
        } else {
            // Neues Design: die linke Spalte steckt im „Mehr“-Knopf rechts.
            leftButtons.isHidden = settings.newDesign
            speedIndicator.isHidden = !(settings.showCurrentSpeed && settings.speedInFreeMode && model.speedKmh != nil)
        }
        let compactDesign = settings.newDesign && !nav
        if moreButton.isHidden == compactDesign { moreButton.isHidden = !compactDesign }
        let showCar = settings.parkingMemory && model.parkedCar != nil
        if carButton.isHidden == showCar { carButton.isHidden = !showCar }

        compassButton.setHidden(!showCompass, animated: true)
        compassButton.set(direction: model.mapDirection, northUp: model.northUpNavigation)
        let inBar = widgetsInBar
        // Mit Musikzeile ist die Leiste höher.
        toastBottom.constant = inBar ? -165 : -140
        wantsWeatherButton = settings.weatherButton && !compactDesign && !navActionsShown
        wantsThreeDButton = settings.mapEngine.supports3D
        // Offenes Aktionsfeld: HUD, Musik und Wetter stehen dort, rechts bleibt die Karte frei.
        wantsHeadUpButton = nav && !navActionsShown
        // Auch im Neuen Widget-Design: Die Knöpfe blenden Musik und Wetter in der Leiste aus und ein (Nutzerwunsch).
        wantsMusicButton = settings.musicButton && !compactDesign && !navActionsShown
        if miniPlayerShown, !settings.musicButton { miniPlayerShown = false }
        if miniPlayerShown {
            miniPlayer.update(MusicControl.shared.nowPlaying, skipSeconds: settings.musicSkipSeconds,
                              access: MusicControl.shared.accessStatus)
        }
        let showMiniPlayer = miniPlayerShown && !inBar
        if miniPlayerRow.isHidden == showMiniPlayer { miniPlayerRow.setVisible(showMiniPlayer) }
        if weatherPillShown, !settings.weatherButton { weatherPillShown = false }
        let barWeather = inBar && settings.weatherButton && settings.barWeatherShown
        if weatherPillShown || barWeather { updateWeatherPill() }
        let showWeatherPill = weatherPillShown && !inBar
        if weatherPillRow.isHidden == showWeatherPill { weatherPillRow.setVisible(showWeatherPill) }
        if nav, !model.restStopsAhead.isEmpty {
            restStopSigns.update(model.restStopsAhead, settings: settings)
            restStopSigns.setHidden(false, animated: true)
        } else {
            restStopSigns.setHidden(true, animated: true)
        }
        threeDButton.set(symbol: nil, text: model.is3DEnabled ? "2D" : "3D")
        locateButton.isHidden = model.followEnabled

        if nav, let newEta = model.etaShiftedTo {
            etaBanner.update(newEta: newEta, settings: settings)
            etaBanner.setHidden(false, animated: true)
        } else {
            etaBanner.setHidden(true, animated: true)
        }
        // Im Querformat steht der Name immer frei über der Karte (updateFloating).
        if nav, !landscapeApplied, !roadNameUnderPuck, let road = model.hud.roadName {
            roadPill.update(name: road, settings: settings)
            roadRow.setVisible(true)
        } else {
            roadRow.setVisible(false)
        }
        navBottomBar.isHidden = !nav
        if nav {
            navBottomBar.update(model, settings)
            // Nicht mitten in der Fahrt nach dem Zugriff fragen (das macht der Schalter bzw. der große Player).
            let showMusic = inBar && settings.musicButton && settings.barMusicShown && MusicControl.shared.accessStatus == .authorized
            if showMusic { MusicControl.shared.startObserving() }
            navBottomBar.updateWidgets(weather: weatherNow?.now, showWeather: barWeather,
                                       music: showMusic ? MusicControl.shared.nowPlaying : nil, settings: settings)
        }
        navBottomBar.setGrip(nav && settings.newDesign, color: settings.hudText)
        if !(nav && settings.newDesign), navActionsShown { setNavActions(false) }
        routePanel.isHidden = nav || model.waypoints.isEmpty || picking
        if !routePanel.isHidden { routePanel.refresh() }
    }

    private func updateCompanions(nav: Bool) {
        if let demo = model.demoDrive { demoBar.update(demo) }
        demoBar.setVisible(model.demoDrive != nil)
        rescueBanner.setVisible(nav && model.rescueLane)
        if nav, settings.weatherWarningsBanner, let ahead = model.weatherAhead {
            weatherAheadPill.update(ahead)
            weatherAheadRow.setVisible(true)
        } else {
            weatherAheadRow.setVisible(false)
        }
        if let sign = model.journey.border { borderBanner.update(sign, settings: settings) }
        borderBanner.setVisible(model.journey.border != nil)
        if let story = model.guide.current { guideBanner.update(story, speaking: model.guide.speaking) }
        guideBanner.setVisible(model.guide.current != nil)
        if !nav, let arrival = model.journey.arrival {
            arrivalCard.update(arrival, showPoster: settings.tripPoster)
            arrivalCard.setVisible(true)
        } else {
            arrivalCard.setVisible(false)
        }
        // Klassisches Design: eigener Knopf; im neuen stecken die Einträge im „Mehr“-Knopf und im Aktionsfeld.
        let showJourney = !settings.newDesign && (nav || settings.travelGuide)
        if journeyButton.isHidden == showJourney { journeyButton.isHidden = !showJourney }
    }

    private func showJourneyMenu() {
        presentActionSheet(makeMenu(JourneyMenu.all(model)), from: journeyButton)
    }

    private func updateFloating(nav: Bool) {
        var name: String?
        // Offenes Aktionsfeld im Querformat: Name nur unter dem Pfeil (rückt mit nach oben), am Rand läge er darüber.
        if nav, roadNameUnderPuck || landscapeApplied && !navActionsShown, let road = model.hud.roadName {
            name = road
            floatingRoadUnderPuck = roadNameUnderPuck
        } else if let road = freeRoadName {
            name = road
            // Ohne Navigation steht der Pfeil in der Bildmitte — das Schild dort störte (Nutzermeldung).
            floatingRoadUnderPuck = false
        }
        if let name = name {
            floatingRoadPill.update(name: name, settings: settings)
            placeFloatingRoad()
        }
        floatingRoadPill.setVisible(name != nil)
    }

    private func updateToast() {
        if let toast = model.toast {
            toastLabel.text = toast
            toastBox.setVisible(true)
        } else {
            toastBox.setVisible(false)
        }
    }

    private func handleSettingChanges() {
        if let last = lastParkingMemory, last != settings.parkingMemory { model.parkingSettingChanged() }
        lastParkingMemory = settings.parkingMemory
        if let last = lastFavoritesOnMap, last != settings.favoritesOnMap { model.refreshFavoriteMarkers() }
        lastFavoritesOnMap = settings.favoritesOnMap
        if let last = lastRainRadar, last != settings.rainRadar { model.rainRadarSettingChanged() }
        lastRainRadar = settings.rainRadar
        let rainArea = "\(settings.rainRadarGermany)|\(settings.rainRadarRadius)"
        if let last = lastRainArea, last != rainArea { model.rainRadarAreaChanged() }
        lastRainArea = rainArea
        let guideKey = "\(settings.travelGuide)|\(settings.voiceEnabled)"
        if let last = lastGuideKey, last != guideKey { model.guide.settingsChanged() }
        lastGuideKey = guideKey
        let notesKey = "\(settings.osmNotesOnMap)"
        if let last = lastNotesKey, last != notesKey { model.reloadOsmNotes() }
        lastNotesKey = notesKey
    }

    // MARK: Blätter

    /** Wetter-Knopf: Wetter-Pille unter der Navigationsleiste ein-/ausblenden (Route bleibt sichtbar). */
    /** Menü des „Mehr“-Knopfs (neues Design). */
    private func showMoreMapMenu() {
        let menu = makeMenu([
            menuAction(L("Favoriten & Routen")) { [weak self] in self?.show(.favorites) },
            menuAction(L("In der Nähe")) { [weak self] in self?.show(.nearby) },
            menuAction(L("Markierungen")) { [weak self] in self?.show(.markers) },
            settings.parkingMemory && model.parkedCar != nil ? menuAction(L("Mein Auto")) { [weak self] in self?.show(.parking) } : nil,
            settings.musicButton ? menuAction(miniPlayerShown ? L("Musik ausblenden") : L("Musik")) { [weak self] in self?.toggleMiniPlayer() } : nil,
            menuAction(settings.rainRadar ? L("Regenradar ausblenden") : L("Regenradar")) { [weak self] in self?.settings.rainRadar.toggle() },
            settings.weatherButton ? menuAction(weatherPillShown ? L("Wetter ausblenden") : L("Wetter")) { [weak self] in self?.toggleWeatherPill() } : nil,
            menuAction(L("Reiseführer")) { [weak self] in self?.show(.guide) },
            settings.plateGame ? menuAction(L("Kennzeichen-Spiel")) { [weak self] in self?.show(.plates) } : nil,
            menuAction(L("Offline-Karten")) { [weak self] in self?.show(.offline) },
            settings.osmReport || settings.osmNotesOnMap || settings.osmSpeedFix
                ? menuAction("OpenStreetMap") { [weak self] in self?.show(.osm) } : nil,
            menuAction(L("Einstellungen")) { [weak self] in self?.show(.settings) },
        ])
        presentActionSheet(menu, from: moreButton)
    }

    // MARK: OpenStreetMap

    /** „Kartenfehler melden“: Text abfragen und den Hinweis an der Kartenmitte senden. */
    private func askNoteText() {
        let message = OsmAccount.shared.isLoggedIn() ? L("Wird unter deinem OSM-Namen veröffentlicht.")
                                                      : L("Wird anonym und öffentlich auf openstreetmap.org veröffentlicht.")
        askText(L("Was stimmt hier nicht?"), message: message, placeholder: L("z. B. Straße gesperrt"), action: L("Melden")) { [weak self] text in
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.count >= 3 else { return }
            self?.model.sendNote(text: trimmed) { _ in }
        }
    }

    /** Aktionsfeld über der Navi-Leiste (neues Design) auf- oder zuklappen. */
    private func setNavActions(_ open: Bool) {
        if open {
            navActions.set(report: navReportActions(), more: navMoreActions(), settings: settings)
        }
        navActionsShown = open
        navActions.setHidden(!open, animated: true)
        // Querformat: Die Knöpfe weichen solange, damit über dem Feld Karte frei bleibt.
        if landscapeApplied { sideRow.isHidden = open }
        // Knöpfe rechts, Pfeil und Straßenname an die neue freie Fläche anpassen.
        refresh()
    }

    private func navReportActions() -> [NavActionsPanel.Action] {
        // In der Probefahrt gibt es nichts zu melden, die Orte wären falsch.
        guard model.demoDrive == nil else { return [] }
        var list = [
            NavActionsPanel.Action(title: L("Blitzer"), symbol: "camera.fill", tint: Theme.red) { [weak self] in _ = self?.model.addMarker(.speedCamera) },
            NavActionsPanel.Action(title: L("Baustelle"), symbol: "hammer.fill", tint: SysColor.orange) { [weak self] in _ = self?.model.addMarker(.roadworks) },
            NavActionsPanel.Action(title: L("Gefahr"), symbol: "exclamationmark.triangle.fill", tint: SysColor.yellow) { [weak self] in _ = self?.model.addMarker(.danger) },
            NavActionsPanel.Action(title: L("Kartenfehler"), spoken: L("Kartenfehler merken"), symbol: "exclamationmark.bubble.fill", tint: SysColor.teal) { [weak self] in
                _ = self?.model.addMarker(.note, note: L("Kartenfehler – später melden"))
            },
        ]
        if settings.osmSpeedFix, model.speedLimit != nil {
            list.append(NavActionsPanel.Action(title: L("Tempolimit"), spoken: L("Tempolimit falsch"), symbol: "gauge.medium", tint: Theme.red) { [weak self] in
                self?.model.speedSignTapped()
            })
        }
        return list
    }

    private func navMoreActions() -> [NavActionsPanel.Action] {
        var list = [
            NavActionsPanel.Action(title: settings.voiceEnabled ? L("Ansagen aus") : L("Ansagen an"),
                                   symbol: settings.voiceEnabled ? "speaker.slash.fill" : "speaker.wave.2.fill", tint: SysColor.purple) { [weak self] in
                guard let self = self else { return }
                self.settings.voiceEnabled.toggle()
            },
            NavActionsPanel.Action(title: L("Head-up"), symbol: "rectangle.on.rectangle", tint: SysColor.green) { [weak self] in self?.showHeadUp() },
        ]
        if settings.musicButton {
            list.append(NavActionsPanel.Action(title: L("Musik"), symbol: "music.note", tint: SysColor.pink) { [weak self] in self?.toggleMiniPlayer() })
        }
        if settings.weatherButton {
            list.append(NavActionsPanel.Action(title: L("Wetter"), symbol: "cloud.sun.fill", tint: SysColor.cyan) { [weak self] in self?.toggleWeatherPill() })
        }
        if settings.travelGuide {
            list.append(NavActionsPanel.Action(title: L("Geschichte"), symbol: "headphones", tint: SysColor.orange) { [weak self] in self?.model.tellSomething() })
        }
        if settings.kidsView {
            list.append(NavActionsPanel.Action(title: L("Wann da?"), symbol: "face.smiling", tint: SysColor.yellow) { [weak self] in self?.show(.kids) })
        }
        if settings.plateGame {
            list.append(NavActionsPanel.Action(title: L("Kennzeichen"), symbol: "rectangle.and.text.magnifyingglass", tint: SysColor.indigo) { [weak self] in
                self?.show(.plates)
            })
        }
        if settings.fuelPlanner, settings.routingProfile == .car {
            list.append(NavActionsPanel.Action(title: L("Tankplaner"), symbol: "fuelpump.fill", tint: SysColor.blue) { [weak self] in self?.show(.fuelPlan) })
        }
        if settings.breakPlanner, model.activeTour == nil {
            list.append(NavActionsPanel.Action(title: L("Pausenplaner"), symbol: "cup.and.saucer.fill", tint: SysColor.brown) { [weak self] in self?.show(.breakPlan) })
        }
        return list
    }

    private func toggleWeatherPill() {
        if widgetsInBar {
            settings.barWeatherShown.toggle()
            refresh()
            return
        }
        weatherPillShown.toggle()
        if weatherPillShown {
            weatherPill.onOpen = { [weak self] in self?.show(.weather) }
            weatherLoadedAt = .distantPast
        }
        refresh()
    }

    /** Pille aktualisieren; das Wetter wird beim Einblenden und danach höchstens alle 10 Minuten neu geholt. */
    private func updateWeatherPill() {
        if let weather = weatherNow {
            weatherPill.update(now: weather.now, inOneHour: weather.inOneHour, route: model.routeWeather, navigating: model.navigationActive)
        } else if weatherFailed {
            weatherPill.showError()
        }
        guard !weatherLoading, Date().timeIntervalSince(weatherLoadedAt) > (weatherFailed ? 30 : 600),
              let position = model.currentPosition else { return }
        weatherLoading = true
        Job.run { [weak self] in
            let result = Result { try WeatherClient.here(position) }
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.weatherLoading = false
                self.weatherLoadedAt = Date()
                switch result {
                case .success(let value): self.weatherNow = value; self.weatherFailed = false
                case .failure: self.weatherFailed = self.weatherNow == nil
                }
                self.refresh()
            }
        }
    }

    /** Musik-Knopf: Mini-Player unter der Navigationsleiste ein-/ausblenden (Route bleibt sichtbar). */
    private func toggleMiniPlayer() {
        // Neues Widget-Design: Zeile in der Leiste aus-/einblenden; läuft nichts, gleich den großen Player öffnen.
        if widgetsInBar {
            if MusicControl.shared.toggleBarRow(settings) { show(.music) }
            refresh()
            return
        }
        miniPlayerShown.toggle()
        if miniPlayerShown {
            miniPlayer.onOpen = { [weak self] in self?.show(.music) }
            miniPlayer.onMenu = { [weak self] source in self?.showMusicMenu(from: source) }
            MusicControl.shared.requestAccess { [weak self] _ in self?.refresh() }
        }
        refresh()
    }

    /** Dropdown am Zahnrad des Mini-Players (Sekunden, großer Player). */
    private func showMusicMenu(from source: UIView) {
        guard presentedViewController == nil else { return }
        let menu = MusicMenuViewController(settings: settings)
        menu.onOpenPlayer = { [weak self] in self?.show(.music) }
        if let popover = menu.popoverPresentationController {
            popover.sourceView = source
            popover.sourceRect = source.bounds
            popover.permittedArrowDirections = [.up, .down]
            popover.delegate = self
        }
        present(menu, animated: true)
    }

    private func showHeadUp() {
        guard model.navigationActive, presentedViewController == nil else { return }
        present(HeadUpViewController(model: model), animated: true)
    }

    private func handleSheets() {
        // Deep Link / Kurzbefehl: `.some(nil)` = alle Blätter schließen.
        if let request = model.requestedSheet {
            model.requestedSheet = nil
            if let sheet = request {
                show(sheet)
            } else {
                dismissAllSheets()
            }
        }

        if model.poiSelection != nil, poiSheet == nil {
            let controller = PoiDetailViewController(model: model)
            poiSheet = controller
            presentSheet(controller, detents: [.medium, .large]) { [weak self] in
                self?.model.poiSelection = nil
            }
        } else if model.poiSelection == nil, let sheet = poiSheet, !sheet.isBeingDismissed {
            sheet.navigationController?.dismiss(animated: true)
            poiSheet = nil
        }

        if let note = model.selectedNote, noteSheet == nil {
            let controller = NoteViewController(model: model, note: note)
            noteSheet = controller
            presentSheet(controller, detents: [.medium, .large]) { [weak self] in
                self?.model.selectedNote = nil
            }
        }

        if let fix = model.speedFixEditor, speedFixSheet == nil {
            let controller = SpeedFixViewController(model: model, fix: fix)
            speedFixSheet = controller
            presentSheet(controller, detents: [.large]) { [weak self] in
                self?.model.speedFixEditor = nil
            }
        }

        if let pending = model.pendingFavorite, favoriteSheet == nil {
            let controller = FavoriteNameViewController(model: model, pending: pending)
            favoriteSheet = controller
            presentSheet(controller, detents: [.medium]) { [weak self] in
                self?.model.pendingFavorite = nil
            }
        }

        if model.showInstructions, instructionsSheet == nil {
            let controller = InstructionsViewController(instructions: model.instructions, route: model.lastRoute)
            instructionsSheet = controller
            presentSheet(controller, detents: [.medium, .large]) { [weak self] in
                self?.model.showInstructions = false
            }
        }

        if let marker = model.selectedMarker, markerDialogShown != marker.id {
            markerDialogShown = marker.id
            let menu = UIAlertController(title: marker.title, message: marker.kind.label, preferredStyle: .actionSheet)
            menu.addAction(menuAction(L("Hierhin navigieren")) { [weak self] in
                self?.model.selectedMarker = nil
                self?.model.navigateNow(to: Favorite(id: marker.id, name: marker.title, point: marker.point, isHome: false))
            })
            menu.addAction(menuAction(L("Markierung löschen"), destructive: true) { [weak self] in
                self?.model.selectedMarker = nil
                self?.model.removeMarker(id: marker.id)
            })
            menu.addAction(UIAlertAction(title: L("Abbrechen"), style: .cancel) { [weak self] _ in
                self?.model.selectedMarker = nil
            })
            presentActionSheet(menu)
        } else if model.selectedMarker == nil {
            markerDialogShown = nil
        }

        if let message = model.alertMessage, !alertShown {
            alertShown = true
            showAlert(L("Hinweis"), message: message) { [weak self] in
                self?.alertShown = false
                self?.model.alertMessage = nil
            }
        }
    }

    func show(_ sheet: ActiveSheet) {
        view.endEditing(true)
        if let current = activeSheetController, current.presentingViewController != nil {
            current.dismiss(animated: true) { [weak self] in self?.present(sheet) }
            return
        }
        if presentedViewController != nil {
            dismiss(animated: true) { [weak self] in self?.present(sheet) }
            return
        }
        present(sheet)
    }

    private func dismissAllSheets() {
        if presentedViewController != nil { dismiss(animated: true) }
    }

    private func present(_ sheet: ActiveSheet) {
        let controller: UIViewController
        var detents: [SheetDetent] = [.large]
        switch sheet {
        case .settings: controller = SettingsViewController(model: model, openTrips: { [weak self] in self?.show(.trips) })
        case .favorites: controller = FavoritesViewController(model: model)
        case .nearby: controller = NearbyViewController(model: model); detents = [.medium, .large]
        case .trips: controller = TripHistoryViewController(model: model)
        case .offline: controller = SettingsViewController.offlineMapsController(model)
        case .alongRoute: controller = AlongRouteViewController(model: model); detents = [.medium, .large]
        case .weather: controller = WeatherViewController(model: model); detents = [.medium, .large]
        case .parking: controller = ParkingViewController(model: model); detents = [.medium, .large]
        case .arrivalPlanner: controller = ArrivalPlannerViewController(model: model); detents = [.medium, .large]
        case .markers: controller = MarkersViewController(model: model); detents = [.medium, .large]
        case .music: controller = MusicViewController(model: model); detents = [.medium, .large]
        case .traffic: controller = TrafficViewController(model: model); detents = [.medium, .large]
        case .osm: controller = OsmViewController(model: model)
        case .guide: controller = GuideViewController(model: model)
        case .kids: controller = KidsViewController(model: model)
        case .fuelPlan: controller = FuelPlanViewController(model: model)
        case .breakPlan: controller = BreakPlanViewController(model: model)
        case .warnings: controller = WeatherWarningsViewController(model: model)
        case .plates: controller = PlateGameViewController(model: model)
        }
        activeSheet = sheet
        let nav = presentSheet(controller, detents: detents) { [weak self] in
            if self?.activeSheet == sheet { self?.activeSheet = nil }
        }
        activeSheetController = nav
    }
}

/** Kompass-Knopf: Nadel zeigt nach Norden; in „Norden oben“ während der Navigation hervorgehoben. */
final class CompassButton: UIControl {
    private let blur = BlurView(shadowRadius: 3)
    private let rotor = UIView()
    private let needle = UIImageView(image: Icon.image("location.north.fill", size: 20, weight: .semibold))
    private let north = UILabel()
    private var northUp = false
    var onTap: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        blur.circle = true
        blur.isUserInteractionEnabled = false
        addSubview(blur)
        blur.pin(to: self)
        rotor.isUserInteractionEnabled = false
        rotor.frame = CGRect(x: 0, y: 0, width: 48, height: 48)
        addSubview(rotor)
        needle.frame = rotor.bounds
        needle.contentMode = .center
        rotor.addSubview(needle)
        north.text = "N"
        north.font = Theme.system(9, .heavy)
        north.textAlignment = .center
        north.frame = CGRect(x: 0, y: 24 - 17 - 6, width: 48, height: 12)
        rotor.addSubview(north)
        size(width: 48, height: 48)
        isAccessibilityElement = true
        accessibilityTraits = .button
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
    }

    required init?(coder: NSCoder) { fatalError() }

    func set(direction: Double, northUp: Bool) {
        self.northUp = northUp
        rotor.transform = CGAffineTransform(rotationAngle: CGFloat(-direction * .pi / 180))
        needle.tintColor = northUp ? Theme.tint : Theme.red
        north.textColor = Theme.label
        accessibilityLabel = northUp ? L("Kompass, Norden oben") : L("Kompass")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let transform = rotor.transform
        rotor.transform = .identity
        rotor.frame = bounds
        rotor.transform = transform
    }

    override var isHighlighted: Bool { didSet { alpha = isHighlighted ? 0.6 : 1 } }

    @objc private func tapped() { onTap?() }
}

extension MainViewController: UIPopoverPresentationControllerDelegate {
    /** Popover auch auf dem iPhone als kleines Dropdown statt Vollbild. */
    func adaptivePresentationStyle(for controller: UIPresentationController, traitCollection: UITraitCollection) -> UIModalPresentationStyle {
        .none
    }
}
