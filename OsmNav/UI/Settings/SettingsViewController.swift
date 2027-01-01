import UIKit

// MARK: - Übersicht

/** Einstellungen: Kopfkarte mit App-Infos, darunter je Bereich eine Zeile mit aktuellem Wert. */
final class SettingsViewController: SettingsPage {
    private let openTrips: () -> Void
    private var language = AppLanguage.selected

    init(model: AppModel, openTrips: @escaping () -> Void) {
        self.openTrips = openTrips
        super.init(L("Einstellungen"), model: model)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func makeSections() -> [FormSection] {
        let s = settings
        let header = FormRow.custom(id: "header", bare: true, make: { SettingsHeaderCard() }, update: { [weak self] view in
            guard let self = self else { return }
            let card = view as? SettingsHeaderCard
            card?.update(self.settings)
            card?.onTap = { [weak self] in
                guard let self = self else { return }
                self.navigationController?.pushViewController(AboutViewController(model: self.model), animated: true)
            }
        })
        let languageRow = FormRow.picker(L("Sprache"), id: "language", icon: FormIcon("globe", SysColor.blue),
                                         options: [(L("Wie iPhone"), AppLanguage.system), ("Deutsch", AppLanguage.de), ("English", AppLanguage.en)],
                                         selection: Bind(get: { [weak self] in self?.language ?? .system }, set: { [weak self] value in
                                             guard let self = self, value != self.language else { return }
                                             self.language = value
                                             AppLanguage.select(value)
                                             self.languageChanged()
                                         }))
        return [
            FormSection(id: "header", [header]),
            FormSection(id: "look", header: L("Aussehen"),
                        footer: L("Neues Design: aufgeräumter Startbildschirm mit einem „Mehr“-Knopf statt zwei Knopfspalten und einem kompakten Routen-Panel. Die Navigation bleibt gleich."), [
                link(L("Karte"), "map.fill", SysColor.green, value: "\(s.mapEngine == .vector ? "MapLibre" : "OSM") · \(s.mapTheme.label)") { Self.mapPage($0) },
                link(L("Design & Farben"), "paintpalette.fill", SysColor.pink, dots: [s.accentHex, s.resolvedHudBackgroundHex, s.routeHex]) { Self.designPage($0) },
                toggle(L("Neues Design (Beta)"), "sparkles", SysColor.purple, \.newDesign),
                languageRow,
            ]),
            FormSection(id: "travel", header: L("Unterwegs"), [
                link(L("Navigation"), "location.north.line.fill", SysColor.blue, value: s.routingProfile.label) { Self.navigationPage($0) },
                link(L("Sprachausgabe"), "speaker.wave.2.fill", SysColor.orange, value: s.voiceEnabled ? L("An") : L("Aus")) { VoiceSettingsPage(model: $0) },
                link(L("Tempolimit"), "gauge.medium", SysColor.red,
                     value: s.showSpeedLimit ? (s.speedWarning ? L("Mit Warnung") : L("An")) : L("Aus")) { Self.speedPage($0) },
                link(L("Suche & Orte"), "magnifyingglass", SysColor.purple) { Self.searchPage($0) },
                link("OpenStreetMap", "exclamationmark.bubble.fill", SysColor.teal) { OsmViewController(model: $0) },
                link(L("Musik"), "music.note", SysColor.pink, value: s.musicButton ? L("An") : L("Aus")) { Self.musicPage($0) },
            ]),
            FormSection(id: "data", header: L("Daten"), [
                FormRow.button(L("Fahrtenbuch"), icon: FormIcon("book.closed.fill", SysColor.brown), role: .plain) { [weak self] in
                    guard let self = self else { return }
                    let open = self.openTrips
                    self.dismiss(animated: true) { open() }
                }.with { $0.accessory = .disclosureIndicator },
                link(L("Datensicherung"), "externaldrive.fill", SysColor.cyan) { BackupSettingsPage(model: $0) },
                link(L("Über LumoGo"), "info.circle.fill", SysColor.blue) { AboutViewController(model: $0) },
            ]),
            FormSection(id: "reset", footer: L("Favoriten, Suchverlauf, Fahrtenbuch und Offline-Karten bleiben erhalten.\n\nKartendaten © OpenStreetMap-Mitwirkende (ODbL) · Kacheln: OpenFreeMap © OpenMapTiles · Routing: OSRM · Meiden: © openrouteservice.org by HeiGIT, Valhalla (FOSSGIS) · Suche: Photon, Nominatim, Overpass · Höhen: Open-Elevation · Wetter: Weather data by Open-Meteo.com (CC BY 4.0) · Regenradar und Unwetterwarnungen: Deutscher Wetterdienst (CC BY 4.0) · Kennzeichen: Wikipedia (CC BY-SA 4.0) · Spritpreise: Tankerkönig / MTS-K (CC BY 4.0) · Verkehr: Autobahn GmbH des Bundes"), [
                FormRow.button(L("Alle Einstellungen zurücksetzen"), icon: FormIcon("arrow.counterclockwise", SysColor.gray), role: .destructive) { [weak self] in
                    self?.confirm(L("Alle Einstellungen auf Standard zurücksetzen?"), action: L("Zurücksetzen")) {
                        self?.settings.resetAll()
                    }
                },
            ]),
        ]
    }

    /** iOS lädt eine andere Sprache erst beim nächsten Start der App. */
    private func languageChanged() {
        let alert = UIAlertController(title: L("Sprache geändert"),
                                      message: L("Die neue Sprache gilt ab dem nächsten Öffnen von LumoGo — für Oberfläche, Ansagen und Stimme. Widgets folgen nach ihrer nächsten Aktualisierung."),
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: L("Später"), style: .cancel))
        alert.addAction(UIAlertAction(title: L("App jetzt beenden"), style: .default) { _ in exit(0) })
        topmost.present(alert, animated: true)
    }

    // MARK: Karte

    static func mapPage(_ model: AppModel) -> UIViewController {
        SettingsPage(L("Karte"), model: model) { page in
            let s = page.settings
            let offline = s.fullyOffline ? L("Komplett offline") : (s.offlineMapsOnly ? L("Nur Offline-Karten") : L("Aus"))
            return [FormSection(id: "map", [
                page.link(L("Kartenstil"), "map.fill", SysColor.green, value: "\(s.mapEngine == .vector ? "MapLibre" : "OSM") · \(s.mapTheme.label)") { mapStylePage($0) },
                page.link(L("Offline"), "wifi.slash", SysColor.gray, value: offline) { mapOfflinePage($0) },
                page.link(L("Standort"), "location.fill", SysColor.blue) { mapLocationPage($0) },
            ])]
        }
    }

    static func mapStylePage(_ model: AppModel) -> UIViewController {
        SettingsPage(L("Kartenstil"), model: model) { page in
            let s = page.settings
            var sections = [FormSection(id: "style",
                                        footer: s.mapEngine == .osm ? L("Klassische OpenStreetMap-Karte: flach (ohne 3D-Neigung). Offline-Karten werden hier nicht angezeigt (der OSM-Server erlaubt keine Massen-Downloads) — Offline-Suche und Offline-Routing funktionieren trotzdem.") : nil, [
                FormRow.picker(L("Karte"), id: "mapEngine", icon: FormIcon("map.fill", SysColor.green),
                               options: MapEngine.allCases.map { ($0.label, $0) },
                               selection: Bind(get: { [weak page] in page?.settings.mapEngine ?? .vector }, set: { [weak page] engine in
                                   guard let page = page else { return }
                                   // OSM-Karte gibt es offline nicht: bei „Komplett offline“ erst nachfragen.
                                   guard engine == .osm, page.settings.fullyOffline else {
                                       page.settings.mapEngine = engine
                                       return
                                   }
                                   DispatchQueue.main.async { confirmOsmOnline(on: page) }
                               })),
                page.picker(L("Hell / Dunkel"), "circle.lefthalf.filled", SysColor.indigo, options: MapTheme.allCases.map { ($0.label, $0) }, \.mapTheme),
            ])]
            if s.mapEngine == .osm {
                sections.append(FormSection(id: "osm", header: L("Darstellung"), footer: L("Drehbar: mit zwei Fingern drehen, in der Navigation zeigt die Karte in Fahrtrichtung. Aus = immer Norden oben. Beschriftungen drehen sich bei dieser Karte mit."), [
                    page.toggle(L("Karte drehbar"), "arrow.triangle.2.circlepath", SysColor.teal, \.osmRotatable),
                    page.toggle(L("Kompass-Knopf"), "safari.fill", SysColor.red, \.showCompassButton),
                ]))
            } else {
                sections.append(FormSection(id: "vector", header: L("Darstellung"), [
                    page.toggle(L("3D-Ansicht beim App-Start"), "view.3d", SysColor.blue, \.start3D),
                    page.toggle(L("3D-Gebäude"), "building.2.fill", SysColor.brown, \.buildings3D),
                    page.toggle(L("Bushaltestellen"), "bus.fill", SysColor.green, \.busStops),
                    page.toggle(L("Bahn- & Straßenbahn-Haltestellen"), "tram.fill", SysColor.purple, \.railStops),
                    page.toggle(L("Straßennamen hervorheben"), "textformat.size", SysColor.indigo, \.emphasizeStreetNames),
                    page.toggle(L("Autobahnen breiter zeichnen"), "road.lanes", SysColor.orange, \.widerMotorways),
                    page.toggle(L("Kompass-Knopf"), "safari.fill", SysColor.red, \.showCompassButton),
                ]))
            }
            sections.append(FormSection(id: "rain", footer: L("Regen der letzten Minuten als Farbe auf der Karte. Alle 5 Minuten kommt ein neues Bild, das Laden dauert meist 10 bis 40 Sekunden. Umkreis: rund um deinen Standort, die Karte wandert beim Fahren mit; dafür geht der ungefähre Standort an den Wetterdienst. Nur Deutschland und nur online. Quelle: Deutscher Wetterdienst."), [
                page.toggle(L("Regenradar"), "cloud.rain.fill", SysColor.blue, \.rainRadar),
                s.rainRadar ? page.toggle(L("Ganz Deutschland"), "map.fill", SysColor.teal, \.rainRadarGermany) : nil,
                s.rainRadar && !s.rainRadarGermany
                    ? FormRow.slider(L("Umkreis"), id: "rainRadius", value: s.bind(\.rainRadarRadius), in: 25...200, step: 5,
                                     valueText: "\(Int(s.rainRadarRadius)) km") : nil,
            ]))
            sections.append(FormSection(id: "fps", footer: L("30 fps läuft gleichmäßig. 60 fps ist flüssiger, wenn das iPhone es schafft; auf dem iPhone 6/6s werden die 3D-Gebäude dann ausgeblendet, sonst ruckelt es."), [
                page.picker(L("Bildrate"), "speedometer", SysColor.blue, options: [(L("30 fps (gleichmäßig)"), 30), (L("60 fps"), 60)], \.glassFps),
            ]))
            return sections
        }
    }

    /** Wechsel zur OSM-Karte bei „Komplett offline“: nur mit Rückfrage, dann Offline-Modus aus. */
    private static func confirmOsmOnline(on page: SettingsPage) {
        let alert = UIAlertController(title: L("Komplett offline ausschalten?"),
                                      message: L("Die OSM-Karte gibt es nicht offline — mit „Komplett offline“ bliebe sie leer. Zur OSM-Karte wechseln und „Komplett offline“ ausschalten? Routing, Suche und Karte nutzen dann wieder das Internet."),
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: L("Nein"), style: .cancel) { _ in page.reload() })
        alert.addAction(UIAlertAction(title: L("Ja"), style: .default) { _ in
            page.settings.fullyOffline = false
            page.settings.mapEngine = .osm
            page.reload()
        })
        page.topmost.present(alert, animated: true)
    }

    /**
     * Alles zu Offline an EINER Stelle (früher: Modus unter Karte, Datenquelle unter Navigation → Mehr,
     * Pakete nur über den Hauptbildschirm): Modus, Offline-Karten, Quelle für Suche & Routing.
     */
    static func mapOfflinePage(_ model: AppModel) -> UIViewController {
        SettingsPage(L("Offline"), model: model) { page in
            let s = page.settings
            let manager = OfflineMapsManager.shared
            let modeFooter = s.mapEngine == .osm && (s.offlineMapsOnly || s.fullyOffline)
                ? L("Achtung: Offline-Pakete gibt es nur für die Vektorkarte (MapLibre) — die OSM-Karte bleibt offline leer. Oben „MapLibre“ wählen.")
                : L("Nur Offline-Karten: Die Karte lädt nichts aus dem Internet und zeigt nur heruntergeladene Gebiete (spart Datenvolumen). Komplett offline: auch Routing, Suche und Ort-Infos nur aus den Offline-Daten. Eigene Offline-Downloads funktionieren trotzdem.")
            // „Komplett offline“ schließt „Nur Offline-Karten“ ein — der Schalter zeigt dann „an“ (früher
            // stand er ausgegraut auf „aus“, obwohl die Karte offline war).
            let mapsOnly = FormRow.toggle(L("Nur Offline-Karten verwenden"), id: "offlineMapsOnly", icon: FormIcon("map", SysColor.gray),
                                          isOn: Bind(get: { [weak page] in (page?.settings.offlineMapsOnly ?? false) || (page?.settings.fullyOffline ?? false) },
                                                     set: { [weak page] in page?.settings.offlineMapsOnly = $0 }))
                .disabled(s.fullyOffline)

            let packCount = manager.packs.count
            let totalBytes = manager.packs.reduce(Int64(0)) { $0 + Int64($1.bytes) }
            let packsValue = packCount == 0 ? L("Keine") : L("%lld · %@", packCount, ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file))
            var mapRows: [FormRow] = [
                page.link(L("Offline-Karten verwalten"), "arrow.down.circle.fill", SysColor.blue, value: packsValue) { offlineMapsController($0) },
                page.toggle(L("Neues Design (Beta)"), "sparkles", SysColor.purple, \.offlineNewDesign),
            ]
            if manager.activeDownloadFraction != nil {
                mapRows.insert(FormRow.plain(L("Downloads laufen — es lädt immer nur ein Paket gleichzeitig, weitere warten in der Reihe."), id: "offlineBusy")
                    .labelIcon("arrow.down.circle").with { $0.titleFont = Theme.font(.footnote); $0.titleColor = Theme.secondaryLabel }, at: 1)
            }

            var dataRows: [FormRow] = [
                page.picker(L("Offline-Daten aus"), "point.3.connected.trianglepath.dotted", SysColor.purple, options: OfflineRoadSource.allCases.map { ($0.label, $0) }, \.offlineRoadSource),
                page.toggle(L("Rad- und Fußwege mitladen"), "figure.walk", SysColor.green, \.offlinePaths),
                page.toggle(L("Bau-Details anzeigen"), "stopwatch", SysColor.indigo, \.offlineBuildDetails),
            ]
            if manager.packs.contains(where: { $0.isComplete }) {
                dataRows.append(FormRow.button(L("Daten aller Pakete neu laden"), icon: FormIcon("arrow.clockwise", SysColor.orange)) { [weak page] in
                    page?.confirm(L("Suchdaten und Straßennetz aller Pakete mit den aktuellen Einstellungen neu laden? Die Pakete werden nacheinander bearbeitet."),
                                  action: L("Neu laden"), destructive: false) {
                        OfflineMapsManager.shared.refreshAllPacks()
                    }
                })
            }
            return [
                FormSection(id: "offline", header: L("Modus"), footer: modeFooter, [
                    mapsOnly,
                    page.toggle(L("Komplett offline"), "wifi.slash", SysColor.gray, \.fullyOffline),
                ]),
                FormSection(id: "offlineMaps", header: L("Offline-Karten"),
                            footer: L("Neues Design: Speicherübersicht, Paket-Karten mit Restzeit und Tempo, Gebietswahl mit Größenschätzung. Noch in Arbeit — bei Problemen einfach ausschalten."), mapRows),
                FormSection(id: "offlineRouting", header: L("Suche & Routing offline"), footer: L("Gilt für Offline-Routing UND Offline-Suche. Kartenkacheln: in Sekunden fertig, auch für große Gebiete, Suche mit Adressen und Straßen; Routing ohne Abbiegeverbote und echte Tempolimits (Tempo nach Straßenart, innerorts 50). Overpass: genauere Routing-Daten, Suche nur mit benannten Orten (keine Adressen), aber der Server ist oft überlastet — klappt eine Quelle nicht, wird automatisch die andere versucht. Rad- und Fußwege aus: nur Straßen, kleiner und schneller, reicht fürs Auto; an: auch Feld-, Rad- und Fußwege fürs Fahrrad oder zu Fuß. Gilt für neu geladene Daten — bestehende Pakete mit „Daten aller Pakete neu laden“ aktualisieren. Bau-Details: beim Paket stehen die Zeit fürs Laden der Kacheln (Internet bzw. Speicher) und fürs Bauen (iPhone) und was gerade bremst."), dataRows),
            ]
        }
    }

    /** Offline-Karten im gewählten Design (Einstellungen → Offline → „Neues Design (Beta)“). */
    static func offlineMapsController(_ model: AppModel) -> UIViewController {
        model.settings.offlineNewDesign ? OfflineDownloaderViewController(model: model) : OfflineMapsViewController(model: model)
    }

    static func mapLocationPage(_ model: AppModel) -> UIViewController {
        SettingsPage(L("Standort"), model: model) { page in
            [FormSection(id: "location", header: L("Standort"), footer: L("Einrasten: Der Pfeil sitzt auf der nächsten Straße statt an der ungenauen GPS-Position. Kompass: Im Stand zeigt der Pfeil in die Richtung, in die das iPhone zeigt."), [
                page.toggle(L("Position auf Straße einrasten"), "road.lanes.curved.right", SysColor.blue, \.snapToRoad),
                page.toggle(L("Kompass im Stand"), "location.north.circle.fill", SysColor.teal, \.compassWhenIdle),
            ])]
        }
    }

    // MARK: Design & Farben

    static func designPage(_ model: AppModel) -> UIViewController {
        SettingsPage(L("Design & Farben"), model: model) { page in
            let s = page.settings
            // Beim Einschalten gleich nach dem Zugriff auf Musik fragen, nicht erst während der Fahrt.
            let barWidgets = Bind<Bool>(get: { s.barWidgets }, set: { on in
                s.barWidgets = on
                if on, s.musicButton { MusicControl.shared.requestAccess { _ in } }
            })
            return [
                FormSection(id: "preview", [page.previewRow()]),
                FormSection(id: "areas", [
                    page.link(L("Oberfläche"), "paintbrush.fill", SysColor.pink, dots: [s.accentHex]) { surfaceColorsPage($0) },
                    page.link(L("Navigationsleisten"), "rectangle.fill", SysColor.indigo, dots: [s.resolvedHudBackgroundHex]) { navBarColorsPage($0) },
                    page.link(L("Karte"), "map.fill", SysColor.green, dots: [s.routeHex, s.puckHex]) { mapColorsPage($0) },
                ]),
                FormSection(id: "glass", [
                    page.link(L("Glas-Optik (Beta)"), "drop.fill", SysColor.cyan,
                              value: s.glassEffect ? "\(s.glassFps) fps" : L("Aus")) { glassPage($0) },
                ]),
                FormSection(id: "barWidgets", footer: L("Musik und Wetter sitzen während der Navigation in der unteren Leiste statt als Karten oben: links das Wetter-Symbol mit der Temperatur, darüber eine Musikzeile, solange ein Lied läuft oder pausiert ist. Antippen öffnet das Wetter bzw. den großen Player. Die Knöpfe rechts auf der Karte blenden beides aus und wieder ein."), [
                    FormRow.toggle(L("Neues Widget-Design (Beta)"), id: "toggle:barWidgets", icon: FormIcon("rectangle.fill", SysColor.purple), isOn: barWidgets),
                ]),
                FormSection(id: "season", footer: L("Schnee im Winter und im Advent, Feuerwerk an Silvester, Ostereier zu Ostern, Blüten im Frühling, Schmetterlinge im Sommer, Laub im Herbst und Kürbisse zu Halloween – über der Karte (ohne Navigation) und im Banner der Einstellungen. Die Figur der Jahreszeit (Schneemann, Strandkorb, Kürbis …) sitzt während der Navigation klein auf der unteren Leiste und wackelt mit den Bewegungen des iPhones. Das Logo ist im Winter verschneit (Schalter aus = immer das normale Logo). Das Symbol auf dem Homescreen wechselt mit der Jahreszeit (verschneit, Weihnachtsbaum, Ostereier, Blüten, Sonne, Laub, Kürbis); iOS zeigt dabei kurz einen Hinweis. Dazu ein Gruß an Feiertagen."), [
                    page.toggle(L("Jahreszeiten-Deko"), "snowflake", SysColor.cyan, \.seasonalDecor),
                    page.settings.seasonalDecor ? page.toggle(L("Schneeflocken & Co. auf der Karte"), "cloud.snow.fill", SysColor.blue, \.seasonalMapParticles) : nil,
                    page.settings.seasonalDecor ? page.toggle(L("Schnee & Co. im Banner"), "sparkles", SysColor.teal, \.seasonalParticles) : nil,
                    page.settings.seasonalDecor ? page.toggle(L("Figur während der Navigation"), "figure.wave", SysColor.orange, \.seasonalNavMascot) : nil,
                    page.settings.seasonalDecor ? page.toggle(L("Logo im Jahreszeiten-Look"), "app.badge.fill", SysColor.indigo, \.seasonalLogo) : nil,
                    page.settings.seasonalDecor ? page.toggle(L("Homescreen-Symbol im Jahreszeiten-Look"), "apps.iphone", SysColor.purple, \.seasonalAppIcon) : nil,
                ]),
                FormSection(id: "reset", [
                    FormRow.button(L("Farben zurücksetzen"), role: .destructive) { [weak page] in
                        page?.confirm(L("Alle Farben auf Standard zurücksetzen?"), action: L("Zurücksetzen")) {
                            page?.settings.resetColors()
                        }
                    },
                ]),
            ]
        }
    }

    /** Nachgebautes „Liquid Glass“ (UI/LiquidGlass.swift): Bildrate, Modell, Lichtbrechung, Milchglas, Neigung. */
    static func glassPage(_ model: AppModel) -> UIViewController {
        SettingsPage(L("Glas-Optik (Beta)"), model: model) { page in
            let s = page.settings
            // Einschalten nur nach Rückfrage mit Warnung (Beta, kann auf älteren iPhones ruckeln).
            let isOn = Bind<Bool>(get: { [weak page] in page?.settings.glassEffect ?? false }, set: { [weak page] on in
                guard let page = page else { return }
                if on {
                    confirmGlass(on: page) { accepted in
                        if accepted { page.settings.glassEffect = true }
                        page.reload()
                    }
                } else {
                    page.settings.glassEffect = false
                }
            })
            var rows = [FormRow.toggle(L("Glas-Optik (Beta)"), id: "glassEffect", icon: FormIcon("drop.fill", SysColor.cyan), isOn: isOn),
                        FormRow.plain(glassWarning, id: "glassWarning").with {
                            $0.titleFont = Theme.font(.footnote)
                            $0.titleColor = SysColor.red
                        }]
            if s.glassEffect {
                rows.append(page.picker(L("Bildrate"), "speedometer", SysColor.blue,
                                        options: [(L("30 fps"), 30), (L("60 fps"), 60)], \.glassFps))
                rows.append(page.picker(L("iPhone-Modell"), "gauge.medium", SysColor.gray,
                                        options: GlassDevice.allCases.map { ($0.label, $0) }, \.glassDevice))
                rows.append(FormRow.slider(L("Lichtbrechung"), id: "glassRefraction", icon: FormIcon("circle.lefthalf.filled", SysColor.indigo),
                                           value: s.bind(\.glassRefraction), in: 0...1,
                                           valueText: "\(Int((s.glassRefraction * 100).rounded())) %"))
                rows.append(FormRow.slider(L("Milchglas"), id: "glassFrost", icon: FormIcon("drop.fill", SysColor.teal),
                                           value: s.bind(\.glassFrost), in: 0...1,
                                           valueText: "\(Int((s.glassFrost * 100).rounded())) %"))
                rows.append(page.toggle(L("Licht folgt der Neigung"), "sun.max.fill", SysColor.yellow, \.glassTiltLight))
            }
            return [FormSection(id: "glass", header: L("Glas-Optik (Beta)"), footer: L("Suchleiste, Knöpfe und Navi-Leisten werden zu Glas wie bei Apple: Die Karte scheint deckungsgleich durch, leicht verschwommen; zum Rand hin wird das Licht gebogen, mit dünnem Lichtrand. Bildrate: 30 fps = volle Glas-Qualität, 60 fps = flüssiger, halbe Auflösung. Die Bildrate gilt auch für die Karte (wie unter Kartenstil). Das iPhone-Modell bestimmt die Auflösung (iPhone 6 = niedrigste). Milchglas: mehr Unschärfe und Tönung = besser lesbar."), rows)]
        }
    }

    private static var glassWarning: String {
        L("Beta: Die Glas-Optik ist noch in Erprobung. Auf älteren iPhones (z. B. iPhone 6) kann die Karte ruckeln, das Glas hinterherhinken, das iPhone warm werden und der Akku schneller leer sein.")
    }

    /** Rückfrage vor dem Einschalten — Warnung in roter Schrift. */
    private static func confirmGlass(on page: UIViewController, _ done: @escaping (Bool) -> Void) {
        let alert = UIAlertController(title: L("Glas-Optik (Beta) einschalten?"), message: glassWarning, preferredStyle: .alert)
        // Rote Schrift für die Warnung (UIAlertController bietet dafür keinen öffentlichen Weg).
        if alert.responds(to: NSSelectorFromString("setAttributedMessage:")) {
            let style = NSMutableParagraphStyle()
            style.alignment = .center
            alert.setValue(NSAttributedString(string: glassWarning, attributes: [
                .foregroundColor: SysColor.red,
                .font: UIFont.systemFont(ofSize: 13),
                .paragraphStyle: style,
            ]), forKey: "attributedMessage")
        }
        alert.addAction(UIAlertAction(title: L("Nein"), style: .cancel) { _ in done(false) })
        alert.addAction(UIAlertAction(title: L("Ja"), style: .default) { _ in done(true) })
        page.present(alert, animated: true)
    }

    static func surfaceColorsPage(_ model: AppModel) -> UIViewController {
        SettingsPage(L("Oberfläche"), model: model) { page in
            let s = page.settings
            return [
                FormSection(id: "preview", [page.previewRow()]),
                FormSection(id: "colors", header: L("Oberfläche"), footer: L("Oberflächenfarbe = gefüllte Knöpfe. „Text & Links“ = Text-Knöpfe wie „Fertig“, Schalter und Auswahl. „Automatisch“ hält alle Schrift lesbar — auch bei Weiß oder Gelb."), [
                    page.colorRow(L("Oberflächenfarbe"), "paintbrush.fill", hex: s.bind(\.accentHex).asOptional),
                    page.colorRow(L("Schrift auf Knöpfen"), "textformat", hex: s.bind(\.buttonTextHex), autoHex: HexColor.contrastText(on: s.accentHex)),
                    page.colorRow(L("Text & Links"), "link", hex: s.bind(\.textTintHex), autoHex: HexColor.readable(s.accentHex, dark: Theme.isDark)),
                ]),
            ]
        }
    }

    static func navBarColorsPage(_ model: AppModel) -> UIViewController {
        SettingsPage(L("Navigationsleisten"), model: model) { page in
            let s = page.settings
            return [
                FormSection(id: "preview", [page.previewRow()]),
                FormSection(id: "bars", header: L("Navigationsleisten"), [
                    page.colorRow(L("Hintergrund"), "rectangle.fill", hex: s.bind(\.hudBackgroundHex), autoHex: HexColor.darker(s.accentHex)),
                    page.colorRow(L("Schriftfarbe"), "character", hex: s.bind(\.hudTextHex), autoHex: HexColor.contrastText(on: s.resolvedHudBackgroundHex)),
                    page.toggle(L("Große Schrift"), "textformat.size.larger", SysColor.indigo, \.largeHud),
                    FormRow.slider(L("Deckkraft"), id: "opacity", icon: FormIcon("circle.lefthalf.filled", SysColor.gray),
                                   value: s.bind(\.hudOpacity), in: 0.6...1, valueText: "\(Int((s.hudOpacity * 100).rounded())) %"),
                ]),
            ]
        }
    }

    static func mapColorsPage(_ model: AppModel) -> UIViewController {
        SettingsPage(L("Karte"), model: model) { page in
            let s = page.settings
            return [
                FormSection(id: "preview", [page.previewRow()]),
                FormSection(id: "mapColors", header: L("Karte"), [
                    page.colorRow(L("Routenlinie"), "point.topleft.down.curvedto.point.bottomright.up.fill", hex: s.bind(\.routeHex).asOptional),
                    page.colorRow(L("Standort-Pfeil"), "location.north.fill", hex: s.bind(\.puckHex).asOptional),
                ]),
            ]
        }
    }

    // MARK: Musik

    static func musicPage(_ model: AppModel) -> UIViewController {
        SettingsPage(L("Musik"), model: model) { page in
            [
                FormSection(id: "music", header: L("Musik-Knopf"), footer: L("Der Knopf rechts auf der Karte öffnet die Musik-Steuerung: Cover, Titel, Play/Pause, Lied vor/zurück und Spulen. Gesteuert wird die Musik-App von Apple (Apple Music und Lieder auf dem iPhone) — Spotify & Co. lassen sich unter iOS von anderen Apps aus nicht steuern. „Als Nächstes“ kennt LumoGo nur bei Alben/Playlists, die im Musik-Blatt gestartet wurden."), [
                    page.toggle(L("Musik-Knopf auf der Karte"), "music.note", SysColor.pink, \.musicButton),
                    page.picker(L("Spulen um"), "goforward", SysColor.orange, options: MusicSkip.options.map { (L("%lld s", $0), $0) }, \.musicSkipSeconds),
                    page.toggle(L("„Als Nächstes“ anzeigen"), "music.note.list", SysColor.purple, \.musicShowNext),
                    page.toggle(L("Alben/Playlists zufällig abspielen"), "shuffle", SysColor.orange, \.musicShuffle),
                ]),
                FormSection(id: "priority", header: L("Navi hat Vorrang"), footer: L("Während einer Ansage wird die Musik leiser und danach wieder laut. Auf dem Sperrbildschirm gehört das Player-Feld der Musik; die Navigation erscheint dort als Mitteilung (Einstellungen → Navigation → Sperrbildschirm)."), [
                    page.toggle(L("Musik während Ansagen leiser"), "speaker.wave.2.fill", SysColor.red, \.duckMusic),
                ]),
            ]
        }
    }

    // MARK: Navigation

    static func navigationPage(_ model: AppModel) -> UIViewController {
        SettingsPage(L("Navigation"), model: model) { page in
            let s = page.settings
            var avoid: [String] = []
            if s.avoidTolls { avoid.append(L("Maut")) }
            if s.avoidMotorways { avoid.append(L("Autobahn")) }
            if s.avoidFerries { avoid.append(L("Fähren")) }
            return [
                FormSection(id: "plan", header: L("Planung"), [
                    page.link(L("Route"), "signpost.right.and.left.fill", SysColor.blue, value: s.routingProfile.label) { routePage($0) },
                    page.link(L("Route meiden"), "arrow.triangle.branch", SysColor.teal, value: avoid.isEmpty ? L("Aus") : avoid.joined(separator: ", ")) { avoidPage($0) },
                    page.link(L("Fahrzeugprofil"), "box.truck.fill", SysColor.orange, value: s.vehicleProfile ? L("An") : L("Aus")) { vehiclePage($0) },
                    page.link(L("Spritkosten"), "eurosign.circle.fill", SysColor.green, value: s.fuelCostEnabled ? L("An") : L("Aus")) { fuelCostPage($0) },
                ]),
                FormSection(id: "lockScreen", footer: L("Mitteilung: kommt nur, wenn eine Abbiegung bevorsteht (ab 1 km), und wird bei jedem neuen Hinweis ersetzt; auf langen Geraden kommt nichts. Geht auch neben Musik; der Bildschirm geht dabei kurz an. Wie Musik-Player: Pfeil, Hinweis und Ankunft im Player-Feld, weckt den Bildschirm nicht — läuft beim Losfahren schon Musik, kommt stattdessen die Mitteilung (sonst würde die Musik angehalten)."), [
                    page.picker(L("Sperrbildschirm"), "lock.fill", SysColor.gray, options: LockScreenMode.allCases.map { ($0.label, $0) }, \.lockScreenMode),
                ]),
                FormSection(id: "restScreen", header: L("Ruhe-Bildschirm"), footer: L("Vollbild-Navi wie bei Apple Karten: schwarzer Bildschirm mit großem Pfeil, Entfernung, Straße und Tempo, gedimmt; kurz vor dem Abbiegen wird er hell. Erscheint, wenn du während der Navigation eine Weile nichts antippst, und nach dem Entsperren. Antippen bringt die Karte zurück. Auf dem gesperrten iPhone selbst dürfen nur Apps von Apple so eine Anzeige zeigen – dort steht die Navigation als Mitteilung oder im Player-Feld."), [
                    page.picker(L("Ruhe-Bildschirm nach"), "moon.fill", SysColor.indigo,
                                options: [(L("Aus"), 0)] + [10, 20, 30, 60].map { (L("%lld s", $0), $0) }, \.restScreenSeconds),
                    page.toggle(L("Nach dem Entsperren zeigen"), "lock.open.fill", SysColor.gray, \.restScreenOnUnlock),
                ]),
                FormSection(id: "driving", header: L("Während der Fahrt"), [
                    page.link(L("Anzeige"), "rectangle.on.rectangle", SysColor.indigo) { navDisplayPage($0) },
                    page.link(L("Führung"), "arrow.turn.up.right", SysColor.orange) { navGuidancePage($0) },
                    page.link(L("Warnungen"), "exclamationmark.triangle.fill", SysColor.yellow) { navWarningsPage($0) },
                    page.link(L("Verkehrslage"), "car.2.fill", SysColor.red, value: s.trafficAnyEnabled ? L("An") : L("Aus")) { trafficPage($0) },
                    page.link(L("Siri & Teilen"), "mic.fill", SysColor.purple) { SiriSettingsPage(model: $0) },
                ]),
                FormSection(id: "longTrip", header: L("Lange Fahrt"), [
                    page.link(L("Reiseführer"), "headphones", SysColor.orange, value: s.travelGuide ? L("An") : L("Aus")) { guidePage($0) },
                    page.link(L("Grenzen, Planer & Andenken"), "suitcase.fill", SysColor.teal) { longTripPage($0) },
                ]),
                FormSection(id: "more", header: L("Mehr"), [
                    page.link(L("Probefahrt"), "play.rectangle.fill", SysColor.purple, value: s.demoDrive ? L("An") : L("Aus")) { demoPage($0) },
                    page.link(L("Parken & Fahrtenbuch"), "car.fill", SysColor.brown) { parkingTripsPage($0) },
                    page.link(L("Offline-Routing"), "point.3.connected.trianglepath.dotted", SysColor.gray, value: s.offlineRoadSource.label) { offlineRoutingPage($0) },
                ]),
            ]
        }
    }

    static func routePage(_ model: AppModel) -> UIViewController {
        SettingsPage(L("Route"), model: model) { page in
            let s = page.settings
            return [
                FormSection(id: "route", header: L("Route"), footer: L("Routenvorschau: Anweisungsliste und Höhenprofil vor dem Start. Wetter: Vorhersage für die Durchfahrtszeit (Open-Meteo) — am Ziel und erster Regen unterwegs. GPX-Spur: Originalspur einer importierten Tour gestrichelt (Touren: Favoriten & Routen → „GPX-Tour importieren“). Route offline sichern (Routen-Panel → „Mehr“): Karte, Suche und Straßennetz in einem 4 km breiten Streifen entlang der Route laden — für Funklöcher und Ausland; erscheint unter Offline-Karten. Ankommen um: Losfahrzeit aus Wunsch-Ankunft, Fahrzeit und Puffer, mit Erinnerung (Tippen startet die Navigation). Kalender: Termine mit Ort der nächsten 48 Stunden in „Favoriten & Routen“ und „Ankommen um …“."), [
                    page.picker(L("Standard-Profil"), s.routingProfile.symbol, SysColor.blue, options: RoutingProfile.allCases.map { ($0.label, $0) }, \.routingProfile),
                    page.toggle(L("Alternativrouten anbieten"), "arrow.triangle.branch", SysColor.teal, \.alternativeRoutes),
                    page.toggle(L("Routenvorschau"), "list.bullet.rectangle.fill", SysColor.indigo, \.routePreviewEnabled),
                    page.toggle(L("Wetter auf der Route"), "cloud.sun.fill", SysColor.cyan, \.routeWeather),
                    page.toggle(L("Wetter-Knopf auf der Karte"), "cloud.sun.rain.fill", SysColor.blue, \.weatherButton),
                    page.toggle(L("„Route offline sichern“"), "arrow.down.circle.fill", SysColor.purple, \.routeOffline),
                    page.toggle(L("„Ankommen um …“"), "alarm.fill", SysColor.orange, \.arrivalPlanner),
                    page.toggle(L("Termine aus dem Kalender"), "calendar", SysColor.red, \.calendarTrips),
                    page.toggle(L("GPX-Spur auf der Karte"), "point.topleft.down.curvedto.point.bottomright.up", SysColor.orange, \.showTourTrack),
                ]),
                FormSection(id: "goals", header: L("Ziele & Zwischenstopps"), footer: L("Zurück zum Start: Nach einer Fahrt steht bis zu 24 Stunden lang unter der Suchleiste ein Knopf, der dich mit einem Tipp zum Startpunkt zurückbringt (auch per Siri: „LumoGo zurück zum Start“). Reihenfolge optimieren: Ab zwei Zwischenstopps bringt ein Tipp die Stopps in die kürzeste Reihenfolge, das Ziel bleibt zuletzt; geht auch mit sehr vielen Stopps und ohne Internet (dann grob nach Luftlinie). Umsortieren: Ziele mit dem Griff rechts verschieben, die Route wird danach gleich neu berechnet."), [
                    page.toggle(L("„Zurück zum Start“ anbieten"), "arrow.uturn.backward.circle.fill", SysColor.blue, \.returnTripChip),
                    page.toggle(L("„Reihenfolge optimieren“"), "wand.and.stars", SysColor.purple, \.optimizeStopsButton),
                    page.toggle(L("Nach Umsortieren neu berechnen"), "arrow.up.arrow.down", SysColor.orange, \.recalcAfterReorder),
                ]),
                FormSection(id: "along", header: L("Auf der Route suchen"), footer: L("Lupe in der Navi-Leiste bzw. „Auf der Route“ vor dem Start: Tankstellen, Rastplätze, Supermärkte, Toiletten, Essen, Parken, Ladesäulen entlang der Strecke — mit Umweg in Minuten; Antippen fügt einen Zwischenstopp ein. Größere Bereiche dauern länger."), [
                    page.picker(L("Voraus suchen"), "magnifyingglass", SysColor.blue, options: [25, 50, 100, 200].map { ("\($0) km", $0) }, \.alongRouteKm),
                    page.picker(L("Neben der Route"), "arrow.left.and.right", SysColor.teal,
                                options: [300, 600, 1000, 2000].map { ($0 >= 1000 ? "\($0 / 1000) km" : "\($0) m", $0) }, \.alongRouteCorridor),
                ]),
                FormSection(id: "habits", header: L("Gewohnte Strecken"), footer: L("Lernen: Fährst du von ungefähr demselben Start zum selben Ziel mindestens zweimal gleich (und öfter als anders), schlägt LumoGo diese Strecke zuerst vor — auch wenn die Berechnung eine andere für besser hält. Gelernt wird nur bei Ankunft, mit dem Auto und bei einem Ziel ohne Zwischenstopp; alles bleibt auf dem Gerät. Kürzere Strecke: bei Alternativrouten die kürzeste wählen, wenn sie höchstens etwa 12 % länger dauert."), [
                    page.toggle(L("Meine Strecken lernen"), "brain.head.profile", SysColor.purple, \.learnRoutes),
                    page.toggle(L("Kürzere Strecke bevorzugen"), "arrow.triangle.swap", SysColor.teal, \.preferShorterRoute),
                    FormRow.button(L("Gelernte Strecken löschen"), icon: FormIcon("trash.fill", SysColor.red), role: .destructive,
                                   value: "\(RouteHabitStore.count)") { [weak page] in
                        RouteHabitStore.clear()
                        page?.reload()
                    },
                ]),
            ]
        }
    }

    /** Verkehrslage (Autobahn GmbH): jede Funktion einzeln schaltbar; Änderungen laden die Meldungen neu. */
    static func trafficPage(_ model: AppModel) -> UIViewController {
        SettingsPage(L("Verkehrslage"), model: model) { page in
            let s = page.settings
            func toggle(_ title: String, _ symbol: String, _ color: UIColor, _ keyPath: ReferenceWritableKeyPath<AppSettings, Bool>) -> FormRow {
                FormRow.toggle(title, id: "toggle:\(keyPath.hashValue)", icon: FormIcon(symbol, color),
                               isOn: Bind(get: { s[keyPath: keyPath] }, set: { [weak model] in
                                   s[keyPath: keyPath] = $0
                                   model?.trafficSettingsChanged()
                               }))
            }
            var jamRows: [FormRow] = [toggle(L("Stau-Umfahrung vorschlagen"), "arrow.triangle.turn.up.right.diamond.fill", SysColor.red, \.trafficJamDetour)]
            if s.trafficJamDetour {
                jamRows.append(page.picker(L("Mindestens sparen"), "timer", SysColor.orange,
                                           options: [3, 5, 10, 15, 20].map { (L("%lld min", $0), $0) }, \.trafficJamDetourMinutes))
                jamRows.append(page.toggle(L("Ohne Nachfrage übernehmen"), "bolt.fill", SysColor.yellow, \.trafficJamDetourAuto))
            }
            return [
                FormSection(id: "onRoute", header: L("Auf der Route"), footer: L("Liegt eine Meldung auf deiner Route, erscheint etwa 3 km vorher ein Hinweis in der Navi-Leiste, bei Staus mit dem gemeldeten Zeitverlust. Die Ansage kommt etwa eine Minute vorher. Gilt nur in der Fahrtrichtung, in der du unterwegs bist."), [
                    toggle(L("Stau & Unfälle"), "car.2.fill", SysColor.red, \.trafficJams),
                    toggle(L("Sperrungen"), "nosign", UIColor(red: 0.45, green: 0.05, blue: 0.05, alpha: 1), \.trafficClosures),
                    toggle(L("Baustellen"), "hammer.fill", SysColor.orange, \.trafficRoadworks),
                    toggle(L("Meldungen ansagen"), "speaker.wave.2.fill", SysColor.blue, \.trafficVoice),
                ]),
                FormSection(id: "planning", header: L("Planung"), footer: L("Verzögerung: Der gemeldete Reisezeitverlust der Staus vor dir wird auf die Ankunftszeit aufgeschlagen. Verkehrslage vor dem Start: Im Routen-Panel steht, wie viele Staus, Sperrungen und Baustellen auf der Route liegen; antippen zeigt die Liste. Sperrung umfahren: Liegt eine Vollsperrung auf der Route, kann die Route darum herum neu berechnet werden."), [
                    toggle(L("Verzögerung in Ankunftszeit"), "clock.badge.exclamationmark", SysColor.orange, \.trafficDelayEta),
                    toggle(L("Verkehrslage vor dem Start"), "list.bullet.rectangle.fill", SysColor.indigo, \.trafficRoutePanel),
                    toggle(L("„Sperrung umfahren“ anbieten"), "arrow.triangle.turn.up.right.diamond.fill", SysColor.teal, \.trafficDetour),
                ]),
                FormSection(id: "jamDetour", header: L("Stau-Umfahrung"), footer: L("Liegt während der Fahrt ein Stau mit gemeldetem Zeitverlust vor dir, rechnet LumoGo eine Route an ihm vorbei. Spart sie mindestens die eingestellte Zeit, erscheint „Umfahrung spart … min“ mit Übernehmen/Nein und eine Ansage; der Vorschlag verschwindet nach 90 Sekunden. Ohne Nachfrage: Die Umfahrung wird gleich übernommen. Per Siri: „LumoGo Stau umfahren“.") + "\n\n" + L("Auf diesem iOS braucht die Umfahrung einen OpenRouteService-Schlüssel (Navigation → Route meiden)."), jamRows),
                FormSection(id: "trafficMap", header: L("Karte"), footer: L("Zeigt Staus (rot), stockenden Verkehr (orange), Sperrungen (dunkelrot) und Baustellen (gestrichelt) auf den Autobahnen deiner Route, in beiden Richtungen. Antippen zeigt die Meldung.\n\nDaten: Autobahn GmbH des Bundes (verkehr.autobahn.de), kostenlos und ohne Anmeldung. Nur deutsche Autobahnen, nur mit Profil Auto und Internet. Es gibt keine Live-Geschwindigkeit auf allen Straßen; die Route selbst wird weiterhin ohne Verkehr berechnet. Während der Fahrt wird alle 5 Minuten aktualisiert."), [
                    toggle(L("Meldungen auf der Karte"), "map.fill", SysColor.green, \.trafficOnMap),
                    toggle(L("Ladesäulen an der Autobahn"), "bolt.car.fill", SysColor.green, \.trafficChargers),
                    toggle(L("Rast- und Lkw-Parkplätze"), "parkingsign", SysColor.blue, \.trafficParking),
                ]),
            ]
        }
    }

    static func vehiclePage(_ model: AppModel) -> UIViewController {
        SettingsPage(L("Fahrzeugprofil"), model: model) { page in
            let s = page.settings
            func size(_ title: String, _ keyPath: ReferenceWritableKeyPath<AppSettings, Double>, _ range: ClosedRange<Double>,
                      _ step: Double, _ unit: String) -> FormRow {
                FormRow.stepper(title, value: s.bind(keyPath), in: range, step: step).with {
                    $0.value = "\(FormatUtils.decimal(s[keyPath: keyPath], digits: 2)) \(unit)"
                }
            }
            var rows = [page.toggle(L("Fahrzeugmaße beachten"), "box.truck.fill", SysColor.orange, \.vehicleProfile)]
            if !OsrmClient.supportsTls13 {
                rows.append(FormRow.plain(L("Auf diesem iOS geht das Fahrzeugprofil nicht: Der Valhalla-Server spricht nur TLS 1.3, das gibt es erst ab iOS 14."), id: "vehicleHint").with {
                    $0.titleFont = Theme.font(.footnote)
                    $0.titleColor = SysColor.red
                })
            }
            if s.vehicleProfile {
                rows += [size(L("Höhe"), \.vehicleHeight, 1.5...4.5, 0.05, "m"),
                         size(L("Breite"), \.vehicleWidth, 1.5...3, 0.05, "m"),
                         size(L("Länge"), \.vehicleLength, 3...19, 0.25, "m"),
                         size(L("Gewicht"), \.vehicleWeight, 1...40, 0.25, "t")]
            }
            return [FormSection(id: "vehicle", footer: L("Für Wohnmobil, Transporter oder Anhänger: Die Route umfährt zu niedrige Brücken und zu enge Stellen, über 3,5 t auch Straßen mit Längen-, Gewichts- und Lkw-Beschränkung. Nur Profil Auto und nur online (Valhalla, FOSSGIS). Grundlage ist OpenStreetMap, dort fehlen Angaben. Verlass dich nie allein darauf: Es gelten immer die Schilder. Ging die Prüfung nicht, warnt LumoGo."), rows)]
        }
    }

    static func avoidPage(_ model: AppModel) -> UIViewController {
        SettingsPage(L("Route meiden"), model: model) { page in
            let s = page.settings
            let hasKey = !s.orsKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            var keyRows = [apiKeyRow(id: "orsKey", placeholder: L("OpenRouteService-Schlüssel (kostenlos)"), color: SysColor.teal,
                                     hasKey: hasKey, get: { s.orsKey }, set: { s.orsKey = $0 })]
            if !hasKey {
                keyRows.append(FormRow.button(L("Kostenlosen Schlüssel holen")) { UIApplication.shared.open(OpenRouteServiceClient.signupURL) }.labelIcon("arrow.up.right.square"))
                if !OsrmClient.supportsTls13 {
                    // Die Anmeldeseite ist eine moderne Web-App: Safari unter iOS 12/13 zeigt sie leer.
                    keyRows.append(FormRow.plain(L("Bleibt die Seite leer: am PC unter account.heigit.org/signup anmelden, den Standard-Schlüssel kopieren und hier einfügen (z. B. per Nachricht an dich selbst schicken)."), id: "orsSignupHint").with {
                        $0.titleFont = Theme.font(.footnote)
                        $0.titleColor = Theme.secondaryLabel
                    })
                }
                if !OsrmClient.supportsTls13 {
                    keyRows.append(FormRow.plain(L("Auf diesem iOS geht „Meiden“ nur mit OpenRouteService-Schlüssel: Der Valhalla-Server spricht nur TLS 1.3, das gibt es erst ab iOS 14."), id: "orsHint").with {
                        $0.titleFont = Theme.font(.footnote)
                        $0.titleColor = SysColor.red
                    })
                }
            }
            return [
                FormSection(id: "avoid", header: L("Route meiden"), [
                    page.toggle(L("Maut meiden"), "eurosign.circle.fill", SysColor.orange, \.avoidTolls),
                    page.toggle(L("Autobahn meiden"), "road.lanes", SysColor.blue, \.avoidMotorways),
                    page.toggle(L("Fähren meiden"), "ferry.fill", SysColor.teal, \.avoidFerries),
                ]),
                FormSection(id: "ors", header: L("OpenRouteService"), footer: L("Nur Profil Auto und nur online. Den Streckenverlauf liefert OpenRouteService (mit eigenem, kostenlosem Schlüssel, bis 2000 Routen am Tag) oder ohne Schlüssel der Valhalla-Server (FOSSGIS, erst ab iOS 14 erreichbar); die Abbiegehinweise berechnet wie gewohnt OSRM. Lässt sich Maut oder eine Fähre nicht umgehen, sagt die App es. Ohne Internet (Offline-Routing) wird „Meiden“ nicht berücksichtigt. Auf langen Strecken kann die Route stellenweise vom Idealverlauf abweichen. GPX-Touren sind ausgenommen. Auch im Routen-Panel unter dem Profil umschaltbar."), keyRows),
                FormSection(id: "orsCredits", footer: L("Streckenverlauf beim Meiden: © openrouteservice.org by HeiGIT bzw. Valhalla (FOSSGIS) · Kartendaten © OpenStreetMap-Mitwirkende"), []),
            ]
        }
    }

    static func fuelCostPage(_ model: AppModel) -> UIViewController { FuelCostPage(model: model) }

    static func navDisplayPage(_ model: AppModel) -> UIViewController {
        SettingsPage(L("Anzeige"), model: model) { page in
            [FormSection(id: "display", header: L("Während der Navigation"), footer: L("Pfeil flüssig: gleitet zwischen den GPS-Punkten, statt zu springen; die Karte fährt gleichmäßig mit. Pfeil unten: mehr Strecke voraus im Blick (wie Google Maps). Straßenname ohne Navigation: unten zwischen den Knöpfen, solange die Karte dir folgt (kommt mit dem Einrasten auf die Straße, offline aus den Routing-Daten). Abbiegepfeil: weißer Pfeil auf der Straße am nächsten Manöver. Autobahn-Leiste: auf der Autobahn die nächsten Ausfahrten und Rastanlagen mit Entfernung, deine Ausfahrt hervorgehoben (OpenStreetMap, nur online berechnete Auto-Routen)."), [
                page.toggle(L("Display bleibt an"), "sun.max.fill", SysColor.yellow, \.keepScreenOn),
                page.toggle(L("Zoom passt sich dem Tempo an"), "plus.magnifyingglass", SysColor.green, \.autoZoom),
                page.toggle(L("Pfeil flüssig bewegen"), "hare.fill", SysColor.mint, \.smoothPuck),
                page.toggle(L("Pfeil unten im Bild"), "arrow.down.to.line", SysColor.cyan, \.navPuckLow),
                page.toggle(L("Straßenname unten anzeigen"), "signpost.right.fill", SysColor.green, \.showRoadName),
                page.toggle(L("Straßenname auch ohne Navigation"), "signpost.right", SysColor.green, \.roadNameFreeMode),
                page.toggle(L("Abbiegepfeil auf der Karte"), "arrow.turn.up.right", SysColor.gray, \.maneuverArrow),
                page.toggle(L("Autobahn-Leiste"), "road.lanes", SysColor.blue, \.motorwayBar),
            ]),
            FormSection(id: "reststops", header: L("Rasten & Tanken"), footer: L("Links über dem Tempo stehen kleine Symbole, darunter die Entfernung: auf der Autobahn eine Bank für die nächsten Raststätten und Parkplätze, auf allen anderen Straßen eine Zapfsäule für die nächste Tankstelle an der Route (OpenStreetMap, nur online berechnete Auto-Routen). Die Autobahn-Leiste oben zeigt dann nur Ausfahrten und Kreuze."), [
                page.toggle(L("Rast- und Tanksymbole links"), "fuelpump.fill", SysColor.blue, \.restAreaPanel),
            ]),
            FormSection(id: "headup", header: L("Head-up-Anzeige"), footer: L("Während der Navigation öffnet der Knopf rechts eine schwarze Anzeige mit Pfeil, Entfernung und Tempo. Nachts das iPhone flach aufs Armaturenbrett legen (Oberkante zur Scheibe): Gespiegelt ist die Spiegelung in der Windschutzscheibe richtig herum lesbar. Antippen zeigt die Knöpfe."), [
                page.toggle(L("Head-up-Anzeige spiegeln"), "arrow.up.and.down.righttriangle.up.righttriangle.down", SysColor.indigo, \.headUpMirror),
            ])]
        }
    }

    static func navGuidancePage(_ model: AppModel) -> UIViewController {
        SettingsPage(L("Führung"), model: model) { page in
            [
                FormSection(id: "guidance", header: L("Führung"), footer: L("Neu berechnen: Weicht man mehr als 50 m von der Route ab, wird automatisch eine neue Route gesucht. Kreuzungsansicht: vor Ausfahrten, Gabelungen, Kreisverkehren und Stellen mit Fahrstreifen-Wahl zoomt die Karte heran, die Fahrstreifen werden groß gezeigt, ein Balken zählt bis zum Abbiegen herunter. Tunnel-Modus: Fällt das GPS aus (Tunnel), läuft der Pfeil mit dem letzten Tempo auf der Route weiter, bis wieder Empfang da ist."), [
                    page.toggle(L("Fahrstreifen-Empfehlung"), "arrow.up.and.down.and.arrow.left.and.right", SysColor.blue, \.laneGuidance),
                    page.toggle(L("Automatisch neu berechnen"), "arrow.clockwise", SysColor.orange, \.autoReroute),
                    page.toggle(L("Kreuzungsansicht"), "arrow.triangle.branch", SysColor.indigo, \.junctionView),
                    page.toggle(L("Tunnel-Modus"), "location.slash.fill", SysColor.brown, \.tunnelMode),
                ]),
                FormSection(id: "reroute", header: L("Neuberechnung"), footer: L("Kehrtwende erlauben: Aus = nach dem Abweichen führt die neue Route in Fahrtrichtung weiter, ohne gleich zu wenden. Das gilt nur bei verlässlichem GPS-Kurs; ist wirklich nur ein Wenden möglich, wird trotzdem gewendet."), [
                    page.toggle(L("Kehrtwende erlauben"), "arrow.uturn.left", SysColor.red, \.rerouteUTurn),
                ]),
                FormSection(id: "motorway", header: L("Autobahn"), footer: L("Vor deiner Ausfahrt sagt die App einmal etwa 1,5 km vorher und einmal kurz davor, auf welche Seite du dich einordnen sollst („Bald Ausfahrt 78 – bitte rechts einordnen“). Nur mit online berechneten Auto-Routen."), [
                    page.toggle(L("Spur vor der Ausfahrt ansagen"), "arrow.up.right.circle.fill", SysColor.blue, \.exitLaneHint),
                ]),
            ]
        }
    }

    static func navWarningsPage(_ model: AppModel) -> UIViewController {
        SettingsPage(L("Warnungen"), model: model) { page in
            let breakOptions = breakReminderOptions()
            return [
                FormSection(id: "warnings", header: L("Warnungen"), footer: L("Gefahrenstellen: Bahnübergänge, Bodenschwellen, Gefahrzeichen (Wildwechsel, Steinschlag …) und Schulen/Kindergärten (werktags 6–18 Uhr) aus OpenStreetMap — gelbes Schild und Ansage vorher (nur online berechnete Auto-Routen). Blitzer-Warnung: feste Messstellen aus OpenStreetMap (nur wo eingetragen, nicht vollständig, keine mobilen) mit Symbol und Ansage — bitte die Rechtslage beachten: In Deutschland, der Schweiz und anderen Ländern ist die Warnung vor Messstellen für Fahrer verboten; deshalb standardmäßig aus. Scharfe Kurven: aus dem Routenverlauf erkannt, Ansage ab 50 km/h."), [
                    page.toggle(L("Gefahrenstellen"), "exclamationmark.triangle.fill", SysColor.yellow, \.hazardWarnings),
                    page.toggle(L("Blitzer-Warnung"), "camera.fill", SysColor.gray, \.speedCameraWarnings),
                    page.toggle(L("Scharfe Kurven ansagen"), "arrow.turn.up.right", SysColor.red, \.curveWarnings),
                ]),
                rescueLaneSection(page),
                FormSection(id: "weatherWarnings", [
                    page.link(L("Unwetter"), "cloud.bolt.rain.fill", SysColor.indigo, value: page.settings.weatherWarnings ? L("An") : L("Aus")) { weatherWarningsPage($0) },
                ]),
                FormSection(id: "wrongWay", footer: L("Fährst du auf einer Autobahn oder Einbahnstraße gegen die Richtung, warnt LumoGo groß und laut, auch ohne Navigation und bei ausgeschalteter Sprache. Braucht Internet und gutes GPS. Nur Profil Auto. Die Daten aus OpenStreetMap können falsch oder veraltet sein: Eine Warnung kann ausbleiben oder unnötig kommen."), [
                    page.toggle(L("Falschfahrer-Warnung"), "minus.circle.fill", SysColor.red, \.wrongWayWarning),
                ]),
                FormSection(id: "sun", header: L("Sonne"), footer: L("Steht die Sonne tief (unter 15°) in Fahrtrichtung, erscheint ein Hinweis, und eine Ansage warnt (höchstens alle 20 Minuten). Berechnet aus Uhrzeit, Ort und Routenverlauf, geht auch offline; meldet das Routen-Wetter bedeckten Himmel oder Regen, kommt keine Warnung."), [
                    page.toggle(L("Blendung durch tiefe Sonne"), "sun.max.fill", SysColor.orange, \.sunGlareWarning),
                ]),
                FormSection(id: "breaks", header: L("Pausen"), footer: L("Nach der eingestellten reinen Fahrzeit kommt eine Ansage mit der nächsten Rastmöglichkeit auf der Autobahn (falls bekannt). Steht das Auto länger als 15 Minuten, beginnt die Zählung neu."), [
                    page.picker(L("Pause empfehlen nach"), "cup.and.saucer.fill", SysColor.brown, options: breakOptions, \.breakReminderMinutes),
                ]),
            ]
        }
    }

    private static func breakReminderOptions() -> [(String, Int)] {
        var options: [(String, Int)] = [(L("Aus"), 0)]
        for minutes in [60, 90, 120, 150, 180, 240] {
            let hours: Int = minutes / 60
            let rest: Int = minutes % 60
            let text: String = rest == 0 ? L("%lld Std", hours) : L("%lld Std %lld Min", hours, rest)
            options.append((text, minutes))
        }
        return options
    }

    static func parkingTripsPage(_ model: AppModel) -> UIViewController {
        SettingsPage(L("Parken & Fahrtenbuch"), model: model) { page in
            [
                FormSection(id: "parking", header: L("Parken"), footer: L("Kommst du mit dem Auto am Ziel an (oder beendest die Navigation kurz davor), merkt sich LumoGo, wo es steht: Auto-Symbol auf der Karte und Auto-Knopf links — mit Adresse, Notiz, Parkzeit-Erinnerung und „Zu Fuß hinführen“."), [
                    page.toggle(L("Parkplatz merken"), "car.fill", SysColor.blue, \.parkingMemory),
                ]),
                FormSection(id: "parkingTimer", header: L("Parkuhr"), footer: L("Die Parkuhr stellst du im Blatt „Mein Auto“: mit Parkschein oder Parkscheibe. Mit Fußweg erinnert LumoGo umso früher, je weiter du vom Auto weg bist."), [
                    page.toggle(L("Fußweg zum Auto einrechnen"), "figure.walk", SysColor.green, \.parkingTimerWalk),
                    page.toggle(L("Restzeit auf der Karte"), "timer", SysColor.orange, \.parkingTimerOnMap),
                ]),
                FormSection(id: "destinationParking", footer: L("Etwa 1,5 km vor dem Ziel schlägt LumoGo Parkplätze und Parkhäuser in Laufweite vor. Nimmst du einen an, führt die Navigation dorthin und danach zu Fuß weiter. Freie Plätze und Preise sind nicht bekannt (OpenStreetMap, nur online)."), [
                    page.toggle(L("Parken am Ziel vorschlagen"), "parkingsign.circle.fill", SysColor.blue, \.destinationParking),
                ]),
                FormSection(id: "trips", header: L("Fahrtenbuch"), footer: L("Speichert bei Ankunft die gefahrene Strecke mit Ø- und Höchstgeschwindigkeit — im Fahrtenbuch mit Karte und als GPX-Datei teilbar."), [
                    page.toggle(L("Strecke aufzeichnen"), "point.topleft.down.curvedto.point.bottomright.up", SysColor.brown, \.recordTracks),
                    page.toggle(L("Tempo-Verlauf"), "chart.xyaxis.line", SysColor.red, \.tripSpeedChart),
                    page.toggle(L("Jahresrückblick"), "sparkles", SysColor.purple, \.yearReview),
                ]),
                drivingStyleSection(page),
            ]
        }
    }

    /** Früher eigene Seite unter Navigation → Mehr; jetzt dieselbe Offline-Seite wie unter Karte. */
    static func offlineRoutingPage(_ model: AppModel) -> UIViewController { mapOfflinePage(model) }

    // MARK: Tempolimit

    static func speedPage(_ model: AppModel) -> UIViewController {
        SettingsPage(L("Tempolimit"), model: model) { page in
            let s = page.settings
            let preview = FormRow.custom(id: "signs", make: {
                let speeding = UIView()
                speeding.size(width: 54, height: 50)
                speeding.layer.cornerRadius = 12
                let value = makeLabel("57", font: Theme.system(22, .bold, rounded: true))
                let unit = makeLabel("km/h", font: Theme.system(10, .semibold))
                let texts = VStack([value, unit], spacing: -2, alignment: .center)
                speeding.addSubview(texts)
                texts.translatesAutoresizingMaskIntoConstraints = false
                NSLayoutConstraint.activate([texts.centerXAnchor.constraint(equalTo: speeding.centerXAnchor),
                                             texts.centerYAnchor.constraint(equalTo: speeding.centerYAnchor)])
                let signs: [UIView] = [SpeedLimitSignView(size: 50), SpeedLimitSignView(size: 50), SpeedLimitSignView(size: 50), speeding]
                return HStack(signs, spacing: 16).centeredRow().padded(UIEdgeInsets(top: 8, left: 0, bottom: 8, right: 0))
            }, update: { view in
                func find(_ view: UIView) -> UIStackView? {
                    if let stack = view as? UIStackView, stack.arrangedSubviews.count == 4 { return stack }
                    for sub in view.subviews { if let found = find(sub) { return found } }
                    return nil
                }
                guard let row = find(view) else { return }
                let limits: [SpeedLimit] = [.kmh(50), .kmh(100), .unlimited]
                for (index, limit) in limits.enumerated() {
                    (row.arrangedSubviews[index] as? SpeedLimitSignView)?.set(limit, ringHex: s.speedSignHex)
                }
                let speeding = row.arrangedSubviews[3]
                speeding.backgroundColor = UIColor(hex: s.speedingHex)
                let contrast = UIColor(hex: HexColor.contrastText(on: s.speedingHex))
                for case let label as UILabel in (speeding.subviews.first as? UIStackView)?.arrangedSubviews ?? [] { label.textColor = contrast }
            })
            preview.trailingKey = "\(s.speedSignHex)\(s.speedingHex)"
            var showRows = [page.toggle(L("Tempolimit-Schild anzeigen"), "exclamationmark.octagon.fill", SysColor.red, \.showSpeedLimit),
                            page.toggle(L("Eigene Geschwindigkeit anzeigen"), "speedometer", SysColor.blue, \.showCurrentSpeed)]
            if s.showCurrentSpeed {
                showRows.append(page.toggle(L("Auch ohne Navigation"), "car.fill", SysColor.gray, \.speedInFreeMode))
            }
            let disabled = !s.showSpeedLimit
            var warnRows = [page.toggle(L("Ansage bei Überschreitung"), "speaker.badge.exclamationmark.fill", SysColor.orange, \.speedWarning).disabled(disabled),
                            page.toggle(L("Toleranz nach Straßenart"), "road.lanes", SysColor.teal, \.speedToleranceByRoad).disabled(disabled)]
            func stepper(_ title: String, _ symbol: String, _ color: UIColor, _ keyPath: ReferenceWritableKeyPath<AppSettings, Int>, _ range: ClosedRange<Int>) -> FormRow {
                FormRow.intStepper(title, id: "tol:" + title, icon: FormIcon(symbol, color), value: s.bind(keyPath), in: range)
                    .with { $0.value = "\(s[keyPath: keyPath]) km/h" }.disabled(disabled)
            }
            if s.speedToleranceByRoad {
                warnRows.append(stepper(L("Ortschaft (bis 50)"), "building.2.fill", SysColor.gray, \.speedToleranceCity, 0...15))
                warnRows.append(stepper(L("Landstraße"), "tree.fill", SysColor.green, \.speedToleranceRural, 0...20))
                warnRows.append(stepper(L("Autobahn"), "car.side.fill", SysColor.blue, \.speedToleranceMotorway, 0...30))
            } else {
                warnRows.append(stepper(L("Toleranz"), "plusminus", SysColor.gray, \.speedTolerance, 0...15))
            }
            return [
                FormSection(id: "preview", [preview]),
                FormSection(id: "show", footer: L("Unten links. Das Tempolimit-Schild gibt es während der Navigation mit dem Auto. Das Limit stammt aus OpenStreetMap — fehlt es dort, bleibt das Schild weg. Ohne Gewähr, Verkehrszeichen gehen immer vor."), showRows),
                FormSection(id: "colors", header: L("Farben"), [
                    page.colorRow(L("Rand des Schilds"), "circle.circle", hex: s.bind(\.speedSignHex).asOptional),
                    page.colorRow(L("Anzeige bei „zu schnell“"), "gauge.high", hex: s.bind(\.speedingHex).asOptional),
                ]),
                FormSection(id: "warn", header: L("Warnung"), footer: L("Erst ab Limit + Toleranz wird die Geschwindigkeit eingefärbt und es kommt „Achtung, Tempolimit …“. GPS misst die echte Geschwindigkeit — der Tacho zeigt meist ein paar km/h mehr."), warnRows),
            ]
        }
    }

    // MARK: Suche & Orte

    static func searchPage(_ model: AppModel) -> UIViewController {
        SettingsPage(L("Suche & Orte"), model: model) { page in
            let s = page.settings
            return [FormSection(id: "search", [
                page.link(L("Orte & Suche"), "magnifyingglass", SysColor.purple) { placesSearchPage($0) },
                page.link(L("Aus anderen Apps teilen"), "square.and.arrow.down.fill", SysColor.blue, value: s.sharedPlaces ? L("An") : L("Aus")) { sharedPlacesPage($0) },
            ])]
        }
    }

    static func placesSearchPage(_ model: AppModel) -> UIViewController {
        var cleared = false
        return SettingsPage(L("Orte & Suche"), model: model) { page in
            [
                FormSection(id: "places", header: L("Orte"), footer: L("Antippen zeigt Öffnungszeiten, Adresse, Telefon und Website aus OpenStreetMap. Favoriten erscheinen mit ihrem Symbol und ihrer Farbe auf der Karte (Name ab mittlerem Zoom); Symbol, Farbe und Gruppe lassen sich beim Speichern und in der Favoritenliste (nach rechts wischen → Bearbeiten) ändern."), [
                    page.toggle(L("Orte auf der Karte antippbar"), "hand.tap.fill", SysColor.purple, \.poiTapEnabled),
                    page.toggle(L("„Geöffnet/Geschlossen“ in Listen"), "clock.fill", SysColor.green, \.showOpenStatus),
                    page.toggle(L("Favoriten auf der Karte"), "star.circle.fill", SysColor.orange, \.favoritesOnMap),
                    page.toggle(L("Listen"), "list.bullet.rectangle.fill", SysColor.teal, \.placeListsEnabled),
                ]),
                FormSection(id: "contacts", footer: L("Namen wie „Oma“ in die Suche tippen und losfahren. Dein Adressbuch bleibt auf dem iPhone; erst wenn du einen Kontakt antippst, geht seine Adresse (ohne Namen) an die Ortssuche. Kontakte ohne Adresse erscheinen nicht."), [
                    FormRow.toggle(L("Kontakte in der Suche"), id: "contactSearch", icon: FormIcon("person.crop.circle.fill", SysColor.blue),
                                   isOn: page.settings.bind(\.contactSearch).onSet { [weak page] on in
                                       guard on, !ContactSearch.isAllowed else { return }
                                       ContactSearch.requestAccess { granted in
                                           guard !granted else { return }
                                           page?.settings.contactSearch = false
                                           let alert = UIAlertController(title: L("Kein Zugriff auf Kontakte"),
                                                                         message: L("Erlaube LumoGo den Zugriff in den iPhone-Einstellungen unter Datenschutz → Kontakte."), preferredStyle: .alert)
                                           alert.addAction(UIAlertAction(title: L("OK"), style: .cancel))
                                           page?.present(alert, animated: true)
                                       }
                                   }),
                ]),
                FormSection(id: "history", header: L("Suche"), [
                    page.toggle(L("Suchverlauf anzeigen"), "clock.arrow.circlepath", SysColor.blue, \.recentSearchesEnabled),
                    FormRow.button(cleared ? L("Suchverlauf gelöscht") : L("Suchverlauf löschen"), id: "clearHistory",
                                   icon: FormIcon("trash.fill", SysColor.red), role: .destructive) { [weak page] in
                        RecentSearchesStore.clear()
                        cleared = true
                        page?.reload()
                    }.with { $0.titleColor = cleared ? Theme.secondaryLabel : Theme.red }.disabled(cleared),
                ]),
            ]
        }
    }

    static func sharedPlacesPage(_ model: AppModel) -> UIViewController {
        SettingsPage(L("Aus anderen Apps teilen"), model: model) { page in
            var rows = [page.toggle(L("Geteilte Orte übernehmen"), "square.and.arrow.down.fill", SysColor.blue, \.sharedPlaces)]
            if page.settings.sharedPlaces {
                rows.append(page.toggle(L("Gleich Route berechnen"), "arrow.triangle.turn.up.right.diamond.fill", SysColor.green, \.sharedPlaceRoute))
            }
            return [FormSection(id: "shared", header: L("Aus anderen Apps teilen"), footer: L("In Apple Karten, Google Maps, WhatsApp, Safari & Co. auf „Teilen“ tippen und „LumoGo“ wählen (ggf. unter „Mehr“ aktivieren): Der Ort wird als Ziel gesetzt. Klappt das automatische Öffnen nicht, übernimmt LumoGo ihn beim nächsten Öffnen. Geteilte Adressen ohne Koordinaten landen in der Suche."), rows)]
        }
    }

    /** Eingabezeile für einen API-Schlüssel (Symbol, Textfeld, Löschen-Knopf). */
    static func apiKeyRow(id: String, placeholder: String, color: UIColor, hasKey: Bool,
                          get: @escaping () -> String, set: @escaping (String) -> Void) -> FormRow {
        FormRow.custom(id: id, make: {
            let box = UIView()
            box.backgroundColor = color
            box.layer.cornerRadius = 7
            box.size(width: 29, height: 29)
            let icon = makeIcon("key.fill", size: 14, weight: .semibold, color: .white)
            box.addSubview(icon)
            icon.pin(to: box)
            let field = UITextField()
            field.placeholder = placeholder
            field.autocapitalizationType = .none
            field.autocorrectionType = .no
            field.font = UIFont.monospacedDigitSystemFont(ofSize: UIFont.preferredFont(forTextStyle: .footnote).pointSize, weight: .regular)
            field.addAction(for: .editingChanged) { set(field.text ?? "") }
            let clear = ActionButton(nil)
            clear.setImage(Icon.image("xmark.circle.fill", size: 17), for: .normal)
            clear.onTap = { set(""); field.text = "" }
            clear.setContentHuggingPriority(.required, for: .horizontal)
            return HStack([box, field, clear], spacing: 12)
        }, update: { view in
            guard let stack = view as? UIStackView, let field = stack.arrangedSubviews[1] as? UITextField else { return }
            if !field.isFirstResponder { field.text = get() }
            field.textColor = Theme.label
            stack.arrangedSubviews[2].isHidden = !hasKey
            stack.arrangedSubviews[2].tintColor = Theme.secondaryLabel
        })
    }

    /** Spritpreise über Tankerkönig (Schlüssel, Sorte, Sortierung) — Abschnitt der Seite „Spritkosten“. */
    static func fuelPriceSections(_ page: SettingsPage) -> [FormSection] {
        let s = page.settings
        let hasKey = !s.tankerkoenigKey.trimmingCharacters(in: .whitespaces).isEmpty
        let keyRow = FormRow.custom(id: "key", make: {
            let box = UIView()
            box.backgroundColor = SysColor.orange
            box.layer.cornerRadius = 7
            box.size(width: 29, height: 29)
            let icon = makeIcon("key.fill", size: 14, weight: .semibold, color: .white)
            box.addSubview(icon)
            icon.pin(to: box)
            let field = UITextField()
            field.placeholder = L("API-Schlüssel (kostenlos)")
            field.autocapitalizationType = .none
            field.autocorrectionType = .no
            field.font = UIFont.monospacedDigitSystemFont(ofSize: UIFont.preferredFont(forTextStyle: .footnote).pointSize, weight: .regular)
            field.addAction(for: .editingChanged) { s.tankerkoenigKey = field.text ?? "" }
            let clear = ActionButton(nil)
            clear.setImage(Icon.image("xmark.circle.fill", size: 17), for: .normal)
            clear.onTap = { s.tankerkoenigKey = ""; field.text = "" }
            clear.setContentHuggingPriority(.required, for: .horizontal)
            return HStack([box, field, clear], spacing: 12)
        }, update: { view in
            guard let stack = view as? UIStackView, let field = stack.arrangedSubviews[1] as? UITextField else { return }
            if !field.isFirstResponder { field.text = s.tankerkoenigKey }
            field.textColor = Theme.label
            stack.arrangedSubviews[2].isHidden = !hasKey
            stack.arrangedSubviews[2].tintColor = Theme.secondaryLabel
        })
        var rows = [keyRow]
        if !hasKey {
            rows.append(FormRow.button(L("Kostenlosen Schlüssel holen")) { UIApplication.shared.open(TankerkoenigClient.signupURL) }.labelIcon("arrow.up.right.square"))
        }
        rows.append(page.picker(L("Sorte"), "fuelpump.fill", SysColor.green, options: FuelType.allCases.map { ($0.label, $0) }, \.fuelType).disabled(!hasKey))
        rows.append(page.toggle(L("Günstigste zuerst"), "eurosign.circle.fill", SysColor.blue, \.fuelSortByPrice).disabled(!hasKey))
        rows.append(page.toggle(L("Preis als Preistafel"), "signpost.right.fill", SysColor.orange, \.fuelPriceSign).disabled(!hasKey))
        if hasKey {
            rows.append(FormRow.plain(L("Vorschau"), id: "preview").with {
                $0.titleColor = Theme.secondaryLabel
                $0.trailingView(key: "\(s.fuelType.rawValue)\(s.fuelPriceSign)") { FuelPriceView(type: s.fuelType, price: 1.739) }
            })
        }
        return [FormSection(id: "fuelPrices", header: L("Spritpreise"), footer: L("„In der Nähe“ → Tankstelle zeigt dann die aktuellen Preise (10 km, nur Deutschland). Ohne Schlüssel: Tankstellen aus OpenStreetMap ohne Preise. Daten: Tankerkönig / MTS-K, Lizenz CC BY 4.0."), rows)]
    }
}

// MARK: - Sprachausgabe

final class VoiceSettingsPage: SettingsPage {
    private var voices = SpeechService.voices()

    init(model: AppModel) {
        super.init(L("Sprachausgabe"), model: model)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewWillAppear(_ animated: Bool) {
        voices = SpeechService.voices()
        super.viewWillAppear(animated)
    }

    /** Anleitung, wo man neue Stimmen lädt (die App selbst kann keine installieren), und Sprung in die Einstellungen. */
    private func showAddVoiceHelp() {
        let alert = UIAlertController(
            title: L("Weitere Stimmen hinzufügen"),
            message: L("1. iPhone-Einstellungen öffnen\n2. Bedienungshilfen → Gesprochene Inhalte → Stimmen\n3. Deutsch wählen und eine Stimme laden, z. B. „Anna (Premium)“ oder „Helena (Premium)“\n4. Zurück zu LumoGo: Die Stimme steht dann unter „Stimme“."),
            preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: L("Einstellungen öffnen"), style: .default) { _ in
            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
        })
        alert.addAction(UIAlertAction(title: L("Schließen"), style: .cancel))
        topmost.present(alert, animated: true)
    }

    override func makeSections() -> [FormSection] {
        let s = settings
        let off = !s.voiceEnabled
        func slider(_ title: String, id: String? = nil, _ symbol: String, _ color: UIColor, _ keyPath: ReferenceWritableKeyPath<AppSettings, Float>,
                    _ range: ClosedRange<Double>, _ minIcon: String, _ maxIcon: String) -> FormRow {
            FormRow.custom(id: id ?? "slider:" + title, make: {
                let box = UIView()
                box.backgroundColor = color
                box.layer.cornerRadius = 7
                box.size(width: 29, height: 29)
                let icon = makeIcon(symbol, size: 14, weight: .semibold, color: .white)
                box.addSubview(icon)
                icon.pin(to: box)
                let label = makeLabel(title)
                let slider = UISlider()
                slider.minimumValue = Float(range.lowerBound)
                slider.maximumValue = Float(range.upperBound)
                slider.addAction(for: .valueChanged) { s[keyPath: keyPath] = slider.value }
                let row = HStack([makeIcon(minIcon, size: 15), slider, makeIcon(maxIcon, size: 15)], spacing: 8)
                return VStack([HStack([box, label], spacing: 12), row], spacing: 6)
            }, update: { view in
                guard let stack = view as? UIStackView, let row = stack.arrangedSubviews.last as? UIStackView,
                      let slider = row.arrangedSubviews[1] as? UISlider else { return }
                ((stack.arrangedSubviews.first as? UIStackView)?.arrangedSubviews.last as? UILabel)?.textColor = Theme.label
                if !slider.isTracking { slider.value = s[keyPath: keyPath] }
                slider.minimumTrackTintColor = Theme.tint
                slider.isEnabled = !off
                row.arrangedSubviews.first?.tintColor = Theme.secondaryLabel
                row.arrangedSubviews.last?.tintColor = Theme.secondaryLabel
                stack.alpha = off ? 0.5 : 1
            })
        }
        let voiceOptions: [(String, String)] = [(L("Automatisch (beste verfügbare)"), "")] + voices.map { ("\($0.name) · \($0.qualityLabel)", $0.id) }
        var voiceRows: [FormRow] = [
            picker(L("Stimme"), "person.wave.2.fill", SysColor.pink, options: voiceOptions, \.voiceIdentifier).disabled(off),
            slider(L("Tempo"), "speedometer", SysColor.blue, \.speechRate, 0.4...0.62, "tortoise", "hare"),
            slider(L("Lautstärke"), "speaker.fill", SysColor.gray, \.speechVolume, 0.2...1, "speaker.fill", "speaker.wave.3.fill"),
            FormRow.button(L("Probe anhören")) { [weak self] in self?.model.previewVoice() }.labelIcon("play.circle.fill").disabled(off),
        ]
        if s.speechRate != SpeechService.defaultRate {
            voiceRows.append(FormRow.button(L("Tempo zurücksetzen")) { s.speechRate = SpeechService.defaultRate }.disabled(off))
        }
        let storyOptions: [(String, String)] = [(L("Wie Navigation"), "")] + voices.map { ("\($0.name) · \($0.qualityLabel)", $0.id) }
        var storyRows: [FormRow] = [
            picker(L("Stimme"), "headphones", SysColor.orange, options: storyOptions, \.storyVoiceIdentifier).disabled(off),
            slider(L("Tempo"), id: "slider:story", "speedometer", SysColor.blue, \.storyRate, 0.4...0.62, "tortoise", "hare"),
            FormRow.button(L("Probe anhören"), id: "button:storyPreview") { [weak self] in self?.model.previewStoryVoice() }
                .labelIcon("play.circle.fill").disabled(off),
        ]
        if s.storyRate != SpeechService.defaultStoryRate {
            storyRows.append(FormRow.button(L("Tempo zurücksetzen"), id: "button:storyRate") { s.storyRate = SpeechService.defaultStoryRate }.disabled(off))
        }
        let hasPremium = voices.contains { $0.quality.rawValue >= 3 }
        return [
            FormSection(id: "enabled", [toggle(L("Sprachansagen"), "speaker.wave.2.fill", SysColor.orange, \.voiceEnabled)]),
            FormSection(id: "voice", header: L("Stimme für die Navigation"), footer: hasPremium
                ? L("Tipp: Premium-Stimmen klingen am natürlichsten.")
                : L("Viel bessere Stimmen gibt es kostenlos: iPhone-Einstellungen → Bedienungshilfen → Gesprochene Inhalte → Stimmen → Deutsch → z.B. „Anna (Premium)“ oder „Helena (Premium)“ laden. Danach erscheinen sie hier."), voiceRows),
            FormSection(id: "storyVoice", header: L("Stimme für Geschichten"), footer: L("Geschichten aus dem Reiseführer können eine eigene Stimme und ein eigenes Tempo haben. Kommt eine Navi-Ansage, macht die Geschichte Pause und erzählt danach weiter."), storyRows),
            FormSection(id: "ownVoice", header: L("Eigene Stimme"), footer: L("Sprich die Ansagen selbst ein. Die Aufnahmen bleiben nur in der App gespeichert."), [
                link(L("Eigene Stimme aufnehmen"), "mic.fill", SysColor.red, value: s.customVoice ? L("An") : L("Aus")) { CustomVoicePage(model: $0) },
            ]),
            FormSection(id: "moreVoices", header: L("Weitere Stimmen"), footer: L("Apple erlaubt Apps nicht, Stimmen selbst zu installieren — aber jede Stimme, die du in den iPhone-Einstellungen lädst, erscheint hier in der Liste „Stimme“."), [
                FormRow.button(L("Weitere Stimmen hinzufügen"), icon: FormIcon("plus.circle.fill", SysColor.green), role: .normal) { [weak self] in
                    self?.showAddVoiceHelp()
                },
            ]),
            FormSection(id: "announcements", header: L("Ansagen"), footer: L("Kurze Ansagen: „Jetzt links abbiegen“ statt ganzer Sätze mit Straßennamen. Vorankündigungen: in 1 km, 500 m und 200 m (auf der Autobahn 2 km, 1 km, 500 m). Lautstärke nach Tempo: in der Stadt etwas leiser, ab 100 km/h volle eingestellte Lautstärke — lauter als die iPhone-Lautstärke geht nicht."), [
                toggle(L("Kurze Ansagen"), "text.badge.minus", SysColor.green, \.shortAnnouncements).disabled(off),
                toggle(L("Vorankündigungen"), "megaphone.fill", SysColor.orange, \.preAnnouncements).disabled(off),
                toggle(L("„Danach …“-Hinweise"), "arrow.turn.down.right", SysColor.teal, \.chainAnnouncements).disabled(off),
                toggle(L("Musik während Ansagen leiser"), "music.note", SysColor.red, \.duckMusic).disabled(off),
                toggle(L("Lautstärke passt sich dem Tempo an"), "speaker.wave.3.fill", SysColor.blue, \.speedAdaptiveVolume).disabled(off),
            ]),
        ]
    }
}

// MARK: - Siri & Teilen

/** iOS 12: Siri-Kurzbefehle über „Zu Siri hinzufügen“ (statt App Intents) und die Ankunfts-Erinnerung. */
final class SiriSettingsPage: SettingsPage {
    init(model: AppModel) {
        super.init(L("Siri & Teilen"), model: model)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func makeSections() -> [FormSection] {
        [
            FormSection(id: "eta", header: L("Ankunft teilen"), footer: L("Ankunft teilen: Knopf in der unteren Navi-Leiste; verschiebt sich die Ankunft danach um mehr als 5 Minuten, erscheint „Neu teilen“."), [
                toggle(L("Erinnern, wenn sich die geteilte Ankunft verschiebt"), "clock.badge.exclamationmark", SysColor.teal, \.etaSharePrompt),
            ]),
            FormSection(id: "siri", header: L("Siri"), footer: L("Aktion antippen und einen eigenen Satz einsprechen — danach reicht „Hey Siri“ und der Satz, auch auf dem Sperrbildschirm. „Nach Hause“ braucht ein gespeichertes Zuhause in den Favoriten."),
                        SiriShortcut.allCases.map { shortcut in
                FormRow.button(shortcut.title, id: "siri:" + shortcut.rawValue, icon: FormIcon(shortcut.symbol, SysColor.purple), role: .plain,
                               subtitle: "„\(shortcut.phrase)“") { [weak self] in
                    guard let self = self else { return }
                    SiriShortcutPresenter.shared.present(shortcut.activity(), from: self.topmost)
                }.with { $0.accessory = .disclosureIndicator }
            }),
        ]
    }
}

// MARK: - Datensicherung

final class BackupSettingsPage: SettingsPage {
    private var backupFile: URL?

    init(model: AppModel) {
        super.init(L("Datensicherung"), model: model)
        backupFile = try? BackupManager.export()
    }

    required init?(coder: NSCoder) { fatalError() }

    override func makeSections() -> [FormSection] {
        var rows: [FormRow] = []
        if let file = backupFile {
            rows.append(FormRow.button(L("Sicherung speichern oder teilen"), icon: FormIcon("square.and.arrow.up.fill", SysColor.blue), role: .plain) { [weak self] in
                self?.share([file])
            })
        }
        rows.append(FormRow.button(L("Sicherung wiederherstellen"), icon: FormIcon("square.and.arrow.down.fill", SysColor.green), role: .plain) { [weak self] in
            self?.restore()
        })
        return [FormSection(id: "backup", header: L("Sichern & wiederherstellen"), footer: L("Eine Datei mit Favoriten, gespeicherten Routen, Fahrtenbuch (ohne aufgezeichnete Strecken), eigenen Markierungen, gesammelten Kennzeichen und dem Parkplatz — z. B. in „Dateien“, per AirDrop oder Mail an dich selbst. Beim Wiederherstellen wird zusammengeführt: Vorhandenes bleibt, Fehlendes kommt dazu. GPX-Touren und Einstellungen sind nicht enthalten."), rows)]
    }

    private func restore() {
        FilePicker.open(types: FilePicker.Types.json, from: self) { [weak self] data, _ in
            guard let self = self else { return }
            do {
                guard let data = data else { throw CocoaError(.fileReadUnknown) }
                let summary = try BackupManager.restore(data)
                let message = summary.isEmpty ? L("Nichts Neues – alles war schon vorhanden.") : L("Übernommen: %@.", summary.text)
                self.backupFile = try? BackupManager.export()
                self.reload()
                self.showAlert(L("Wiederhergestellt"), message: message)
            } catch {
                self.showAlert(L("Fehler"), message: L("Das ist keine LumoGo-Sicherung."))
            }
        }
    }
}
