# LumoGo for iOS 12

**LumoGo** is a free, non-commercial turn-by-turn navigation app built entirely on **OpenStreetMap** data.
This edition is written in UIKit and runs on **iOS 12 and later**. It is developed and tested on an iPhone 6,
so older devices that can no longer run current navigation apps stay useful in the car.

It is a hobby project: there is no App Store release, no tracking, no ads and no account.

➡️ **Download:** the latest `LumoGo.ipa` is on the [Releases page](https://github.com/Jannes123948/LumoGO-iOS12/releases).

## Features

**Navigation**
- Turn-by-turn guidance with voice announcements (German and English), optionally as short announcements (“Now turn left”)
- Own voice: record the announcements yourself (clips stay in the app only; the normal voice fills in whatever is missing)
- Rerouting without a U-turn (switchable) and learned routes: a route you always drive is suggested first
- Weather pill below the navigation bar (like the music mini player)
- Lane arrows, motorway exit hints and a motorway bar with upcoming exits and junctions
- Small symbols with the distance above the speed: a bench for rest areas ahead on motorways, a fuel pump for the next petrol station on other roads
- Warnings for sharp curves, speed limits (with a tolerance per road type), hazards and a break reminder
- Traffic on German motorways (Autobahn GmbH): jams, closures and roadworks on your route with warnings and
  announcements, the reported delay added to the arrival time, coloured lines on the map, chargers and truck parking
- Jam detour while driving: if a reported jam ahead costs enough time, LumoGo offers a route around it
  (“Detour saves ≈ 12 min” – accept or decline, or take it automatically). Needs an openrouteservice key on iOS 12/13
- Wrong-way warning: a large red banner and a spoken alert if you drive against a motorway or one-way street (online, OpenStreetMap data)
- Parking at the destination: suggests car parks shortly before you arrive, then guides you on foot
- Sun glare warning when the sun is low in the direction of travel (calculated on the device)
- Severe weather warnings along your route for the time you will be there (Germany, Deutscher Wetterdienst)
- Emergency corridor reminder before a reported jam or in slow motorway traffic
- Travel guide: tells short stories about villages, rivers, castles and more as you pass them, each one only once
- Border greetings for states and countries, with the most important traffic rules abroad
- Test drive: plays a calculated route while you are parked, with arrows, lanes and announcements
- Tunnel mode: the position keeps moving along the route when GPS drops out
- Head-up display: a simplified, mirrored view for reflecting the screen in the windscreen at night
- Navigation on the lock screen (as a notification or in the media player area): just the turn arrow and the distance, updated every few metres
- Rest screen: after a few seconds without touching the screen, or after unlocking, a dimmed full-screen view with a
  large arrow, distance and street that lights up before each turn
- Music controls for Apple’s Music app in a small round mini player below the navigation bar (the route stays
  visible): play/pause, next song, skip by an adjustable number of seconds, cover art; the full music sheet adds
  previous song and “up next” for albums and playlists started from LumoGo

**Planning**
- Routing with OSRM, including alternatives and waypoints
- Optimize the order of any number of stops with one tap (OSRM trip service, offline by straight-line distance);
  reordering stops recalculates the route
- “Back to start”: after a trip, one tap takes you back to where you started (up to 24 hours later)
- “Avoid closure”: recalculates the route around a full closure on the motorway
- Avoid tolls, motorways or ferries, powered by [openrouteservice](https://openrouteservice.org) by
  [HeiGIT](https://heigit.org) (Heidelberg Institute for Geoinformation Technology). With your own free API key this also
  works on iOS 12; without a key LumoGo falls back to Valhalla (iOS 14+). The route shows the credit
  “© openrouteservice.org by HeiGIT” whenever its shape comes from openrouteservice.
- Vehicle profile (height, width, length, weight) for camper vans and trailers, checked with Valhalla. Needs iOS 14+; road signs always take precedence
- Rain radar on the map (Germany, Deutscher Wetterdienst)
- Weather along the route at the time you will be there (Open-Meteo)
- Elevation profile, search along the route, parking near the destination, arrival planner
- Fuel planner (is the detour to the cheaper station worth it?) and break planner
- Estimated fuel cost with the Tankerkönig price of the nearest open station (needs your own free key)
- Search with Photon and Nominatim (nearby results first) and points of interest from Overpass

**Offline**
- Offline map packages for the vector map
- Offline routing with a built-in router on a downloaded road network
- “Save route offline” downloads the map along a route with one tap; a fully offline mode is available
- Download queue: packs load one after another (search data and road network share the same tiles), so older iPhones with 1 GB RAM stay stable
- New downloader design (beta): storage overview, pack cards with remaining time and speed, area selection with size estimate
- Optional build details per pack: time spent loading tiles vs. building the road network, and what is slowing it down

**Places and trips**
- Favourites, custom map markers with warnings, search history
- Trip log with statistics, a speed chart per trip and a shareable year in review
- Travel badges, a shareable trip poster and an optional driving style score
- “Are we there yet?” view for children and a number plate game that works offline
- Lists such as “Holiday 2027” with one route through all places
- Optional contact search: the address book stays on the device, only the chosen address is looked up
- Backup and restore as a file
- Share extension: take over places from Apple Maps, Google Maps and other apps
- Siri shortcuts via “Add to Siri”

**Look**
- Two map types: vector map (MapLibre, with 3D buildings) or the classic OpenStreetMap raster map
- Light and dark mode, accent colours, 30 or 60 fps
- Optional “glass” look (beta)

## Installing

1. Download `LumoGo.ipa` from the [Releases page](https://github.com/Jannes123948/LumoGO-iOS12/releases).
2. Install it with a sideloading tool such as **AltStore** or **Sideloadly** and a free Apple ID.
   With a free Apple ID the app has to be re-signed every 7 days.

Requirements: iOS 12.0 or later (iPhone 5s and newer).

To avoid roads, LumoGo can use your own free [openrouteservice](https://openrouteservice.org) API key from
[HeiGIT](https://heigit.org)
(Settings → Navigation → Avoid on route). The sign-up page does not work in Safari on iOS 12, so create the key on a computer.

## Limitations

- No CarPlay (it needs a navigation entitlement from Apple) and no picture-in-picture (iOS allows it only for video).
- No widgets, Live Activities or App Intents, because they need iOS 14 or 16. Siri works through “Add to Siri” instead.
- Only Apple’s Music app can be controlled. iOS does not allow other apps to control Spotify and similar apps.
- The OpenStreetMap raster map is online only; offline packages exist for the vector map.
- iOS 12 cannot connect to servers that only support TLS 1.3. For this reason the public OSRM servers are
  reached over plain HTTP on iOS 12 and 13.
- Built with a free Apple developer account, so there is no iCloud sync. Use the backup file instead.

## Data and services

LumoGo would not exist without these open projects and services. Thank you!

| Purpose | Service |
|---|---|
| Map data | © [OpenStreetMap](https://www.openstreetmap.org/copyright) contributors |
| Vector map tiles | [OpenFreeMap](https://openfreemap.org) |
| Raster map tiles | [OpenStreetMap](https://www.openstreetmap.org) tile servers |
| Map rendering | [MapLibre Native](https://maplibre.org) 6.31 |
| Routing | [OSRM](https://project-osrm.org) (FOSSGIS servers) |
| Avoiding roads | [openrouteservice](https://openrouteservice.org) by [HeiGIT](https://heigit.org), [Valhalla](https://github.com/valhalla/valhalla) (FOSSGIS) |
| Search | [Photon](https://photon.komoot.io), [Nominatim](https://nominatim.org) |
| Points of interest, speed limits, rest areas | [Overpass API](https://overpass-api.de) |
| Weather | [Open-Meteo](https://open-meteo.com) |
| Travel guide texts, number plate codes | [Wikipedia](https://de.wikipedia.org) (CC BY-SA 4.0), [Wikidata](https://www.wikidata.org) (CC0) |
| Rain radar and severe weather warnings (Germany) | [Deutscher Wetterdienst](https://www.dwd.de) (CC BY 4.0) |
| Traffic (German motorways) | [Autobahn GmbH des Bundes](https://verkehr.autobahn.de) |
| Fuel prices (Germany) | [Tankerkönig](https://creativecommons.tankerkoenig.de) |
| Icons on iOS 12 | [Material Icons](https://fonts.google.com/icons) (Apache 2.0); SF Symbols on iOS 13+ |

## For developers

The project is called `OsmNav` internally (bundle ID `com.jannehorst.osmnav`). Changing the bundle ID would make iOS
treat it as a new app and lose favourites and settings. This iOS 12 edition was derived from the SwiftUI version
for iOS 16 (base commit 71deabc) and replaces SwiftUI, Combine and async/await with UIKit and small helpers.

### Building

- **With a Mac:** open `OsmNav.xcodeproj` in Xcode 16. The MapLibre Swift package is resolved automatically.
  Choose your own team for the targets **OsmNav** and **LumoGoShare** under *Signing & Capabilities*.
  Both use the app group `group.com.jannehorst.osmnav`. If you change the bundle IDs, also change the group in
  `OsmNav.entitlements`, `LumoGoShare.entitlements` and `Shared/NavWidgetState.swift`.
- **Without a Mac:** every push to `main` runs `.github/workflows/build-ipa.yml`, which builds an unsigned IPA
  for sideloading. The IPA and the build log are attached as artifacts.

New files in `OsmNav/`, `Shared/` and `LumoGoShare/` are compiled automatically (Xcode 16 synchronized folders).

### Structure (`OsmNav/`)

| Folder | Contents |
|---|---|
| `App/` | `AppDelegate` (entry point), `AppModel` (app logic), Siri shortcuts |
| `Model/`, `Util/` | `LatLon`, OSRM models, geo and format helpers, sun position |
| `Network/` | OSRM, Nominatim, Photon, Overpass and POI search clients |
| `Routing/` | Route progress, instructions, lanes, motorway info, hazards, speed limits, avoiding roads, elevation |
| `Stores/` | Favourites, markers, search history, trip log, offline search data, backup |
| `Services/` | Settings, location, speech, lock screen navigation, music control |
| `Map/` | `MapController` (MapLibre sources, layers, camera) |
| `Offline/` | Offline map packages, road network and offline router |
| `UI/` | UIKit interface: building blocks (`Theme`, `Icon`, `Form`, `Sheet`, `Charts`), `Main/`, `Sheets/`, `Settings/` |

`LumoGoShare/` is the share extension. `Shared/` contains code used by both the app and the extension:
`L()`/`Fmt` instead of `String(localized:)`/`.formatted`, `Job`/`Future` instead of async/await, `lumogo://` links.

### Translations

German is the source language, English is the translation. The language can be changed in Settings → Language.
Strings live in `OsmNav/Resources/Localizable.xcstrings` and `LumoGoShare/Localizable.xcstrings`. The key is the
German text passed to `L("…")`, and placeholders are `%@` and `%lld`. Xcode does not extract `L()` calls, so after
adding text run:

```sh
python3 -X utf8 Tools/l10n_keys.py .
```

It lists keys that are missing from the catalogs; it must report `0 fehlen` (0 missing).
