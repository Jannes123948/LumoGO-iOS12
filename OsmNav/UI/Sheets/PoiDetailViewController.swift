import UIKit

/** Detail-Blatt für einen angetippten Ort: Kategorie, Öffnungszeiten, Adresse, Aktionen. */
final class PoiDetailViewController: UIViewController, SheetSizing {
    private let model: AppModel
    private let scroll = UIScrollView()
    private let stack = UIStackView()
    private var signature = ""
    private var showWeek = false
    private var subtitleLabel: UILabel?
    var preferredDetents: [SheetDetent] { [.medium, .large] }

    init(model: AppModel) {
        self.model = model
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.addSubview(scroll)
        scroll.pin(to: view)
        stack.axis = .vertical
        stack.spacing = 14
        stack.alignment = .fill
        scroll.addSubview(stack)
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -20),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 24),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -20),
            stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -40),
        ])
        Changes.observe(self) { [weak self] in self?.refresh() }
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged), name: Theme.didChange, object: nil)
        refresh()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: false)
    }

    @objc private func themeChanged() {
        signature = ""
        refresh()
    }

    private func refresh() {
        view.backgroundColor = Theme.background
        guard let selection = model.poiSelection else { return }
        let details = selection.details
        let key = "\(selection.id)|\(selection.loading)|\(selection.failed)|\(details?.name ?? "-")|\(details?.openingHoursRaw ?? "")|\(showWeek)"
        let distance = model.currentPosition.map { FormatUtils.formatDistance(GeoUtils.distanceMeters($0, selection.point)) }
        let subtitle = [details?.category, distance].compactMap { $0 }.joined(separator: " · ")
        if key == signature {
            subtitleLabel?.text = subtitle
            return
        }
        signature = key
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        // Kopf
        var header: [UIView] = [makeLabel(selection.name, font: Theme.font(.title2, .bold), lines: 0)]
        let sub = makeLabel(subtitle, font: Theme.font(.subheadline), color: Theme.secondaryLabel, lines: 0)
        sub.isHidden = subtitle.isEmpty
        subtitleLabel = sub
        header.append(sub)
        if let hours = details?.openingHours {
            let status = hours.status()
            header.append(makeLabel(status.text, font: Theme.font(.subheadline, .semibold),
                                    color: status.changesSoon ? Theme.orange : (status.isOpen ? Theme.green : Theme.red), lines: 0))
        }
        stack.addArrangedSubview(VStack(header, spacing: 4))

        // Aktionen
        let route = FilledButton(L("Route"), icon: "arrow.triangle.turn.up.right.diamond.fill", large: true) { [weak self] in
            self?.model.routeToPoi(selection)
        }
        var actions: [UIView] = [route]
        actions.append(iconButton("star") { [weak self] in self?.model.savePoiAsFavorite(selection) })
        if let phone = details?.phone, let url = URL(string: "tel:" + phone.filter { $0.isNumber || $0 == "+" }) {
            actions.append(iconButton("phone.fill") { UIApplication.shared.open(url) })
        }
        if let website = details?.website {
            actions.append(iconButton("safari") { UIApplication.shared.open(website) })
        }
        stack.addArrangedSubview(HStack(actions, spacing: 10, alignment: .fill))
        stack.addArrangedSubview(makeDivider())

        // Inhalt
        if selection.loading {
            let spinner = UIActivityIndicatorView(style: .gray)
            spinner.color = Theme.secondaryLabel
            spinner.startAnimating()
            stack.addArrangedSubview(HStack([spinner, makeLabel(L("Infos werden geladen …"), color: Theme.secondaryLabel), Spacer()], spacing: 10))
        } else if selection.failed {
            let retry = ActionButton(L("Erneut versuchen"), font: Theme.font(.body)) { [weak self] in self?.model.loadPoiDetails() }
            retry.contentHorizontalAlignment = .leading
            stack.addArrangedSubview(VStack([
                makeLabel(L("Infos konnten nicht geladen werden – der OpenStreetMap-Server ist gerade ausgelastet."),
                          font: Theme.font(.subheadline), color: Theme.secondaryLabel, lines: 0),
                retry,
            ], spacing: 8))
        } else if let details = details {
            addOpeningHours(details)
            if let address = details.address { stack.addArrangedSubview(infoLabel(address, icon: "mappin.and.ellipse")) }
            if let phone = details.phone { stack.addArrangedSubview(infoLabel(phone, icon: "phone")) }
            if let website = details.website { stack.addArrangedSubview(infoLabel(website.host ?? website.absoluteString, icon: "globe", lines: 1)) }
        } else {
            stack.addArrangedSubview(makeLabel(L("Keine weiteren Infos in OpenStreetMap eingetragen."),
                                               font: Theme.font(.subheadline), color: Theme.secondaryLabel, lines: 0))
        }
    }

    private func iconButton(_ symbol: String, _ action: @escaping () -> Void) -> UIView {
        let button = ActionButton(nil)
        button.onTap = action
        button.setImage(Icon.image(symbol, size: 17, weight: .medium), for: .normal)
        button.backgroundColor = Theme.fill
        button.tintColor = Theme.tint
        button.layer.cornerRadius = 12
        button.size(width: 52)
        return button
    }

    private func infoLabel(_ text: String, icon: String, color: UIColor? = nil, lines: Int = 0) -> UIView {
        let label = IconLabel(text, icon: icon, font: Theme.font(.subheadline), spacing: 8)
        label.label.numberOfLines = lines
        label.setColor(color ?? Theme.label)
        label.icon.tintColor = color ?? Theme.tint
        return label
    }

    private func addOpeningHours(_ details: PoiDetails) {
        if let hours = details.openingHours {
            let toggle = ActionButton(nil)
            let label = infoLabel(L("Öffnungszeiten"), icon: "clock")
            label.isUserInteractionEnabled = false
            let chevron = makeIcon(showWeek ? "chevron.down" : "chevron.right", size: 13, weight: .semibold, color: Theme.tint)
            let row = HStack([label, Spacer(), chevron], spacing: 8)
            row.isUserInteractionEnabled = false
            toggle.addSubview(row)
            row.pin(to: toggle)
            toggle.onTap = { [weak self] in
                self?.showWeek.toggle()
                self?.refresh()
            }
            stack.addArrangedSubview(toggle)
            if showWeek {
                let today = OpeningHours.dayIndex(Date())
                let lines: [UIView] = hours.weeklyLines.enumerated().map { index, line in
                    let font = Theme.font(.subheadline, index == today ? .semibold : .regular)
                    let day = makeLabel(line.day, font: font)
                    day.size(width: 34)
                    return HStack([day, makeLabel(line.hours, font: font, lines: 0)], spacing: 8, alignment: .top)
                }
                stack.addArrangedSubview(VStack(lines, spacing: 6).padded(UIEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)))
            }
        } else if let raw = details.openingHoursRaw {
            // Zu komplex für den eingebauten Parser (Monate, Feiertage, …) → Rohtext.
            stack.addArrangedSubview(infoLabel(raw.replacingOccurrences(of: "; ", with: "\n"), icon: "clock"))
        } else {
            stack.addArrangedSubview(infoLabel(L("Keine Öffnungszeiten eingetragen"), icon: "clock", color: Theme.secondaryLabel))
        }
    }
}
