# LumoGo (iOS) – Arbeitsnotizen für Claude

**iOS-12-Ausgabe** der Navi-App (Anzeigename **LumoGo**, intern `OsmNav`/`com.jannehorst.osmnav`, **UIKit, iOS 12+**).
Abgeleitet vom SwiftUI-Stand für iOS 16 (Commit 71deabc). Karte: MapLibre 6.31.0,
Routing: OSRM (+ OpenRouteService/Valhalla für „Meiden“), Suche: Photon → Nominatim/Overpass. Details: `README.md`. Sprache der Oberfläche/Doku: **Deutsch**
(Quellsprache), Englisch über String-Kataloge. Der Nutzer schreibt Deutsch → auf Deutsch antworten.

> **Hinweis:** Es gibt eine iOS-15-Kopie in `/Users/janneshorst/Downloads/LumoGo-iOS15` (abgeleitet von diesem Stand,
> Siri/Live-Aktivität/Sperrbildschirm-Widgets nur ab iOS 16). Änderungen hier nicht automatisch dort.

## iOS-12-Umbau (wichtig)
- **Kein SwiftUI, kein async/await, keine Widgets/Live-Aktivität/App Intents.** Ersatz:
  `L("…")`/`Fmt.*` (`Shared/Compat.swift`), `Job`/`Future`/`awaitCallback` (`Shared/Job.swift`),
  `@Live` + `Changes.observe` statt `@Published` (`UI/Live.swift`), Siri über NSUserActivity + „Zu Siri hinzufügen“.
- Oberfläche in `OsmNav/UI/`: `Theme` (hell/dunkel selbst), `Icon.image` (SF Symbols ab iOS 13, sonst Material-Font
  über `IconMap`), `FormViewController` (Ersatz für `Form`), `presentSheet` (Halb-Blatt), `Settings/`, `Sheets/`, `Main/`.
- Neue Symbole: SF-Symbol-Name benutzen und in `UI/IconMap.swift` einen Material-Codepoint eintragen.
- Kein Xcode auf dem Windows-Rechner: kompiliert wird nur in GitHub Actions (`build-ipa.yml`, Xcode 16, Log als Artefakt).
- Übersetzungen: `python -I -X utf8 Tools/l10n_keys.py .` findet `L()`-Schlüssel, die im Katalog fehlen (muss
  „APP: 0 fehlen“ zeigen; ohne `-X utf8` stürzt die Ausgabe unter Windows bei „→“ ab).
- Getestet wird vom Nutzer auf einem **iPhone 6 mit iOS 12** (sideloaded). Viele iOS-12-Eigenheiten zeigen sich erst dort.

## Rahmenbedingungen (wichtig)
- **Kostenloses Apple-Developer-Konto** → *keine* iCloud-Entitlements (Signing bricht). `CloudSync.swift` ist
  vorhanden, aber **ausgeschaltet** (kein Schalter in den Einstellungen, kein Entitlement). Nicht wieder einbauen,
  außer der Nutzer hat ein bezahltes Konto. Ersatz: Datensicherung als Datei (`BackupManager`).
- Kein CarPlay, kein PiP (siehe README).
- Git-Repo `Jannes123948/LumoGO-iOS12` (privat). Committen/pushen nur nach Zustimmung des Nutzers.
- Der Nutzer wählt Features aus Vorschlagslisten („nr 1 nr 3 …“) – nicht ungefragt Neues einbauen.

## Bauen / Version / Release
- Kein Xcode hier: jeder Push auf `main` startet `.github/workflows/build-ipa.yml` (Runner **`macos-15-intel`**, Xcode 16,
  unsigniert). Fehler: `gh run view <id> --log-failed | grep error:`. Artefakt `LumoGo-<Version>-ipa` mit `LumoGo.ipa`.
- Runner bekommen manchmal 15 min keinen Mac → „The job was not acquired by Runner“ = kein Codefehler → `gh run rerun <id>`.
- Ablauf je Version (vom Nutzer gewollt): Änderung → fragen „als Version X committen, pushen, Release?“ → nach „ja“
  `MARKETING_VERSION` und `CURRENT_PROJECT_VERSION` (+1) im pbxproj → Commit (Attribution) → Push → CI abwarten →
  IPA laden, `CFBundleShortVersionString` prüfen → `gh release create vX LumoGo.ipa --target <VOLLE SHA> --title "LumoGO vX – <Codename>"` (kurze SHA abgelehnt). Vorher neuen lustigen Codenamen in `App/AppInfo.swift`.
- Neue Dateien in `OsmNav/`, `Shared/`, `LumoGoShare/` werden automatisch mitgebaut (synchronisierte Ordner).
- Windows: Python mit `newline=''` schreiben (sonst CRLF); `grep -c $'\r'` liefert bei 0 Treffern Exit 1 → nicht in `&&` vor `git commit`.

## Übersetzungen
Katalog `OsmNav/Resources/Localizable.xcstrings` (de = Schlüssel, en = Übersetzung). `Tools/l10n.py` erwartet einen
**iphoneos**-Build; mit Simulator-Build stattdessen die `.stringsdata` unter
`~/Library/Developer/Xcode/DerivedData/OsmNav-*/Build/Intermediates.noindex/OsmNav.build/Debug-iphonesimulator/…`
auslesen und fehlende Schlüssel direkt per Skript in den Katalog schreiben (Format: `localizations.de/en.stringUnit`).
Interpolationen heißen `%@` / `%lld`. Katalog per Skript schreiben mit
`json.dumps(d, ensure_ascii=False, indent=2) + "\n"` und sortierten Schlüsseln (kein `separators=` → sonst ändert sich jede Zeile). Siri-Sätze: `OsmNav/Resources/en.lproj/AppShortcuts.strings`
(max. **10** AppShortcuts pro App – aktuell 10 belegt: Home, Favorit, Tanken, Suche, Ankunft, Auto, Zum Auto,
Beenden, Wie geht es weiter, Markieren).
**Ändert sich ein langer Footer-Text, ändert sich sein Schlüssel** → neue Übersetzung nötig, alten Eintrag löschen.

## iOS-12-Phase gebaut (Releases v0.0.x–v0.4.0, alle kompilieren; Gerätetest teils offen)
| Feature | Dateien / Stelle |
|---|---|
| Standort-Pfeil als UIImageView (MapLibre-Symbol erschien auf iOS 12 nie) | `MapController.layoutPuck/setPuckImage` |
| OSRM unter iOS < 14 per http (Server nur TLS 1.3) | `OsrmClient.scheme/supportsTls13`, ATS-Ausnahme in `OsmNav-Info.plist` |
| Glas-Optik (Beta), Standard aus, Einschalten mit roter Warnung | `UI/LiquidGlass.swift` (`GlassRenderer`: drawHierarchy-Abgriff nach `mapViewDidFinishRenderingFrame`, adaptiv; CIKernel im Hintergrund; `GlassSurface` in `CardView`/`BlurView`), `SettingsViewController.glassPage` |
| Bildrate 30/60 (gilt für Karte, auch ohne Glas); iPhone 6/6s bei 60 ohne 3D-Gebäude | `AppSettings.glassFps`, `MapController.framesPerSecond`, Karte → Kartenstil |
| Meiden über OpenRouteService (eigener Schlüssel) | `OpenRouteServiceClient` in `Routing/RouteAvoid.swift`, Endpunkt `api.heigit.org/openrouteservice/v2/…`, `AppSettings.orsKey`, `RouteFetcher.avoidFailureNote`, Seite „Route meiden“ |
| Navigation auf dem Sperrbildschirm (Mitteilung / „Wie Musik-Player“) | `Services/LockScreenNav.swift`, Hook in `AppModel.updateHud/stopNavigation`, `SpeechService` (kein Mischen/Freigeben solange `playerActive`) |
| Querformat in der Navigation | wie iOS 16: `MainViewController.applyNavLayout` baut um (Navi-Spalte links = `column`; Hinweise, Knöpfe und Aktionsfeld rechts = `sideColumn`). Neue Zeilen in `columnOrder` **und** ggf. `sideRows` eintragen; Pfeil über `MapController.setLeftInset/layoutChanged`, Straßenname über `placeFloatingRoad`, `NavBottomBar.fitEndButton` (✕ statt „Beenden“ bei wenig Breite) |
| Lage der Manöver auf der Route | `RouteProgressTracker.starts`: Manöverpunkte werden auf der Linie gesucht. **Nie** die Schrittlängen von OSRM aufaddieren, sie sind ≈ 0,2 % länger als die Linie (Abbiegepfeil begann hinter der Ecke) |
| Verspätete Routen-Antworten | `AppModel.routeRequestNumber`: jede Anfrage zählt hoch, ältere Antworten werden verworfen (sonst Route zum alten Ziel). Gescheiterte Neuberechnung: 15 s Pause, keine erneute Ansage (`rerouteFailed`) |
| Dicke Abbiegepfeile | `BoldArrow` in `UI/Icon.swift`: Die Material-Schrift hat kein „fett“, deshalb werden die Manöverpfeile auf iOS 12 bei `weight: .bold` selbst gezeichnet (Maße nach den fetten SF-Symbolen der iOS-16-Version) |
| Suche: Wortanfänge + Nähe zuerst | `Network/PhotonClient.swift`, `SearchFetcher.nearFirst` (75 km), `MapController.centerPoint` als Ersatz-Standort |
| OSM-Wechsel bei „Komplett offline“ nur mit Rückfrage (OSM gibt es offline nicht) | `SettingsViewController.confirmOsmOnline` |
| Hinweise nicht als Buchstaben-Säule / „…“ | `PillView.updateMaxWidth` (Fensterbreite), Toast `preferredMaxLayoutWidth` |
| Keine stehenden Lade-Kreise in Knöpfen | `FilledButton` (nur start/stop, `hidesWhenStopped = true`) |
| Head-up-Anzeige (HUD-Knopf rechts, nur Navigation; gespiegelt, quer kompakt) | `UI/Main/HeadUpViewController.swift`, `AppSettings.headUpMirror` |
| Blendwarnung (Sonne < 15° in Fahrtrichtung, nicht bei Bewölkung laut Routen-Wetter) | `Util/SunPosition.swift`, `AppModel.updateSunGlare`, Pille `sunGlareRow` |
| Neues Widget-Design (Beta), Schalter `barWidgets` (Design & Farben, Standard aus): Musik und Wetter in der Navigation in der unteren Leiste statt als Karten oben | `BarMusicView` (`UI/Sheets/MusicViewController.swift`), `BarWeatherView` (`UI/Main/WeatherPillView.swift`), `NavBottomBar.updateWidgets`, `MainViewController.widgetsInBar` |
| Sprachausgabe: eine Warteschlange | `Services/SpeechService.swift`: **ein** Synthesizer für Ansagen, Bausteine und Geschichten, das Nächste startet erst nach `didFinish`/`didCancel` (`next`, `ended`, Sicherheitsnetz `watch`/`enforceStop`). **Keinen zweiten Synthesizer** einbauen, sonst reden wieder beide gleichzeitig (Nutzermeldung) |
| Geschichten vorlesbar | `Network/GuideSpeech.swift` (nur für die Ausgabe: Jahreszahlen, „im 19. Jahrhundert“, „Friedrich II.“ als Wörter), eigene Stimme/Tempo `storyVoiceIdentifier` (leer = wie Navigation) und `storyRate`, Seite Sprachausgabe |
| Musik/Wetter in der Leiste ausblenden | Knöpfe rechts und im Hochwisch-Menü schalten `barMusicShown`/`barWeatherShown`; läuft nichts, öffnet Musik den großen Player (`MusicControl.toggleBarRow`) |
| Standort-Knopf | `AppModel.recenter`: ohne Navigation unter Zoom 15 wieder auf 16; `recenterZoom` hält das Ziel 2,5 s, `CameraFollow.offsetLat/Lon` gleitet zur Mitte, weil ein GPS-Punkt die Kamerafahrt abbricht |
| Parkuhr (Parkschein/Parkscheibe) | `Model/ParkingTimer.swift` (gleich in beiden Fassungen: Scheibe = nächste halbe Stunde, Losgehen = Fußweg + 5 min, ohne Fußweg 10 min vorher), `ParkedCar.expires/disc/reminder`, `ParkingStore.scheduleTimer` (zwei Mitteilungen), `AppModel.setParkingTimer/updateParkingTimer` (Losgehzeit rückt mit dem Standort mit, nur solange die App offen ist), `UI/Sheets/ParkingTimerViews.swift`, `ParkingViewController.timerSection` (SmallSheets), Chip in `SearchPanelView`, Schalter `parkingTimerWalk`, `parkingTimerOnMap` |
| Suche: Nahes zuerst | `Network/SearchRanking.swift` (gleich in beiden Fassungen): „Mc donalds“ → „Mcdonalds“ (mit Leerzeichen liefern Photon/Nominatim Treffer in Indien, Portugal, USA), ohne nahen Treffer zweiter Versuch zusammengeschrieben, Filialen nach Entfernung, weit entfernte Läden/Straßen fallen weg, wenn es nahe gibt |
| Orts- und Straßennamen auf der Vektorkarte (nur iOS 12, ab iOS 13 zeichnet MapLibre selbst) | `Map/MapLabelOverlay.swift`: MapLibre 6.31 zeichnet unter iOS 12 keine Kartenschrift. Namen kommen aus den geladenen Kacheln (`MLNVectorTileSource.features`, auch offline), Bilder in einer Ansicht über der Karte, gedrosselt neu gesucht (≥ 0,8 s), bei jeder Kamerabewegung mitgeschoben. Die Quelle muss vor jedem Stilwechsel mit `clear()` losgelassen werden (sonst Ausnahme) |
| Hochwisch-Menü flach (zwei seitlich wischbare Reihen, viel Karte frei = Nutzerwunsch); offen rückt der Pfeil mit Straßennamen in die freie Karte | `NavActionsPanel` (`UI/Sheets/OsmViews.swift`), `MainViewController.setNavActions/updateMenuCover`, `MapController.setCovered/puckY` |
| Rast- und Tanksymbole links über dem Tempo: Bank = Rastanlagen (nur Autobahn), Zapfsäule = nächste Tankstelle (nur übrige Straßen), Entfernung darunter, **kein** Hintergrund-Balken (Nutzerwunsch) | `RestStopSignsView` (NavViews), `BenchIcon` (`UI/Icon.swift`), `MotorwayInfo.fetchFuelStops/upcomingRestStops`, `AppModel.nextFuelStop/loadFuelStops` (30-km-Stücke), `AppSettings.restAreaPanel`; Autobahn-Leiste zeigt dann nur Ausfahrten |
| Musik-Knopf + Musik-Blatt (nur Musik-App von Apple, `systemMusicPlayer`; Spotify nicht steuerbar) | `Services/MusicControl.swift`, `UI/Sheets/MusicViewController.swift`, Einstellungen → Musik; „Als Nächstes“ nur bei in LumoGo gestarteten Alben/Playlists; `NSAppleMusicUsageDescription` |
| Karte zoomte beim Routen-Einpassen ganz heraus (feste Ränder > Kartenhöhe, z. B. quer) | `MapController.fit` (Ränder schrumpfen, ungültige Punkte raus, Ersatz-Zoom) |
| Pin/Route fehlten nach fehlgeschlagenem Stil-Laden | `MapController.mapViewDidFailLoadingMap` (neu laden, 3/6/9 … s) |
| Sperrbildschirm „Wie Musik-Player“: Hinweis bei laufender Musik (dann Mitteilung), erneuter Versuch bei Startfehler | `LockScreenNav.retryPlayer/onNotice` |
| 0.6.0: Quellenhinweis „© openrouteservice.org by HeiGIT“ (Lizenzpflicht; Nutzer beantragt bei HeiGIT ein Upgrade) | `RouteFetcher.orsAttribution` → `AppModel.routeAttribution` → Zeile im `RoutePanelView`; Einstellungen-Fußzeilen (Start + „Route meiden“) |
| README auf Englisch (öffentliches Repo, Projektseite für HeiGIT) | `README.md` – bei neuen Funktionen dort die Feature-Liste mitpflegen |
| 0.7.0: Ruhe-Bildschirm (Vollbild-Navi gedimmt nach N s ohne Tippen / nach Entsperren; echte Sperrbildschirm-Vollbildansicht dürfen nur Apple-Apps) | `HeadUpViewController(style: .rest)`, `MainViewController.checkRestScreen/TouchWatcher`, `AppSettings.restScreenSeconds/restScreenOnUnlock` |
| 0.7.0: Player-Feld-Bild mit Pfeil + Entfernung | `LockScreenNav.arrowImage(_:distance:)` |
| 0.7.0: Musik-Knopf blendet runden Mini-Player unter der Navi-Leiste ein (Route bleibt sichtbar); Tippen auf Cover/Titel → großes Blatt; Zahnrad → Dropdown (Popover) mit Sekunden + „Großer Player“ | `MiniPlayerView` (MusicViewController.swift), `MainViewController.toggleMiniPlayer` |
| 0.8.0: Neuberechnung ohne Kehrtwende (Schalter „Kehrtwende erlauben“, OSRM `bearings` nur für den Startpunkt, Rückfall ohne) | `OsrmClient.getRoutes(startBearing:)`, `AppModel.reroute`, `AppSettings.rerouteUTurn` |
| 0.8.0: Gewohnte Strecken lernen (gefahrene Spur bei Ankunft, ≥ 2× und öfter als jede andere Variante → erste Route über Zwischenpunkte, `continue_straight`); „Kürzere Strecke bevorzugen“ | `Routing/RouteHabits.swift` (`RouteHabitStore`, Datei `route_habits.json`), `AppModel.calculateRoute/logCompletedTrip/shorterRouteIndex`, Route-Einstellungen |
| 0.8.0: Sperrbildschirm nur Pfeil-Zeichen + Entfernung (10-m-Stufen, Mitteilung höchstens alle 2 s, Player ohne Artist/Album → nichts doppelt im Auto-Display) | `LockScreenNav.compactTitle/glyph` |
| 0.8.0: Wetter-Knopf blendet Wetter-Pille ein (wie Musik-Mini-Player), Tippen → Wetter-Blatt | `UI/Main/WeatherPillView.swift`, `MainViewController.toggleWeatherPill` |
| 0.8.0: „Kurze Ansagen“ + bessere Sprache (Ordinalwörter, Kommas statt Klammern, „Str.“, „A7“, km/h); nach Neuberechnung „Neue Route berechnet.“ statt „Los geht's auf …“; „Weitere Stimmen hinzufügen“ = Anleitung (Apps können keine Stimmen installieren) | `AnnouncementPlanner.shortMode`, `InstructionFormatter.tinyAction`, `SpeechService.polished`, `VoiceSettingsPage` |
| 0.9.0: Eigene Stimme: Bausteine selbst einsprechen, nur im App-Ordner (`Application Support/voice_clips/*.wav`); Ansage nur aus Bausteinen, wenn alle da sind, sonst TTS; `INFOPLIST_KEY_NSMicrophoneUsageDescription` | `Services/CustomVoice.swift` (`CustomVoiceStore`, `ClipRecorder`), `SpeechService.speakClips`, `AnnouncementPlanner.clips`, `AppModel.say(clips:)`, `UI/Settings/CustomVoicePage.swift` |
| 0.11.0 „Turbo-Schnecke“: Offline-Warteschlange (immer nur 1 Kartenpaket + 1 Daten-Job; Absturz iPhone 6 bei vielen Downloads = Speicher), Suche+Straßennetz aus denselben Kacheln, Bau-Blöcke 16 statt 24 Kacheln bei 1 GB RAM, Autorelease-Pools, gedrosselte Paketliste, Router nutzt geladenen Graph weiter; Offline-Einstellungen an einer Stelle (Karte → Offline), „Neues Design (Beta)“ | `OfflineMapsManager` (`wanted` nur je Sitzung, `pendingData` in UserDefaults, `dataQueue` startet erst 20 s nach App-Start, Fortschritt gebündelt über `markDirty`), `TileRoadBuilder.download(tileHandler:)`, `UI/Sheets/OfflineDownloaderViewController.swift`, `SettingsViewController.mapOfflinePage`, `AppSettings.offlineNewDesign` |
| 0.11.2 „Raketen-Schildkröte“: Straßennetz schneller — Kacheln parallel zerlegen (`processTile` + `Job.concurrentMap`), Decoder verlässt ungewollte Layer sofort, `building` nur Geometrie (`geometryOnly`), Kreuzungs-Ergänzung mit flachen Arrays, Suchdaten parallel zum Bau (Future), Daten-Job wieder normale Priorität | `TileRoadBuilder.build/addMissingJunctions`, `VectorTile.init(geometryOnly:)`, `OfflineMapsManager.buildCombined` |
| 0.12.0 „Stoppuhr-Faultier“: Bau-Details beim Offline-Paket (Laden/Bauen-Zeit, Kacheln iPhone/Internet, „Bremst gerade“, letzte Messung gespeichert), Schalter Karte → Offline → „Bau-Details anzeigen“ (Standard an); Stadtflächen-Raster nur über betroffene Zeilen; freier Speicher nur alle 15 s abgefragt | `BuildStats` (TileRoadBuilder.swift), `OfflineMapsManager.buildDetailLines/lastBuildStats` (UserDefaults `offline_build_stats`), `AppSettings.offlineBuildDetails` |
| 0.14.0 „Umweg-Uhu“ (aus der iOS-16-Fassung 0.12/0.13 übernommen): Verkehrslage der Autobahn GmbH (TLS 1.2, geht auf iOS 12) mit 10 Einzelschaltern + Stau-Umfahrung (Navigation → Verkehrslage), „Sperrung umfahren“, Zurück zum Start, Reihenfolge optimieren, Umsortieren berechnet neu, Fix „1000 m“ → „1,0 km“ | `Network/AutobahnTraffic.swift` (blockierend, `Job.concurrentMap`), `Routing/StopOptimizer.swift` (OSRM `trip` per `OsrmClient.scheme`), `UI/Sheets/TrafficViews.swift` (`RouteTrafficRow`, `TrafficViewController`, `JamDetourBannerView`, `ReturnTripChipView`), `AppModel` „MARK: Verkehrslage/Stau-Umfahrung/Zurück zum Start“, `MapController.setTraffic/setTrafficPois`, `SettingsViewController.trafficPage`; Sperrflächen über ORS `avoid_polygons` (mit Schlüssel) bzw. Valhalla `exclude_polygons` (nur iOS 14+) — **ohne ORS-Schlüssel gibt es auf iOS 12/13 keine Umfahrung**. Siri: neue `SiriShortcut`-Fälle (traffic, avoidJam, returnToStart, optimizeStops, openTraffic) + `NSUserActivityTypes` in `OsmNav-Info.plist` (hier keine 10er-Grenze) |
| 0.14.1 „Kreisel-Koala“ (aus iOS-16-Fassung 0.13.1): Routen-Panel scrollt (Knöpfe bleiben sichtbar, max. 55 % Höhe), Route wird in den gemessenen freien Bereich eingepasst, eigenes Kreisverkehr-Symbol mit Ausfahrt-Nummer | `RoutePanelView.detailsScroll`, `MainViewController.reportRouteOverlay` → `AppModel.setRouteOverlay`, `RoundaboutGlyph` (`NavViews.swift`, auch Sperrbildschirm), `ManeuverIconResolver.Icon.roundaboutAngle/roundaboutExit` |
| 0.15.0 „Winter-Wiesel“ (aus iOS-16-Fassung 0.14/0.15): Neues Design (Beta) (Schalter Einstellungen → Aussehen: Mehr-Knopf statt linker Spalte, schmale Zielzeile, kompaktes Routen-Panel mit Chips), 3D nach der Kreuzung (`updateNavFlat`), Jahreszeiten-Deko (Schnee/Feuerwerk/Ostereier/Blüten/Schmetterlinge/Laub/Kürbisse, Design & Farben → Jahreszeiten-Deko) | `MainViewController.moreButton/showMoreMapMenu`, `RoutePanelView.applyCompactDesign`, `WaypointsCard` (compact), `Map/SeasonalDecor.swift` (`Season`, `SeasonalEffectView` = CAEmitterLayer, identisch mit iOS-16-Fassung), Einstellungen `newDesign`/`seasonalDecor` |
| 0.16.0 „Karten-Kauz“ (aus iOS-16-Fassung 0.16): OpenStreetMap – Kartenfehler melden (Pin in der Kartenmitte → Text per Abfrage → anonymer/angemeldeter Hinweis), offene Hinweise als Sprechblasen auf der Karte (ab Zoom 12, ohne Navigation, Kommentieren angemeldet), Tempolimit korrigieren (Schild antippen; im Stand Formular, sonst gemerkt; OAuth2-PKCE mit eigener Client-ID, Testserver), Knopf links/„Mehr“/Einstellungen; neues Design in der Navigation: Griff an der Navi-Leiste, Hochwischen öffnet Aktionsfeld (Melden + Aktionen) | `Network/OsmApi.swift` (identisch mit iOS-16-Fassung), `UI/Sheets/OsmViews.swift` (`OsmViewController`, `NoteViewController`, `SpeedFixViewController`, `NotePickCard`, `NavActionsPanel`), `AppModel` „MARK: - OpenStreetMap“, `SpeedLimitMap.Segment.wayId`, `NavBottomBar.setGrip/onExpand`, `SpeedIndicatorView.onSignTap` |
| 0.17.0 „Schneemann-Schnecke“ (aus iOS-16-Fassung 0.17): Abbiege-Kamera ohne Flackern + Zoom, der die Abbiegung zeigt; Route einpassen selbst gerechnet (Offline-Routen zoomten weit heraus); Stil-Neuversuche ohne Obergrenze (Pins offline); Jahreszeiten 2.0 (Figur im Banner und auf der Navi-Leiste mit Bewegungssensor, verschneites Logo, Schalter für Schnee/Figur/Logo), „Über LumoGo“ | `updateNavFlat`/`navTurnZoom`, `MapController.fit`, `Map/SeasonalDecor.swift` (identisch mit iOS-16-Fassung, `SeasonalMascotView`), `AppIconBadgeView.setSeason`, `SettingsHeaderCard.onTap`, `AboutViewController`/`AboutHeaderView` (`SettingsPage.swift`) |
| 0.17.1: Offline-Pakete umbenennen (Menü „Umbenennen“ in beiden Paketlisten, `OfflineMapsManager.rename` über `setContext`). Dynamic Island gibt es unter iOS 12 nicht (nur iOS-16-Fassung) | `OfflineMapsManager.swift`, `OfflineViews.swift`, `OfflineDownloaderViewController.swift` |
| 0.18.0 „Rentier-Rakete“: Homescreen-Symbol je Jahreszeit (`SeasonalAppIcon`, Symbolsätze `AppIcon-*`, `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES`, Schalter `seasonalAppIcon`), Karten-Flocken eigener Schalter `seasonalMapParticles`, Bushaltestellen ausblendbar (`busStops`, Standard aus), Musik/Wetter volle Breite unter der Suchleiste, echtes App-Symbol im Banner (`AppLogo`) | `SeasonalDecor.swift`, `MapController.swift`, `MainViewController.swift`, `WeatherPillView.swift`, `MusicViewController.swift`, `SettingsPage.swift` |
| 0.18.1 „Haltestellen-Hamster“: Haltestellen wirklich ausblendbar: `MapController.applyTransitStops` filtert `poi_transit` **und** `poi_r1/r7/r20` (dort stehen sie ebenfalls), neuer Schalter `railStops` (Standard an) neben `busStops` | `Map/MapController.swift`, `AppSettings`, `SettingsViewController` |
| 0.21.0 „Probefahrt-Pinguin“ (Sprung von 0.19.3, damit beide Ausgaben gleich heißen): alles aus iOS 16 0.20.0 und 0.21.0, je eigener Schalter. Logik ist aus der iOS-16-Fassung übernommen (`Services/TravelGuide.swift`, `JourneyTracker.swift`, `Network/GuideClient.swift`, `GuideText.swift`, `WeatherWarnings.swift`, `Model/Regions.swift`, `Badges.swift`, `Plates.swift`, `DrivingStyle.swift`, `Routing/TripPlanners.swift`, `DemoDrive.swift`, `RescueLane.swift`): Änderungen immer in beiden Repos | Oberfläche in UIKit: `UI/Sheets/CompanionViews.swift` (Hinweise über der Karte), `GuideViewController`, `PlannerViewControllers`, `KidsViewController`, `BadgesPosterViews`, `PlateGameViewController`, `DrivingStyleViews`, `UI/Settings/LongTripPages.swift`; Einbau `MainViewController.updateCompanions`, klassisches Design über `journeyButton` |
| 0.21.1 „Kennzeichen-Känguru“: Kennzeichen-Spiel als Sammelalbum (Ring, Kacheln je Bundesland, Albumseiten, Belohnung beim Sammeln), eigene Stimme `plateVoiceIdentifier` (leer = Navi-Stimme; `say(voice:)`). `PlateHost` baut Inhalte nur bei geändertem Schlüssel neu, sonst störte jede Einstellungs-/Tempo-Änderung das Wischen | `UI/Sheets/PlateGameViewController.swift`, `Model/Plates.swift` (`PlateSort`, `Plates.totals`), `LongTripPages.swift` |
| 0.19.1 „Schilder-Schildkröte“: Straßenname ohne Navigation unten zwischen den Knöpfen, **nicht** mehr unter dem Pfeil in der Bildmitte (Nutzermeldung) | `MainViewController.floatingRoadCenterY` |
| 0.19.0 „Regenradar-Rabe“: acht Funktionen wie iOS 16, je eigener Schalter: Falschfahrer-Warnung (`Routing/WrongWay.swift`), Parken am Ziel (`Network/DestinationParking.swift`), Fahrzeugprofil (`Routing/VehicleRoute.swift`, nur ab iOS 14, sonst deutliche Warnung), Regenradar (`Network/RainRadar.swift`, DWD, ein Bild je Ausschnitt: Umkreis `rainRadarRadius` 25–200 km oder `rainRadarGermany`, Quellenangabe Pflicht), Kontakte (`Services/ContactSearch.swift`), Listen, Tempo-Verlauf, Jahresrückblick (`Model/YearReview.swift`) | `UI/Sheets/DrivingBanners.swift`, `PlaceListsViewController.swift`, `YearReviewViewController.swift` |
| 0.19.0: Nutzungsregeln: Nominatim nie beim Tippen (`typing:`), OpenFreeMap höchstens 4 parallele Downloads, kein Tankerkönig-Schlüssel im Code (auch kein Demo-Schlüssel), Lizenztexte. Offen: OpenFreeMap erlaubt je Offline-Download nur 3000 Kacheln/50 MB | `SearchFetcher.swift`, `VectorTileSource.swift`, `App/Licenses.swift` |
| 0.18.2 „Funkstille-Fuchs“: OSM-Hinweise auf der Karte (`osmNotesOnMap`) **standardmäßig aus** (Nutzerwunsch) | `AppSettings.swift` |
| Codename je Version (Einstellungen-Kopf, Release-Titel „LumoGO v x.x.x – Codename“) | `App/AppInfo.swift` (`codename` bei jedem Release neu, lustig) |
| 0.7.0: Pfeilspitze des Abbiegepfeils fehlte auf iOS 12 → Fläche statt gedrehtes Symbol (**gedrehte Symbolebenen mit Bild erscheinen auf iOS 12 nicht**) | `MapController.setManeuverArrow` (Dreieck in Metern, bei Zoomänderung neu) |

## Davor (SwiftUI-Phase) gebaut
| Feature | Dateien / Stelle |
|---|---|
| Route meiden (Maut/Autobahn/Fähre) | `Routing/RouteAvoid.swift` (`ValhallaClient`, `RouteAvoidOptions`, `OsrmRoute.mergingLegs`), `RouteFetcher.swift`, Menü `AvoidMenu` in `RoutePanel.swift`, Einstellungen |
| Blitzer-Warnung | `HazardKind.speedCamera` (`Routing/Hazards.swift`), Overpass-Abfrage in `Routing/SpeedLimits.swift`; **Standard aus** (Rechtslage DE/CH) |
| Eigene Markierungen | `Model/MapMarker.swift`, `MarkerStore` (in `Stores/Stores.swift`), `Views/MarkersSheet.swift`, Pins über die Favoriten-Ebene (ID-Präfix `marker:`), Warnung via `markerHazards` im `AppModel` |
| Datensicherung (JSON) | `Stores/BackupManager.swift`, `BackupSettingsPage` in `SettingsView.swift` |
| Statistik (Zeitraum/Kennzahl) | `Views/TripStatsView.swift` (`TripStats.Period/Metric/Bucket`) |
| Siri-Intents | `App/Shortcuts.swift` (`StopNavigationIntent`, `NextInstructionIntent`, `AddMarkerIntent`; `ToggleVoiceIntent`, `SearchAlongRouteIntent` nur in Kurzbefehle) |
| Ausfahrts-Spurhinweis | `AppModel.updateExitHint`, `MotorwayInfo.exitHintSentence/exitIsOnLeft` |
| Tempo-Toleranz nach Straßenart | `AppSettings.tolerance(limit:motorway:)`, `AppModel.updateSpeed` |
| Pausen-Erinnerung | `AppModel.updateBreakReminder` (reine Fahrzeit, Stillstand >15 min setzt zurück) |
| Einstellungen als Menüs | `Views/SettingsView.swift`: Navigation, Karte, Design & Farben, Suche & Orte sind Hubs mit Unterseiten. **Nur „Sprachausgabe“ und „Tempolimit“ sind noch einseitig.** |

## Bekannte Eigenheiten / Fallstricke
- **Offline-Pakete nie beim App-Start automatisch fortsetzen** (0.11.0 eingebaut, in 0.11.1 entfernt): MapLibre prüft
  dann das ganze Paket auf dem Thread, der die Karte lädt, und schickt tausende Fortschrittsmeldungen → App ~20 s
  eingefroren, Karte ~25 s schwarz (iPhone 6). Schwere Hintergrundarbeit beim Start verzögern, Fortschritt bündeln.
- **OSRM-Server unterstützen kein `exclude=`** („Exclude flag combination is not supported“, auch per http getestet).
  „Meiden“ holt den Streckenverlauf von OpenRouteService (mit Schlüssel) bzw. Valhalla (ohne) → Zwischenpunkte
  (≤ ~45, ≥ 3 km Abstand) → OSRM; danach werden die Zwischen-Etappen zusammengeführt. Offline-Routing/GPX ignorieren „Meiden“.
- **FOSSGIS-Server (`router.project-osrm.org`, `routing.openstreetmap.de`, `valhalla1…`) sprechen nur TLS 1.3**,
  iOS 12/13 nur TLS 1.2 → OSRM dort per `http`. Valhalla leitet http auf https um → unter iOS 12 nur mit ORS-Schlüssel.
  Alle anderen Hosts (Nominatim, Photon, Overpass, Open-Meteo, Tankerkönig, OpenFreeMap, tile.openstreetmap.org,
  api.heigit.org) können TLS 1.2. Prüfen: `openssl s_client -connect host:443 -tls1_2 -cipher ECDHE-RSA-AES128-GCM-SHA256`.
- **api.openrouteservice.org ist seit 24.11.2026 abgeschaltet (410)** → `api.heigit.org/openrouteservice/v2/…`.
  Anmeldung `account.heigit.org/signup` ist eine moderne Web-App → in Safari 12 leer → Nutzer muss am PC anmelden.
- MapLibre zeichnet auf „alten“ Geräten (iPhone 6/6s) ohne Vorgabe fest mit 30 fps; das iPhone 6 schafft 60 fps nur
  ungleichmäßig (~40) → wirkt ruckeliger als 30.
- iOS 12: `UIActivityIndicatorView.hidesWhenStopped = false` macht einen gestoppten Kreisel sichtbar; mehrzeilige
  `UILabel` ohne `preferredMaxLayoutWidth` brechen nach jedem Buchstaben um.
- OSM-Rasterkarte bleibt bei „Nur Offline-Karten“/„Komplett offline“ leer (keine Offline-Pakete für OSM).
- `System-Python 3.9` hat TLS-Probleme → für HTTP-Tests `curl` benutzen.
- Overpass-Hazard-Abfrage steckt in `SpeedLimitMap.load` (`includeHazards = hazardWarnings || speedCameraWarnings`).
- `HazardDetector.project(... maxOffset:)`: Blitzer/Markierungen 40 m, sonst 20 m, Schulen 80 m.
- Zsh: bei `grep --include=*.swift` Glob-Fehler → Muster quoten oder `grep -r` ohne `--include`.
- `Date().formatted(...)`/`String(localized:)` werden überall für Texte genutzt, die Sprachausgabe ebenfalls (`say(String(localized:…))`).

## Offene Ideen (Nutzer hat noch nicht gewählt)
Zuletzt vorgeschlagen, noch nichts davon gebaut:
1. Zwischenstopps per Drag & Drop umsortieren + „Reihenfolge optimieren“
2. Geschwindigkeits-Chronik pro Fahrt (Tempo über Strecke, Überschreitungen rot)
3. Rückweg mit einem Tipp („Zurück zum Start“)
4. Ladesäulen-Planung für E-Autos (Reichweite/Akkustand)
5. Fahrstil-Auswertung (Wochenübersicht)
6. Abfahrtszeit-Vergleich (jetzt / +30 / +60 min, nur Wetter/Tageszeit, kein Live-Verkehr)
7. Pendler-Karte nach Tageszeit
8. Kalender-Abfahrtserinnerung („Jetzt losfahren“)
9. Mehrtages-Touren in Etappen
10. Markierungen per Langdruck an beliebigen Punkten
11. Listen/Sammlungen (z. B. „Urlaub 2026“) mit Route durch alle Punkte
12. Foto an Markierung (lokal)
13. Widget „Nächste Fahrt“, Teilen einer Fahrt als Bild, Jahresrückblick
14. Automatisch Tag/Nacht; Apple-Watch-Haptik (mit Gratis-Konto schwierig)
Empfohlen wurden zuletzt: Nr. 1, 3, 2.

## Nächste Schritte (Stand v0.5.0, 2026-12-18)
- Neu in 0.5.0 auf dem iPhone 6 prüfen: HUD (gespiegelt, quer), Blendwarnung, Rast- und Tanksymbole links,
  Musik-Blatt (Zugriffsabfrage, Cover, Spulen, „Als Nächstes“), Karte zoomt nicht mehr ganz raus, Pin erscheint.
- Kurven-, Tunnel-, Spur- und „Route offline sichern“-Funktionen gab es schon (nicht neu vorschlagen).

## Davor (Stand v0.4.0, 2026-12-14)
- Vom Nutzer auf dem iPhone 6 bestätigen lassen: Lade-Kreise in „Auf der Route“/„Mehr“/„Starten“ weg, „Komplett
  offline“-Hinweis vollständig, Suche („Ratze“ → Ratzeburg oben), Sperrbildschirm (beide Modi), Bildrate 30/60,
  Glas-Optik (Aussehen/Ruckeln), Meiden mit ORS-Schlüssel (Nutzer muss ihn am PC holen).
- Außerdem nie auf dem Gerät geprüft: Blitzer/Markierungen-Warnung, Ausfahrts-Hinweis, Pausen-Erinnerung,
  Siri-Sätze, Datensicherung (Export → Import).
- „Sprachausgabe“ und „Tempolimit“ ggf. ebenfalls in Unterseiten teilen (Nutzer hatte „alle“ gesagt, wir haben beide bewusst ausgelassen).
