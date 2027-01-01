import UIKit

// Einstellungen für lange Fahrten (0.20.0) und die Funktionen aus 0.21.0; jede Teilfunktion hat ihren eigenen Schalter.

extension SettingsViewController {
    /** Reiseführer: Themen, Häufigkeit, Länge, Gedächtnis. */
    static func guidePage(_ model: AppModel) -> UIViewController {
        SettingsPage(L("Reiseführer"), model: model) { page in
            let s = page.settings
            var rows = [page.toggle(L("Reiseführer"), "headphones", SysColor.orange, \.travelGuide)]
            if s.travelGuide {
                rows.append(page.picker(L("Wie oft"), "timer", SysColor.blue, options: GuideFrequency.allCases.map { ($0.label, $0) }, \.guideFrequency))
                rows.append(page.picker(L("Länge"), "text.alignleft", SysColor.indigo, options: GuideLength.allCases.map { ($0.label, $0) }, \.guideLength))
                rows.append(page.toggle(L("Auch ohne Navigation"), "location.fill", SysColor.green, \.guideFreeDrive))
            }
            var sections = [FormSection(id: "guide", footer: L("Erzählt unterwegs Geschichten zu Orten, an denen du vorbeifährst. Navi-Ansagen gehen vor, danach geht die Geschichte weiter. Selten: frühestens alle 12 Minuten, normal: alle 4 Minuten, oft: gleich die nächste. Braucht Internet und eingeschaltete Ansagen. Die Lage der Orte fragt LumoGo mit deinem auf etwa 1 km gerundeten Standort bei OpenStreetMap (Overpass) ab, die Texte kommen von Wikipedia."), rows)]
            if s.travelGuide {
                sections.append(FormSection(id: "topics", header: L("Themen"), GuideCategory.allCases.map { category in
                    FormRow.toggle(category.label, id: "topic:" + category.rawValue, icon: FormIcon(category.symbol, UIColor(hex: category.colorHex)),
                                   isOn: Bind(get: { s.guideEnabled(category) }, set: { s.setGuide(category, $0) }))
                }))
                sections.append(FormSection(id: "memory", footer: L("LumoGo merkt sich auf diesem iPhone, wozu es schon etwas erzählt hat. Kommst du wieder vorbei, bleibt es still. Ein Fluss zählt überall als derselbe."), [
                    page.toggle(L("Schon Gehörtes weglassen"), "checkmark.circle.fill", SysColor.teal, \.guideSkipHeard),
                    page.link(L("Schon gehört"), "list.bullet", SysColor.gray) { _ in HeardStoriesViewController() },
                ]))
            }
            sections.append(FormSection(id: "source", footer: L("Texte: Wikipedia (CC BY-SA 4.0), gekürzt und für die Stimme angepasst · Artikelzuordnung: Wikidata (CC0) · Orte: © OpenStreetMap-Mitwirkende"), []))
            return sections
        }
    }

    /** Grenz-Ansagen, Planer, Fortschritt, Andenken und Spiele. */
    static func longTripPage(_ model: AppModel) -> UIViewController {
        let voices = SpeechService.voices()
        return SettingsPage(L("Lange Fahrt"), model: model) { page in
            let s = page.settings
            var plates = [page.toggle(L("Kennzeichen-Spiel"), "rectangle.and.text.magnifyingglass", SysColor.blue, \.plateGame)]
            if s.plateGame {
                plates.append(page.toggle(L("Ausländische Kennzeichen"), "globe.europe.africa.fill", SysColor.green, \.plateForeign))
                plates.append(page.toggle(L("Kennzeichen vorlesen"), "speaker.wave.2.fill", SysColor.orange, \.plateVoice))
                if s.plateVoice { plates.append(PlateGameViewController.voiceRow(model, voices: voices)) }
                plates.append(FormRow.link(L("Sammlung öffnen")) { PlateGameViewController(model: model) })
            }
            return [
                FormSection(id: "borders", header: L("Grenzen"), footer: L("Begrüßt dich an der Grenze, auch ohne Navigation und offline. Bei neuen Ländern kommen Tempolimits, Maut und Besonderheiten für Pkw dazu (Stand 2026, ohne Gewähr)."), [
                    page.toggle(L("Neues Land"), "flag.fill", SysColor.red, \.borderCountries),
                    page.toggle(L("Neues Bundesland"), "map.fill", SysColor.green, \.borderStates),
                    page.toggle(L("Verkehrsregeln im Ausland"), "list.bullet.rectangle", SysColor.blue, \.borderRules),
                    page.toggle(L("Grenzen ansagen"), "speaker.wave.2.fill", SysColor.orange, \.borderVoice),
                ]),
                FormSection(id: "planners", header: L("Planer"), footer: L("Beide stehen nach dem Berechnen einer Route im „Mehr“-Menü und während der Navigation in der Navi-Leiste."), [
                    page.toggle(L("Tankplaner"), "fuelpump.fill", SysColor.blue, \.fuelPlanner),
                    page.toggle(L("Pausenplaner"), "cup.and.saucer.fill", SysColor.brown, \.breakPlanner),
                ]),
                FormSection(id: "progress", header: L("Reise-Fortschritt"), footer: L("Meilensteine: „Halbzeit!“ und „Noch 100, 50, 10 Kilometer“ auf Fahrten ab 100 km. Kinder-Ansicht: eine Figur wandert zum Ziel und beantwortet „Wann sind wir da?“."), [
                    page.toggle(L("Meilensteine ansagen"), "flag.checkered", SysColor.purple, \.journeyMilestones),
                    page.toggle(L("Kinder-Ansicht"), "face.smiling", SysColor.yellow, \.kidsView),
                ]),
                FormSection(id: "souvenirs", header: L("Andenken"), footer: L("Abzeichen und Poster findest du im Fahrtenbuch, das Poster nach Fahrten ab 20 km auch gleich bei der Ankunft."), [
                    page.toggle(L("Reise-Abzeichen"), "rosette", SysColor.orange, \.badges),
                    page.toggle(L("Reise-Poster"), "photo.artframe", SysColor.pink, \.tripPoster),
                ]),
                FormSection(id: "plates", header: L("Spiele"), footer: L("Kürzel eintippen, sehen, woher das Auto kommt, und alle Bundesländer sammeln. Geht offline. Auch im Fahrtenbuch und während der Navigation im Aktionsfeld."), plates),
            ]
        }
    }

    static func demoPage(_ model: AppModel) -> UIViewController {
        SettingsPage(L("Probefahrt"), model: model) { page in
            var rows = [page.toggle(L("Probefahrt anbieten"), "play.rectangle.fill", SysColor.purple, \.demoDrive)]
            if page.settings.demoDrive { rows.append(page.toggle(L("Ansagen in der Probefahrt"), "speaker.wave.2.fill", SysColor.blue, \.demoDriveVoice)) }
            return [FormSection(id: "demo", footer: L("Spielt eine berechnete Route im Stand ab, mit Pfeil, Spuren und Kamera wie bei der echten Fahrt. Du findest sie nach dem Berechnen im „Mehr“-Menü. Fahrtenbuch, Parkplatz und Abzeichen bleiben unberührt; fährst du wirklich los, endet sie."), rows)]
        }
    }

    /** Abschnitte auf der Seite „Warnungen“. */
    static func rescueLaneSection(_ page: SettingsPage) -> FormSection {
        let s = page.settings, model = page.model
        var rows = [FormRow.toggle(L("Rettungsgasse"), id: "rescueLane", icon: FormIcon("cross.case.fill", SysColor.blue),
                                   isOn: s.bind(\.rescueLane).onSet { _ in model.trafficSettingsChanged() })]
        if s.rescueLane {
            rows.append(page.toggle(L("Rettungsgasse ansagen"), "speaker.wave.2.fill", SysColor.blue, \.rescueLaneVoice))
            rows.append(page.toggle(L("Auch bei zähem Verkehr"), "tortoise.fill", SysColor.orange, \.rescueLaneSlow))
        }
        return FormSection(id: "rescue", footer: L("Erinnert kurz vor einem gemeldeten Stau an die Rettungsgasse (deutsche Autobahnen). „Auch bei zähem Verkehr“: ohne Meldung, wenn du auf der Autobahn länger unter 20 km/h fährst, höchstens alle 20 Minuten. Nur in Ländern, in denen sie Pflicht ist, und nur Profil Auto."), rows)
    }

    static func weatherWarningsPage(_ model: AppModel) -> UIViewController {
        SettingsPage(L("Unwetter"), model: model) { page in
            let s = page.settings
            var sections = [FormSection(id: "main", footer: L("Amtliche Warnungen des Deutschen Wetterdienstes für die Zeit, zu der du dort vorbeikommst (nur Deutschland, nur online). Geladen werden immer alle Warnungen (rund 0,5 MB, in der Navigation höchstens alle 30 Minuten); deine Route bleibt auf dem iPhone."), [
                FormRow.toggle(L("Unwetterwarnungen"), id: "weatherWarnings", icon: FormIcon("cloud.bolt.rain.fill", SysColor.indigo),
                               isOn: s.bind(\.weatherWarnings).onSet { _ in model.weatherWarningSettingsChanged() }),
            ])]
            guard s.weatherWarnings else { return sections }
            sections.append(FormSection(id: "display", header: L("Anzeige"), [
                page.toggle(L("Unwetter ansagen"), "speaker.wave.2.fill", SysColor.blue, \.weatherWarningsVoice),
                page.toggle(L("Hinweis in der Navigation"), "exclamationmark.triangle.fill", SysColor.orange, \.weatherWarningsBanner),
                page.toggle(L("Unwetter vor dem Start zeigen"), "list.bullet.rectangle", SysColor.teal, \.weatherWarningsPanel),
            ]))
            sections.append(FormSection(id: "kinds", header: L("Arten"), WeatherWarningKind.allCases.map { kind in
                FormRow.toggle(kind.label, id: "kind:" + kind.rawValue, icon: FormIcon(kind.symbol, SysColor.indigo),
                               isOn: Bind(get: { s.weatherWarningEnabled(kind) }, set: {
                                   s.setWeatherWarning(kind, $0)
                                   model.weatherWarningSettingsChanged()
                               }))
            }))
            sections.append(FormSection(id: "level", footer: L("Gilt für Sturm, Gewitter und Regen. Glätte, Schnee und Nebel werden ab der niedrigsten Stufe gemeldet, weil sie beim Fahren immer zählen."), [
                FormRow.picker(L("Ab Stufe"), options: (1...4).map { (WeatherWarning.levelLabel($0), $0) },
                               selection: s.bind(\.weatherWarningLevel).onSet { _ in model.weatherWarningSettingsChanged() }),
            ]))
            return sections
        }
    }

    static func drivingStyleSection(_ page: SettingsPage) -> FormSection {
        var rows = [page.toggle(L("Fahrstil auswerten"), "gauge.medium", SysColor.green, \.drivingStyle)]
        if page.settings.drivingStyle {
            rows.append(page.toggle(L("Ereignisse auf der Karte"), "mappin.and.ellipse", SysColor.red, \.drivingStyleMap))
            rows.append(page.toggle(L("Wochenübersicht"), "chart.bar.fill", SysColor.blue, \.drivingStyleWeeks))
        }
        return FormSection(id: "style", header: L("Fahrstil"), footer: L("Zählt starkes Bremsen, starkes Beschleunigen und schnelle Kurven aus dem GPS (nur Navigation, Profil Auto) und zeigt sie in den Fahrtdetails. Während der Fahrt kommt keine Meldung. Alles bleibt auf dem iPhone."), rows)
    }
}

/** Spritkosten: Verbrauch und Literpreis (Tankerkönig; der eigene Preis gilt nur ohne Schlüssel). */
final class FuelCostPage: SettingsPage {
    private var priceSignature = ""

    init(model: AppModel) { super.init(L("Spritkosten"), model: model) }

    required init?(coder: NSCoder) { fatalError() }

    /** Schlüssel, Sorte oder Art geändert: Preis neu holen — kurz warten, damit nicht jeder Buchstabe des Schlüssels fragt. */
    private func updatePriceIfChanged() {
        let signature = "\(settings.tankerkoenigKey)|\(settings.fuelType.rawValue)|\(settings.fuelPriceNearest)|\(settings.fuelCostEnabled)"
        guard signature != priceSignature else { return }
        priceSignature = signature
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            guard let self = self, self.priceSignature == signature else { return }
            self.model.updateFuelPrice()
        }
    }

    override func makeSections() -> [FormSection] {
        updatePriceIfChanged()
        let s = settings
        var rows = [toggle(L("Spritkosten anzeigen"), "eurosign.circle.fill", SysColor.green, \.fuelCostEnabled)]
        if s.fuelCostEnabled {
            rows.append(FormRow.stepper(L("Verbrauch"), id: "consumption", icon: FormIcon("drop.fill", SysColor.orange),
                                        value: s.bind(\.fuelConsumption), in: 2...25, step: 0.5).with {
                $0.value = L("%@ l/100 km", FormatUtils.decimal(s.fuelConsumption, digits: 1))
            })
            let icon = FormIcon("fuelpump.fill", SysColor.blue)
            if model.usesTankerkoenig {
                rows.append(toggle(L("Preis der nächsten Tankstelle"), "mappin.and.ellipse", SysColor.red, \.fuelPriceNearest))
                if let price = model.fuelPrice, price.fuel == s.fuelType {
                    rows.append(FormRow.plain(L("Literpreis"), id: "livePrice", subtitle: "\(price.sourceText) · \(Fmt.smart(price.date))",
                                              value: FormatUtils.decimal(price.price, digits: 3) + " €", icon: icon))
                } else {
                    rows.append(FormRow.plain(L("Literpreis"), id: "livePrice", value: L("wird geladen …"), icon: icon))
                }
            } else {
                rows.append(FormRow.stepper(L("Literpreis"), id: "price", icon: icon, value: s.bind(\.fuelPriceManual), in: 0.5...4, step: 0.05).with {
                    $0.value = FormatUtils.decimal(s.fuelPriceManual, digits: 2) + " €"
                })
            }
        }
        return [FormSection(id: "fuel", header: L("Spritkosten"), footer: L("Geschätzte Kosten je Route (Profil Auto) und im Fahrtenbuch: Strecke × Verbrauch × Literpreis. Der Literpreis kommt von Tankerkönig: von der nächsten offenen Tankstelle oder, ausgeschaltet, als Durchschnitt in der Nähe. Dafür brauchst du unten bei „Spritpreise“ den kostenlosen Schlüssel; nur ohne Schlüssel gilt der selbst eingestellte Preis. Ohne Netz zählt der zuletzt geladene."), rows)]
            + SettingsViewController.fuelPriceSections(self)
    }
}
