# LumoGo (iOS)

Die iOS-App heißt **LumoGo** (Anzeigename unter dem Icon). Intern heißen Projekt, Target und
Bundle-ID weiter `OsmNav`/`com.jannehorst.osmnav` — eine neue Bundle-ID wäre für iOS eine neue App
(Favoriten/Einstellungen weg).


**iOS-12-Ausgabe** (UIKit, Minimum **iOS 12**) — abgeleitet von der SwiftUI-Version für iOS 16
(Basis-Commit 71deabc), Funktionen 1:1 gleich, ohne Liquid Glass. Karte: MapLibre Native iOS 6.31.0
(Swift Package, wird von Xcode beim ersten Öffnen automatisch geladen). Kartenkacheln: OpenFreeMap,
Routing: OSRM, Suche: Nominatim + Overpass.

Was es unter iOS 12 nicht gibt und deshalb fehlt: Widgets, Live-Aktivität (Sperrbildschirm/Dynamic
Island), App Intents. Siri läuft stattdessen über „Zu Siri hinzufügen“ (Einstellungen → Navigation →
„Siri & Teilen“). Symbole: ab iOS 13 SF Symbols, unter iOS 12 Material Icons (`Resources/Fonts`,
Zuordnung in `UI/IconMap.swift`). Hell/Dunkel steuert die App selbst (`UI/Theme.swift`).

## Öffnen & starten
1. `OsmNav.xcodeproj` in Xcode öffnen (Swift Package „MapLibre“ wird automatisch aufgelöst).
2. Targets **OsmNav** UND **LumoGoShare** → *Signing & Capabilities* → jeweils eigenes
   Team wählen (für echtes iPhone nötig; ggf. Bundle-IDs `com.jannehorst.osmnav` /
   `….osmnav.share` anpassen — die Erweiterungs-ID muss mit der App-ID beginnen). Beide nutzen die
   App Group `group.com.jannehorst.osmnav` (geteilte Orte) — Xcode legt sie beim
   automatischen Signieren an; bei geänderter Bundle-ID auch die Gruppe in `OsmNav.entitlements`,
   `LumoGoShare.entitlements` und `Shared/NavWidgetState.swift` anpassen.
   Ohne Mac: GitHub Actions (`.github/workflows/build-ipa.yml`, Xcode 16) baut eine unsignierte IPA
   zum Sideloaden (AltStore/Sideloadly); das Build-Log liegt als Artefakt bei.
3. Gerät/Simulator wählen → Run (⌘R). Im Simulator Standort über *Features → Location* setzen.

## Struktur (`OsmNav/`)
| Ordner | Inhalt (Android-Pendant) |
|---|---|
| `App/` | `AppDelegate` (Einstieg), `AppModel` (Logik aus `MainActivity.kt`), Siri (`Shortcuts.swift`) |
| `Model/`, `Util/` | `LatLon`, OSRM-Modelle, `GeoUtils`, `FormatUtils` |
| `Network/` | `OsrmClient`, `NominatimClient`, `OverpassClient`, `PoiSearchClient`/`SearchFetcher` |
| `Routing/` | `RouteProgressTracker`, `InstructionFormatter`, Icons, NavZoom, BearingFilter, RoadSnapper, Höhenprofil |
| `Stores/` | Favoriten, Suchverlauf, Fahrtenbuch (UserDefaults), Offline-Suchdaten (JSON) |
| `Services/` | Einstellungen, Standort (CoreLocation), Sprachausgabe (AVSpeechSynthesizer) |
| `Map/` | `MapController` (MapLibre-Quellen/Layer/Kamera) |
| `Offline/` | Offline-Kartenpakete (`MLNOfflineStorage`), Straßennetz + Offline-Router |
| `UI/` | UIKit-Oberfläche: Bausteine (`Theme`, `Icon`, `Form`, `Sheet`, `Charts`, `ColorWheel`), `Main/` (Karte, Panels), `Sheets/`, `Settings/` |

Außerdem: `LumoGoShare/` = Teilen-Erweiterung (Orte aus Apple Karten, Google Maps & Co.
übernehmen), `Shared/` = Code für App UND Erweiterung (`L()`/`Fmt` statt `String(localized:)`/`.formatted`,
`Job`/`Future` statt async/await, `lumogo://`-Links, geteilte Orte).

**Sprachen**: Deutsch (Quellsprache) und Englisch — Einstellungen → „Sprache“ (gilt ab dem nächsten Start).
Übersetzungen in den String-Katalogen `OsmNav/Resources/Localizable.xcstrings` und
`LumoGoShare/Localizable.xcstrings` (Schlüssel = deutscher Text in `L("…")`, Platzhalter `%@`/`%lld`). Nach neuen
Texten: `python3 Tools/l10n_keys.py .` (zeigt `L("…")`-Schlüssel, die im Katalog fehlen; Xcode
extrahiert `L()` nicht selbst — neue Einträge mit `de` + `en` von Hand bzw. per Skript ergänzen).

Das Xcode-Projekt nutzt „synchronisierte Ordner“ (Xcode 16): neue Dateien in `OsmNav/`, `Shared/` und `LumoGoShare/` werden
automatisch mitgebaut, ohne sie im Projekt eintragen zu müssen.

## Unterschiede zur Android-Version
- **Zwei Karten wie auf Android** (Einstellungen → „Karte“): Vektorkarte (MapLibre, 3D) oder
  klassische OpenStreetMap-Karte (2D, nordausgerichtet, dunkel = invertierte Farben). osmdroid gibt
  es nicht für iOS — die OSM-Kacheln werden ebenfalls über MapLibre angezeigt (`Resources/osm_raster_*.json`),
  dadurch funktionieren Route/Navigation in beiden ohne doppelten Code. Offline-Kartenpakete gibt
  es wie auf Android nur für die Vektorkarte (OSM-Server verbietet Massen-Downloads).
- **Offline-Routing ohne BRouter** (das gibt es nur für Android): Beim Download eines Kartenpakets
  lädt die App zusätzlich das Straßennetz (Overpass) und routet ohne Internet mit einem eigenen
  A*-Router (`Offline/OfflineRouter.swift`) inkl. selbst erzeugter Abbiegehinweise. Keine
  Fahrstreifen-Empfehlung, keine Alternativrouten, Fahrzeiten nur geschätzt (Tempo je Straßenklasse/
  `maxspeed`).
- **Kein CarPlay**: bräuchte ein von Apple freizuschaltendes Navigations-Entitlement.
- **Kein Bild-im-Bild**: iOS erlaubt PiP nur für Video. Stattdessen laufen Standort und
  Sprachansagen bei aktiver Navigation im Hintergrund weiter (`UIBackgroundModes`).
- **Offline-Downloads** pausieren, wenn die App verlassen wird (kein Foreground-Service wie auf Android).
- UI nur auf Deutsch.
