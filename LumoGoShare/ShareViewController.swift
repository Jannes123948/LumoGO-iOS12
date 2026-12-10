import UIKit
import MobileCoreServices

/**
 * Teilen-Erweiterung „LumoGo“: nimmt Karten-Links/Texte aus anderen Apps an, erkennt den Ort
 * ([SharedLinkParser]), legt ihn im gemeinsamen Container ab ([SharedPlaceInbox]) und öffnet LumoGo.
 */
final class ShareViewController: UIViewController {
    private var loading = true
    private var place: SharedPlace?
    private var error: String?
    /** Öffnen ging nicht automatisch — Hinweis, LumoGo selbst zu öffnen. */
    private var opened = false

    private let card = UIView()
    private let stack = UIStackView()

    override func viewDidLoad() {
        super.viewDidLoad()
        // Sprache der App übernehmen (wirkt beim nächsten Start der Erweiterung).
        AppLanguage.syncFromAppGroup()
        view.backgroundColor = UIColor.black.withAlphaComponent(0.25)

        card.backgroundColor = Self.cardColor
        card.layer.cornerRadius = 24
        view.addSubview(card)
        card.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.spacing = 14
        card.addSubview(stack)
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            card.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 12),
            card.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -12),
            card.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -12),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -20),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -20),
        ])
        render()

        let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let found = Self.loadPlace(providers)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.place = found
                self.loading = false
                self.render()
            }
        }
    }

    // MARK: Ansicht

    private static var cardColor: UIColor {
        if #available(iOS 13.0, *) { return .secondarySystemBackground }
        return UIColor(white: 0.97, alpha: 1)
    }

    private static var secondaryText: UIColor {
        if #available(iOS 13.0, *) { return .secondaryLabel }
        return UIColor(red: 0.24, green: 0.24, blue: 0.26, alpha: 0.6)
    }

    private static func symbol(_ name: String, size: CGFloat) -> UIImage? {
        if #available(iOS 13.0, *) {
            return UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: size))
        }
        return nil
    }

    private func label(_ text: String, font: UIFont, color: UIColor? = nil, lines: Int = 0) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = font
        label.numberOfLines = lines
        if let color = color { label.textColor = color }
        return label
    }

    private func button(_ title: String, prominent: Bool, icon: String? = nil, action: Selector) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.addTarget(self, action: action, for: .touchUpInside)
        if prominent {
            button.titleLabel?.font = UIFont.preferredFont(forTextStyle: .headline)
            button.backgroundColor = button.tintColor
            button.setTitleColor(.white, for: .normal)
            button.tintColor = .white
            button.layer.cornerRadius = 12
            button.heightAnchor.constraint(equalToConstant: 48).isActive = true
            if let icon = icon, let image = Self.symbol(icon, size: 17) {
                button.setImage(image, for: .normal)
                button.imageEdgeInsets = UIEdgeInsets(top: 0, left: -4, bottom: 0, right: 4)
                button.titleEdgeInsets = UIEdgeInsets(top: 0, left: 4, bottom: 0, right: -4)
            }
        }
        return button
    }

    private func render() {
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        let title = UIStackView()
        title.spacing = 6
        title.alignment = .center
        if let image = Self.symbol("location.north.fill", size: 15) {
            title.addArrangedSubview(UIImageView(image: image))
        }
        title.addArrangedSubview(label("LumoGo", font: UIFont.preferredFont(forTextStyle: .headline), lines: 1))
        title.addArrangedSubview(UIView())
        title.addArrangedSubview(button(L("Abbrechen"), prominent: false, action: #selector(cancel)))
        stack.addArrangedSubview(title)

        if loading {
            let spinner = UIActivityIndicatorView(style: .gray)
            spinner.startAnimating()
            let row = UIStackView(arrangedSubviews: [spinner, label(L("Ort wird erkannt …"), font: UIFont.preferredFont(forTextStyle: .body), color: Self.secondaryText), UIView()])
            row.spacing = 10
            stack.addArrangedSubview(row)
            return
        }
        guard let place = place else {
            stack.addArrangedSubview(label(L("Hier ist kein Ort erkennbar. Geteilt werden können Links aus Apple Karten, Google Maps und OpenStreetMap, Koordinaten oder Adressen."),
                                           font: UIFont.preferredFont(forTextStyle: .body), color: Self.secondaryText))
            return
        }

        let row = UIStackView()
        row.spacing = 12
        row.alignment = .top
        if let image = Self.symbol(place.hasCoordinate ? "mappin.circle.fill" : "magnifyingglass.circle.fill", size: 34) {
            let icon = UIImageView(image: image)
            icon.tintColor = .red
            icon.setContentHuggingPriority(.required, for: .horizontal)
            row.addArrangedSubview(icon)
        }
        let titleFont = UIFont.systemFont(ofSize: UIFont.preferredFont(forTextStyle: .title3).pointSize, weight: .semibold)
        let detail: String
        if let lat = place.latitude, let lon = place.longitude {
            detail = String(format: "%.5f, %.5f", lat, lon)
        } else {
            detail = L("Wird in LumoGo gesucht")
        }
        let texts = UIStackView(arrangedSubviews: [label(place.displayName, font: titleFont, lines: 3),
                                                   label(detail, font: UIFont.preferredFont(forTextStyle: .footnote), color: Self.secondaryText)])
        texts.axis = .vertical
        texts.spacing = 3
        row.addArrangedSubview(texts)
        stack.addArrangedSubview(row)

        if let error = error {
            stack.addArrangedSubview(label(error, font: UIFont.preferredFont(forTextStyle: .footnote), color: .red))
        } else if opened {
            stack.addArrangedSubview(label(L("Gespeichert — öffne jetzt LumoGo, der Ort wird dort übernommen."), font: UIFont.preferredFont(forTextStyle: .footnote)))
            stack.addArrangedSubview(button(L("Fertig"), prominent: true, action: #selector(cancel)))
        } else {
            stack.addArrangedSubview(button(place.hasCoordinate ? L("Als Ziel in LumoGo") : L("In LumoGo suchen"), prominent: true,
                                            icon: "arrow.triangle.turn.up.right.diamond.fill", action: #selector(openInApp)))
        }
    }

    // MARK: Ort erkennen

    /** Läuft im Hintergrund: Anhänge lesen, Kurzlinks auflösen, Ort erkennen. */
    private static func loadPlace(_ providers: [NSItemProvider]) -> SharedPlace? {
        var urls: [URL] = []
        var texts: [String] = []
        for provider in providers {
            if let item = load(provider, kUTTypeURL as String) {
                if let url = item as? URL { urls.append(url) }
                else if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) { urls.append(url) }
            }
            if let item = load(provider, kUTTypeVCard as String) {
                // Visitenkarten (Apple Karten/Kontakte) enthalten den Karten-Link als Text.
                if let data = item as? Data, let text = String(data: data, encoding: .utf8) { texts.append(vCardText(text)) }
            }
            if let item = load(provider, kUTTypePlainText as String) {
                if let text = item as? String { texts.append(text) }
                else if let data = item as? Data, let text = String(data: data, encoding: .utf8) { texts.append(text) }
            }
        }
        // Kurzlinks (maps.app.goo.gl, maps.apple/p/…) vorher auflösen.
        let resolved = urls.map { SharedLinkParser.needsResolving($0) ? SharedLinkParser.resolve($0) : $0 }
        return SharedLinkParser.place(urls: resolved, texts: texts)
    }

    /** Anhang eines Typs blockierend laden (nur im Hintergrund aufrufen). */
    private static func load(_ provider: NSItemProvider, _ type: String) -> NSSecureCoding? {
        guard provider.hasItemConformingToTypeIdentifier(type) else { return nil }
        return awaitCallback { done in
            provider.loadItem(forTypeIdentifier: type, options: nil) { item, _ in done(item) }
        }
    }

    /** Aus einer vCard Name, Adresse und Links ziehen (der Rest stört die Suche). */
    private static func vCardText(_ card: String) -> String {
        var name: String?
        var lines: [String] = []
        for raw in card.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = line[..<colon].uppercased()
            let value = String(line[line.index(after: colon)...]).replacingOccurrences(of: "\\,", with: ",")
            if key.hasPrefix("FN") { name = value }
            else if key.contains("URL") { lines.append(value.replacingOccurrences(of: "\\:", with: ":")) }
            else if key.contains("ADR") {
                let parts = value.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                lines.append(parts.joined(separator: ", "))
            }
        }
        return ([name].compactMap { $0 } + lines).joined(separator: "\n")
    }

    // MARK: Aktionen

    @objc private func openInApp() {
        guard let place = place else { return }
        guard SharedPlaceInbox.put(place) else {
            error = L("LumoGo konnte den Ort nicht übernehmen — beim Signieren fehlt die App Group „%@“ für die Erweiterung.", NavWidgetStore.appGroup)
            render()
            return
        }
        if !openURL(DeepLink.shared.url) {
            opened = true // App selbst öffnen — der Ort wartet dort.
            render()
            return
        }
        finish()
    }

    /**
     * Erweiterungen dürfen `UIApplication.shared` nicht benutzen — über die Responder-Kette kommt man
     * trotzdem an die Anwendung und ruft `openURL:options:completionHandler:` dynamisch auf.
     */
    private func openURL(_ url: URL) -> Bool {
        var responder: UIResponder? = self
        let selector = NSSelectorFromString("openURL:options:completionHandler:")
        while let current = responder {
            if current is UIApplication, current.responds(to: selector) {
                typealias OpenFunction = @convention(c) (AnyObject, Selector, NSURL, NSDictionary, (@convention(block) (Bool) -> Void)?) -> Void
                let function = unsafeBitCast(current.method(for: selector), to: OpenFunction.self)
                function(current, selector, url as NSURL, NSDictionary(), nil)
                return true
            }
            responder = current.next
        }
        return false
    }

    @objc private func cancel() { finish() }

    private func finish() {
        extensionContext?.completeRequest(returningItems: nil)
    }
}
