import UIKit

/** Reiseführer-Blatt: Geschichten der Umgebung und alles schon Gehörte. */
final class GuideViewController: FormViewController, SheetSizing {
    private let model: AppModel
    private var settings: AppSettings { model.settings }
    var preferredDetents: [SheetDetent] { [.medium, .large] }

    init(model: AppModel) {
        self.model = model
        super.init(title: L("Reiseführer"))
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        model.prepareGuide()
    }

    override func makeSections() -> [FormSection] {
        let guide = model.guide, model = self.model
        var top = [FormRow.toggle(L("Reiseführer"), id: "guide", icon: FormIcon("headphones", SysColor.orange), isOn: settings.bind(\.travelGuide).onSet { on in
            if on { model.prepareGuide() }
        })]
        if settings.travelGuide {
            top.append(FormRow.button(guide.isPaused ? L("Weiter erzählen") : L("30 Minuten Pause"), id: "pause") { guide.togglePause() }
                .labelIcon(guide.isPaused ? "play.fill" : "pause.fill"))
            top.append(FormRow.link(L("Schon gehört"), icon: FormIcon("checkmark.circle.fill", SysColor.teal)) { HeardStoriesViewController() })
            top.append(FormRow.link(L("Einstellungen"), icon: FormIcon("gearshape.fill", SysColor.gray)) { SettingsViewController.guidePage(model) })
        }
        var sections = [FormSection(id: "top", footer: L("LumoGo erzählt unterwegs Geschichten zu Dörfern, Flüssen, Kanälen, Burgen und mehr. Jede kommt nur einmal, auf bekannten Strecken bleibt es also ruhig."), top)]
        if let story = guide.current {
            var rows = [FormRow.plain(story.text, id: "story:" + story.id).with { $0.titleFont = Theme.font(.callout) }]
            if let url = story.articleURL {
                rows.append(FormRow.button(L("Artikel in Wikipedia")) { UIApplication.shared.open(url) }.labelIcon("safari"))
            }
            sections.append(FormSection(id: "current", header: L("Läuft gerade"), rows))
        }
        guard settings.travelGuide else { return sections }
        let places = guide.nearby()
        var rows: [FormRow] = []
        if places.isEmpty {
            if guide.loading {
                rows.append(FormRow.loading(L("Umgebung wird geladen …")))
            } else {
                rows.append(FormRow.plain(guide.loadFailed ? L("Laden fehlgeschlagen. Internetverbindung prüfen.") : L("Hier ist nichts eingetragen."), id: "empty")
                    .with { $0.titleColor = Theme.secondaryLabel })
                rows.append(FormRow.button(L("Erneut versuchen")) { model.prepareGuide() })
            }
        }
        for item in places {
            let heard = GuideHistory.contains(item.place.id)
            rows.append(FormRow.button(item.place.name, id: "place:" + item.place.id, icon: FormIcon(item.place.category.symbol, UIColor(hex: item.place.category.colorHex)),
                                       role: .plain, subtitle: "\(item.place.category.label) · \(FormatUtils.formatDistance(item.distance))") {
                guide.tell(item.place)
            }.trailingView(key: "\(heard)") {
                HStack(heard ? [makeIcon("checkmark.circle.fill", size: 16, color: Theme.green), makeIcon("play.circle.fill", size: 20, color: Theme.tint)]
                             : [makeIcon("play.circle.fill", size: 20, color: Theme.tint)], spacing: 8)
            })
        }
        sections.append(FormSection(id: "nearby", header: L("In der Nähe"), rows))
        return sections
    }
}

/** Gehörte Geschichten: nachlesen, einzeln oder alle vergessen. */
final class HeardStoriesViewController: FormViewController {
    private var stories = GuideHistory.list()

    init() { super.init(title: L("Schon gehört")) }

    required init?(coder: NSCoder) { fatalError() }

    override func makeSections() -> [FormSection] {
        guard !stories.isEmpty else {
            return [FormSection(id: "empty", [FormRow.plain(L("Noch keine Geschichten gehört."), id: "empty").with { $0.titleColor = Theme.secondaryLabel }])]
        }
        let rows = stories.map { story -> FormRow in
            let category = GuideCategory(rawValue: story.category) ?? .sight
            let icon = FormIcon(category.symbol, UIColor(hex: category.colorHex))
            let row: FormRow
            if let url = story.url.flatMap({ URL(string: $0) }) {
                row = FormRow.button(story.name, id: "story:" + story.id, icon: icon, role: .plain, subtitle: Fmt.smart(story.date)) { UIApplication.shared.open(url) }
                row.trailingView(key: "safari") { makeIcon("safari", size: 18, color: Theme.tint) }
            } else {
                row = FormRow.plain(story.name, id: "story:" + story.id, subtitle: Fmt.smart(story.date), icon: icon)
            }
            return row.swipe([.delete { [weak self] in
                GuideHistory.remove(id: story.id)
                self?.stories = GuideHistory.list()
                self?.reload()
            }])
        }
        return [FormSection(id: "stories", rows), FormSection(id: "clear", [
            FormRow.button(L("Alle vergessen"), role: .destructive) { [weak self] in
                self?.confirm(L("Alle gehörten Geschichten vergessen? Sie werden dann wieder erzählt."), action: L("Alle vergessen")) {
                    GuideHistory.clear()
                    self?.stories = []
                    self?.reload()
                }
            },
        ])]
    }
}
