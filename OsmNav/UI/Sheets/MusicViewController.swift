import MediaPlayer
import UIKit

/** Wählbare Sprünge beim Vor-/Zurückspulen (Sekunden). */
enum MusicSkip {
    static let options = [5, 10, 15, 30, 60]
}

/**
 * Musik-Blatt (Knopf rechts auf der Karte): Cover, Titel, Fortschritt, Lied zurück/vor, Spulen um die
 * eingestellten Sekunden, Play/Pause, „Als Nächstes“; Album oder Playlist aus LumoGo starten.
 * Steuert die Musik-App von Apple (siehe [MusicControl]).
 */
final class MusicViewController: FormViewController, SheetSizing {
    private let model: AppModel
    private var settings: AppSettings { model.settings }
    var preferredDetents: [SheetDetent] { [.medium, .large] }

    init(model: AppModel) {
        self.model = model
        super.init(title: L("Musik"))
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        MusicControl.shared.requestAccess { [weak self] _ in self?.reload() }
    }

    override func makeSections() -> [FormSection] {
        let control = MusicControl.shared
        var sections: [FormSection] = []
        switch control.accessStatus {
        case .authorized:
            let now = FormRow.custom(id: "now", make: { MusicNowPlayingView() }, update: { [weak self] view in
                guard let self = self, let view = view as? MusicNowPlayingView else { return }
                view.update(control.nowPlaying, skipSeconds: self.settings.musicSkipSeconds, showNext: self.settings.musicShowNext)
            })
            sections.append(FormSection(id: "now", [now]))
        case .notDetermined:
            sections.append(FormSection(id: "access", footer: L("LumoGo steuert die Musik-App von Apple (Apple Music und Lieder auf dem iPhone). Dafür braucht es Zugriff auf deine Mediathek."), [
                FormRow.button(L("Zugriff auf Musik erlauben"), icon: FormIcon("music.note", SysColor.pink), role: .normal) { [weak self] in
                    MusicControl.shared.requestAccess { _ in self?.reload() }
                },
            ]))
        default:
            sections.append(FormSection(id: "denied", footer: L("Der Zugriff auf Musik ist aus. In den iPhone-Einstellungen unter LumoGo → „Medien & Apple Music“ erlauben."), [
                FormRow.button(L("iPhone-Einstellungen öffnen"), icon: FormIcon("gearshape.fill", SysColor.gray), role: .normal) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                },
            ]))
        }

        if control.accessStatus == .authorized {
            sections.append(FormSection(id: "start", header: L("Album oder Playlist abspielen"),
                                        footer: L("Von hier gestartet, zeigt LumoGo auch das nächste Lied. Gespielt wird in der Musik-App, auch bei gesperrtem iPhone; die Navigation erscheint dann als Mitteilung auf dem Sperrbildschirm."), [
                FormRow.link(L("Playlists"), icon: FormIcon("music.note.list", SysColor.pink)) { [weak self] in
                    guard let self = self else { return nil }
                    return MusicCollectionsViewController(albums: false, settings: self.settings)
                },
                FormRow.link(L("Alben"), icon: FormIcon("rectangle.stack.fill", SysColor.red)) { [weak self] in
                    guard let self = self else { return nil }
                    return MusicCollectionsViewController(albums: true, settings: self.settings)
                },
                FormRow.toggle(L("Zufällige Reihenfolge"), id: "shuffle", icon: FormIcon("shuffle", SysColor.orange), isOn: settings.bind(\.musicShuffle)),
            ]))
        }
        return sections
    }
}

/** Liste der Playlists bzw. Alben; Antippen spielt sie in der Musik-App ab. */
final class MusicCollectionsViewController: FormViewController {
    private let albums: Bool
    private let settings: AppSettings
    private lazy var collections: [MPMediaItemCollection] = albums ? MusicControl.albums() : MusicControl.playlists()

    init(albums: Bool, settings: AppSettings) {
        self.albums = albums
        self.settings = settings
        super.init(title: albums ? L("Alben") : L("Playlists"))
    }

    required init?(coder: NSCoder) { fatalError() }

    override func makeSections() -> [FormSection] {
        guard !collections.isEmpty else {
            return [FormSection(id: "empty", footer: albums ? L("Keine Alben in der Mediathek.") : L("Keine Playlists in der Mediathek."), [])]
        }
        let rows = collections.enumerated().map { index, collection -> FormRow in
            let item = collection.representativeItem
            let name: String
            let detail: String
            if albums {
                name = item?.albumTitle ?? L("Unbekanntes Album")
                detail = [item?.albumArtist ?? item?.artist, L("%lld Lieder", collection.count)].compactMap { $0 }.joined(separator: " · ")
            } else {
                name = (collection as? MPMediaPlaylist)?.name ?? L("Playlist")
                detail = L("%lld Lieder", collection.count)
            }
            return FormRow.button(name, id: "c\(index)", role: .plain, subtitle: detail) { [weak self] in
                guard let self = self else { return }
                MusicControl.shared.play(collection.items, shuffled: self.settings.musicShuffle)
                self.navigationController?.popViewController(animated: true)
            }
        }
        return [FormSection(id: "list", rows)]
    }
}

/** Kopf des Musik-Blatts: Cover, Titel, Fortschritt, Knöpfe, „Als Nächstes“. */
final class MusicNowPlayingView: UIView {
    private let cover = UIImageView()
    private let titleLabel = makeLabel(font: Theme.font(.headline))
    private let artistLabel = makeLabel(font: Theme.font(.subheadline))
    private let progress = UIProgressView(progressViewStyle: .default)
    private let elapsedLabel = makeLabel(font: Theme.system(12, .medium, monospaced: true))
    private let remainingLabel = makeLabel(font: Theme.system(12, .medium, monospaced: true))
    private let nextLabel = makeLabel(font: Theme.font(.footnote))
    private let previousButton = UIButton(type: .system)
    private let backButton = UIButton(type: .system)
    private let playButton = UIButton(type: .system)
    private let forwardButton = UIButton(type: .system)
    private let nextButton = UIButton(type: .system)
    private var skipSeconds = 15
    private var duration = 0.0
    private var timer: Timer?
    private var shownId: MPMediaEntityPersistentID?
    private var isPlaying = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        cover.contentMode = .scaleAspectFill
        cover.clipsToBounds = true
        cover.layer.cornerRadius = 10
        cover.size(width: 84, height: 84)
        for label in [titleLabel, artistLabel, nextLabel] {
            label.lineBreakMode = .byTruncatingTail
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }
        remainingLabel.textAlignment = .right
        let times = HStack([elapsedLabel, Spacer(), remainingLabel], spacing: 4)
        let info = VStack([titleLabel, artistLabel, progress, times], spacing: 4)
        info.setCustomSpacing(10, after: artistLabel)
        let top = HStack([cover, info], spacing: 14)

        for (button, symbol, size) in [(previousButton, "backward.end.fill", CGFloat(22)), (backButton, "gobackward", 22),
                                       (playButton, "play.fill", 34), (forwardButton, "goforward", 22), (nextButton, "forward.end.fill", 22)] {
            button.setImage(Icon.image(symbol, size: size, weight: .semibold), for: .normal)
            button.titleLabel?.font = Theme.system(12, .bold)
            button.size(height: 54)
        }
        previousButton.accessibilityLabel = L("Voriges Lied")
        nextButton.accessibilityLabel = L("Nächstes Lied")
        previousButton.addTarget(self, action: #selector(previousTapped), for: .touchUpInside)
        backButton.addTarget(self, action: #selector(backTapped), for: .touchUpInside)
        playButton.addTarget(self, action: #selector(playTapped), for: .touchUpInside)
        forwardButton.addTarget(self, action: #selector(forwardTapped), for: .touchUpInside)
        nextButton.addTarget(self, action: #selector(nextTapped), for: .touchUpInside)
        let controls = UIStackView(arrangedSubviews: [previousButton, backButton, playButton, forwardButton, nextButton])
        controls.distribution = .fillEqually
        controls.alignment = .center

        let stack = VStack([top, controls, nextLabel], spacing: 10)
        addSubview(stack)
        stack.pin(to: self, insets: UIEdgeInsets(top: 6, left: 0, bottom: 6, right: 0))
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(_ now: MusicNowPlaying?, skipSeconds: Int, showNext: Bool) {
        self.skipSeconds = skipSeconds
        backButton.setTitle(" −\(skipSeconds)", for: .normal)
        forwardButton.setTitle(" +\(skipSeconds)", for: .normal)
        backButton.accessibilityLabel = L("%lld Sekunden zurück", skipSeconds)
        forwardButton.accessibilityLabel = L("%lld Sekunden vor", skipSeconds)
        titleLabel.textColor = Theme.label
        artistLabel.textColor = Theme.secondaryLabel
        nextLabel.textColor = Theme.secondaryLabel
        elapsedLabel.textColor = Theme.secondaryLabel
        remainingLabel.textColor = Theme.secondaryLabel
        progress.progressTintColor = Theme.tint
        for button in [previousButton, backButton, playButton, forwardButton, nextButton] {
            button.tintColor = Theme.tint
            button.isEnabled = now != nil
        }
        guard let now = now else {
            shownId = nil
            cover.image = Icon.image("music.note", size: 34, weight: .semibold)
            cover.contentMode = .center
            cover.tintColor = Theme.secondaryLabel
            cover.backgroundColor = Theme.secondaryLabel.withAlphaComponent(0.15)
            titleLabel.text = L("Keine Musik")
            artistLabel.text = L("Lied in der Musik-App starten oder unten ein Album wählen")
            nextLabel.isHidden = true
            duration = 0
            isPlaying = false
            updateTime()
            return
        }
        if now.id != shownId {
            shownId = now.id
            if let artwork = now.artwork {
                cover.image = artwork
                cover.contentMode = .scaleAspectFill
                cover.backgroundColor = .clear
            } else {
                cover.image = Icon.image("music.note", size: 34, weight: .semibold)
                cover.contentMode = .center
                cover.tintColor = .white
                cover.backgroundColor = UIColor(red: 0.98, green: 0.24, blue: 0.35, alpha: 1)
            }
        }
        titleLabel.text = now.title
        artistLabel.text = now.artist
        duration = now.duration
        isPlaying = now.isPlaying
        playButton.setImage(Icon.image(now.isPlaying ? "pause.fill" : "play.fill", size: 34, weight: .semibold), for: .normal)
        playButton.accessibilityLabel = now.isPlaying ? L("Pause") : L("Abspielen")
        if showNext, let next = now.next {
            nextLabel.text = L("Als Nächstes: %@", next)
            nextLabel.isHidden = false
        } else {
            nextLabel.isHidden = true
        }
        updateTime()
    }

    /** Fortschritt jede Sekunde nachführen, solange das Blatt sichtbar ist. */
    override func didMoveToWindow() {
        super.didMoveToWindow()
        timer?.invalidate()
        timer = nil
        guard window != nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.updateTime() }
    }

    private func updateTime() {
        let elapsed = shownId == nil ? 0 : MusicControl.shared.currentTime
        progress.progress = duration > 0 ? Float(min(elapsed / duration, 1)) : 0
        elapsedLabel.text = Self.clock(elapsed)
        remainingLabel.text = duration > 0 ? "−" + Self.clock(max(duration - elapsed, 0)) : ""
    }

    private static func clock(_ seconds: Double) -> String {
        let total = Int(seconds.isFinite ? max(seconds, 0) : 0)
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    @objc private func previousTapped() { MusicControl.shared.previous() }
    @objc private func backTapped() { MusicControl.shared.skip(-Double(skipSeconds)); updateTime() }
    @objc private func playTapped() { MusicControl.shared.togglePlay() }
    @objc private func forwardTapped() { MusicControl.shared.skip(Double(skipSeconds)); updateTime() }
    @objc private func nextTapped() { MusicControl.shared.next() }
}

/**
 * Mini-Player (runde Leiste unter der Navigationsleiste): Cover, Titel, Spulen, Play/Pause, nächstes Lied.
 * Der Musik-Knopf blendet ihn ein/aus; Tippen auf Cover/Titel öffnet das große Musik-Blatt. So bleibt die
 * Route sichtbar, anders als beim halben Blatt.
 */
final class MiniPlayerView: CardView {
    var onOpen: (() -> Void)?
    /** Zahnrad: Dropdown öffnen (Quelle für das Popover). */
    var onMenu: ((UIView) -> Void)?

    private let cover = UIImageView()
    private let titleLabel = makeLabel(font: Theme.font(.subheadline, .semibold))
    private let artistLabel = makeLabel(font: Theme.font(.caption1))
    private let backButton = UIButton(type: .system)
    private let playButton = UIButton(type: .system)
    private let forwardButton = UIButton(type: .system)
    private let nextButton = UIButton(type: .system)
    private let menuButton = UIButton(type: .system)
    private var skipSeconds = 15
    private var shownId: MPMediaEntityPersistentID?

    init() {
        super.init(cornerRadius: 26, shadowRadius: 6)
        capsule = true
        // So breit wie möglich (höchstens 380), auf schmalen Geräten schrumpft er mit der Spalte.
        // So breit wie die Suchleiste (begrenzt durch den Rand der Zeile).
        let width = widthAnchor.constraint(equalToConstant: 4000)
        width.priority = .defaultHigh
        width.isActive = true
        cover.contentMode = .scaleAspectFill
        cover.clipsToBounds = true
        cover.layer.cornerRadius = 19
        cover.size(width: 38, height: 38)
        for label in [titleLabel, artistLabel] {
            label.lineBreakMode = .byTruncatingTail
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            label.setContentHuggingPriority(.defaultLow, for: .horizontal)
        }
        let texts = VStack([titleLabel, artistLabel], spacing: 0, alignment: .fill)
        let info = HStack([cover, texts], spacing: 8)
        // Eigene Tippfläche: `HStack` lässt Berührungen neben Knöpfen durch (PassThroughStackView).
        info.isUserInteractionEnabled = false
        let openArea = UIControl()
        openArea.addSubview(info)
        info.pin(to: openArea)
        openArea.addTarget(self, action: #selector(openTapped), for: .touchUpInside)
        openArea.isAccessibilityElement = true
        openArea.accessibilityTraits = .button
        openArea.accessibilityLabel = L("Musik")

        for (button, symbol, size) in [(backButton, "gobackward", CGFloat(17)), (playButton, "play.fill", 22),
                                       (forwardButton, "goforward", 17), (nextButton, "forward.end.fill", 17),
                                       (menuButton, "gearshape.fill", 16)] {
            button.setImage(Icon.image(symbol, size: size, weight: .semibold), for: .normal)
            button.size(width: button === menuButton ? 32 : 36, height: 44)
        }
        nextButton.accessibilityLabel = L("Nächstes Lied")
        menuButton.accessibilityLabel = L("Musik-Einstellungen")
        backButton.addTarget(self, action: #selector(backTapped), for: .touchUpInside)
        playButton.addTarget(self, action: #selector(playTapped), for: .touchUpInside)
        forwardButton.addTarget(self, action: #selector(forwardTapped), for: .touchUpInside)
        nextButton.addTarget(self, action: #selector(nextTapped), for: .touchUpInside)
        menuButton.addTarget(self, action: #selector(menuTapped), for: .touchUpInside)

        let row = HStack([openArea, backButton, playButton, forwardButton, nextButton, menuButton], spacing: 0)
        content.addSubview(row)
        row.pin(to: content, insets: UIEdgeInsets(top: 4, left: 7, bottom: 4, right: 8))
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(_ now: MusicNowPlaying?, skipSeconds: Int, access: MPMediaLibraryAuthorizationStatus) {
        self.skipSeconds = skipSeconds
        backButton.accessibilityLabel = L("%lld Sekunden zurück", skipSeconds)
        forwardButton.accessibilityLabel = L("%lld Sekunden vor", skipSeconds)
        titleLabel.textColor = Theme.label
        artistLabel.textColor = Theme.secondaryLabel
        for button in [backButton, playButton, forwardButton, nextButton] {
            button.tintColor = Theme.tint
            button.isEnabled = now != nil
        }
        menuButton.tintColor = Theme.secondaryLabel
        guard let now = now else {
            shownId = nil
            setPlaceholderCover()
            titleLabel.text = access == .authorized ? L("Keine Musik") : L("Zugriff auf Musik erlauben")
            artistLabel.text = L("Tippen für Alben und Playlists")
            playButton.setImage(Icon.image("play.fill", size: 22, weight: .semibold), for: .normal)
            return
        }
        if now.id != shownId {
            shownId = now.id
            if let artwork = now.artwork {
                cover.image = artwork
                cover.contentMode = .scaleAspectFill
                cover.backgroundColor = .clear
            } else {
                setPlaceholderCover()
            }
        }
        titleLabel.text = now.title
        artistLabel.text = now.artist
        playButton.setImage(Icon.image(now.isPlaying ? "pause.fill" : "play.fill", size: 22, weight: .semibold), for: .normal)
        playButton.accessibilityLabel = now.isPlaying ? L("Pause") : L("Abspielen")
    }

    private func setPlaceholderCover() {
        cover.image = Icon.image("music.note", size: 18, weight: .semibold)
        cover.contentMode = .center
        cover.tintColor = .white
        cover.backgroundColor = UIColor(red: 0.98, green: 0.24, blue: 0.35, alpha: 1)
    }

    @objc private func openTapped() { onOpen?() }
    @objc private func menuTapped() { onMenu?(menuButton) }
    @objc private func backTapped() { MusicControl.shared.skip(-Double(skipSeconds)) }
    @objc private func playTapped() { MusicControl.shared.togglePlay() }
    @objc private func forwardTapped() { MusicControl.shared.skip(Double(skipSeconds)) }
    @objc private func nextTapped() { MusicControl.shared.next() }
}

/**
 * Musikzeile in der Navi-Leiste (Neues Widget-Design): Cover, Titel, Zurück, Play/Pause, Weiter und ein feiner
 * Fortschritt. Tippen auf den Titel öffnet den großen Player.
 */
final class BarMusicView: UIView {
    var onOpen: (() -> Void)?

    private let cover = UIImageView()
    private let titleLabel = makeLabel(font: Theme.font(.subheadline, .bold))
    private let artistLabel = makeLabel(font: Theme.font(.caption1))
    private let previousButton = UIButton(type: .system)
    private let playButton = UIButton(type: .system)
    private let nextButton = UIButton(type: .system)
    private let progress = UIProgressView(progressViewStyle: .bar)
    private var shownId: MPMediaEntityPersistentID?
    private var duration = 0.0
    private var timer: Timer?

    init() {
        super.init(frame: .zero)
        cover.clipsToBounds = true
        cover.layer.cornerRadius = 9
        cover.tintColor = .white
        cover.size(width: 38, height: 38)
        for label in [titleLabel, artistLabel] {
            label.lineBreakMode = .byTruncatingTail
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            label.setContentHuggingPriority(.defaultLow, for: .horizontal)
        }
        let info = HStack([cover, VStack([titleLabel, artistLabel], spacing: 0)], spacing: 10)
        // Eigene Tippfläche: `HStack` lässt Berührungen neben Knöpfen durch (PassThroughStackView).
        info.isUserInteractionEnabled = false
        let openArea = UIControl()
        openArea.addSubview(info)
        info.pin(to: openArea)
        openArea.addTarget(self, action: #selector(openTapped), for: .touchUpInside)
        openArea.isAccessibilityElement = true
        openArea.accessibilityTraits = .button
        openArea.accessibilityLabel = L("Musik")
        for (button, symbol, label) in [(previousButton, "backward.end.fill", L("Voriges Lied")), (playButton, "play.fill", L("Abspielen")),
                                        (nextButton, "forward.end.fill", L("Nächstes Lied"))] {
            button.setImage(Icon.image(symbol, size: 16, weight: .semibold), for: .normal)
            button.size(width: 42, height: 42)
            button.layer.cornerRadius = 21
            button.accessibilityLabel = label
        }
        previousButton.addTarget(self, action: #selector(previousTapped), for: .touchUpInside)
        playButton.addTarget(self, action: #selector(playTapped), for: .touchUpInside)
        nextButton.addTarget(self, action: #selector(nextTapped), for: .touchUpInside)
        progress.size(height: 3)
        progress.isAccessibilityElement = false
        let stack = VStack([HStack([openArea, previousButton, playButton, nextButton], spacing: 0), progress], spacing: 8)
        addSubview(stack)
        stack.pin(to: self)
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(_ now: MusicNowPlaying, color: UIColor) {
        if now.id != shownId {
            shownId = now.id
            cover.image = now.artwork ?? Icon.image("music.note", size: 18, weight: .semibold)
            cover.contentMode = now.artwork == nil ? .center : .scaleAspectFill
            cover.backgroundColor = now.artwork == nil ? UIColor(red: 0.98, green: 0.24, blue: 0.35, alpha: 1) : .clear
        }
        titleLabel.text = now.title
        artistLabel.text = now.artist
        artistLabel.isHidden = now.artist.isEmpty
        titleLabel.textColor = color
        artistLabel.textColor = color.withAlphaComponent(0.85)
        for button in [previousButton, playButton, nextButton] { button.tintColor = color }
        playButton.backgroundColor = color.withAlphaComponent(0.18)
        playButton.setImage(Icon.image(now.isPlaying ? "pause.fill" : "play.fill", size: 18, weight: .semibold), for: .normal)
        playButton.accessibilityLabel = now.isPlaying ? L("Pause") : L("Abspielen")
        progress.progressTintColor = color
        progress.trackTintColor = color.withAlphaComponent(0.25)
        duration = now.duration
        updateProgress()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        timer?.invalidate()
        timer = nil
        guard window != nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.updateProgress() }
    }

    private func updateProgress() {
        guard !isHidden, duration > 0 else { progress.progress = 0; return }
        progress.progress = Float(min(MusicControl.shared.currentTime / duration, 1))
    }

    @objc private func openTapped() { onOpen?() }
    @objc private func previousTapped() { MusicControl.shared.previous() }
    @objc private func playTapped() { MusicControl.shared.togglePlay() }
    @objc private func nextTapped() { MusicControl.shared.next() }
}

/**
 * Dropdown am Zahnrad des Mini-Players (Popover, auch auf dem iPhone): Sekunden fürs Spulen wählen
 * (wie in Einstellungen → Musik) und das große Musik-Blatt öffnen.
 */
final class MusicMenuViewController: UIViewController {
    private let settings: AppSettings
    var onOpenPlayer: (() -> Void)?
    private let stack = UIStackView()

    init(settings: AppSettings) {
        self.settings = settings
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .popover
        preferredContentSize = CGSize(width: 230, height: CGFloat(MusicSkip.options.count + 2) * 44 + 10)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.card
        stack.axis = .vertical
        view.addSubview(stack)
        stack.pin(to: view.safeAreaLayoutGuide, insets: UIEdgeInsets(top: 5, left: 0, bottom: 5, right: 0))
        rebuild()
    }

    private func rebuild() {
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let header = makeLabel(L("Spulen um"), font: Theme.font(.footnote, .semibold), color: Theme.secondaryLabel)
        let headerRow = HStack([header], spacing: 0)
        headerRow.isLayoutMarginsRelativeArrangement = true
        headerRow.layoutMargins = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 16)
        header.size(height: 44)
        stack.addArrangedSubview(headerRow)
        for seconds in MusicSkip.options {
            let selected = settings.musicSkipSeconds == seconds
            stack.addArrangedSubview(row(L("%lld Sekunden", seconds), symbol: selected ? "checkmark" : nil, bold: selected) { [weak self] in
                self?.settings.musicSkipSeconds = seconds
                self?.dismiss(animated: true)
            })
        }
        stack.addArrangedSubview(row(L("Großer Player"), symbol: "music.note.list", bold: false) { [weak self] in
            let open = self?.onOpenPlayer
            self?.dismiss(animated: true) { open?() }
        })
    }

    private func row(_ title: String, symbol: String?, bold: Bool, action: @escaping () -> Void) -> UIView {
        let button = ClosureButton(action: action)
        button.contentHorizontalAlignment = .leading
        button.contentEdgeInsets = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 16)
        button.setTitle(title, for: .normal)
        button.setTitleColor(Theme.label, for: .normal)
        button.titleLabel?.font = bold ? Theme.font(.body, .semibold) : Theme.font(.body)
        button.size(height: 44)
        if let symbol = symbol {
            let icon = UIImageView(image: Icon.image(symbol, size: 15, weight: .semibold))
            icon.tintColor = Theme.tint
            button.addSubview(icon)
            icon.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                icon.trailingAnchor.constraint(equalTo: button.trailingAnchor, constant: -16),
                icon.centerYAnchor.constraint(equalTo: button.centerYAnchor),
            ])
        }
        return button
    }
}

/** UIButton mit Closure statt Target/Action. */
final class ClosureButton: UIButton {
    private let action: () -> Void

    init(action: @escaping () -> Void) {
        self.action = action
        super.init(frame: .zero)
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func tapped() { action() }
}
