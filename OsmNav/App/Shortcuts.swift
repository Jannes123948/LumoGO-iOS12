import UIKit
import Intents
import IntentsUI

/**
 * Siri unter iOS 12: App Intents gibt es erst ab iOS 16. Stattdessen „Siri-Kurzbefehle“ über
 * `NSUserActivity` (iOS 12): Jede Aktion lässt sich in den Einstellungen („Sperrbildschirm & Siri“)
 * per „Zu Siri hinzufügen“ mit einem eigenen Satz belegen; iOS schlägt sie zusätzlich in Spotlight
 * und auf dem Sperrbildschirm vor. Alle öffnen die App — Antworten (Ankunftszeit, „Wo ist mein Auto?“)
 * spricht dann die App selbst.
 */
enum SiriShortcut: String, CaseIterable {
    case home, favorite, fuel, search, status, car, stop, next, marker, walkToCar, toggleVoice, alongRoute
    case traffic, avoidJam, returnToStart, optimizeStops, openTraffic

    static let typePrefix = "com.jannehorst.osmnav.shortcut."

    var activityType: String { Self.typePrefix + rawValue }

    var title: String {
        switch self {
        case .home: return L("Nach Hause navigieren")
        case .favorite: return L("Zu Favorit navigieren")
        case .fuel: return L("Tankstellen in der Nähe")
        case .search: return L("Ort suchen")
        case .status: return L("Wann komme ich an?")
        case .car: return L("Wo ist mein Auto?")
        case .stop: return L("Navigation beenden")
        case .next: return L("Wie geht es weiter?")
        case .marker: return L("Hier markieren")
        case .walkToCar: return L("Zum Auto navigieren")
        case .toggleVoice: return L("Ansagen ein-/ausschalten")
        case .alongRoute: return L("Auf der Route suchen")
        case .traffic: return L("Wie ist der Verkehr?")
        case .avoidJam: return L("Stau umfahren")
        case .returnToStart: return L("Zurück zum Start")
        case .optimizeStops: return L("Reihenfolge optimieren")
        case .openTraffic: return L("Verkehrslage zeigen")
        }
    }

    /** Vorschlag für den Siri-Satz (lässt sich beim Hinzufügen ändern). */
    var phrase: String {
        switch self {
        case .home: return L("Mit LumoGo nach Hause")
        case .favorite: return L("Mit LumoGo zu Favorit")
        case .fuel: return L("Tankstellen in der Nähe mit LumoGo")
        case .search: return L("Suche mit LumoGo")
        case .status: return L("Wann komme ich mit LumoGo an")
        case .car: return L("Wo ist mein Auto mit LumoGo")
        case .stop: return L("Beende die Navigation mit LumoGo")
        case .next: return L("Wie geht es weiter mit LumoGo")
        case .marker: return L("Markiere mit LumoGo Blitzer")
        case .walkToCar: return L("Mit LumoGo zum Auto")
        case .toggleVoice: return L("LumoGo Ansagen umschalten")
        case .alongRoute: return L("Auf der Route suchen mit LumoGo")
        case .traffic: return L("Wie ist der Verkehr mit LumoGo")
        case .avoidJam: return L("LumoGo Stau umfahren")
        case .returnToStart: return L("LumoGo zurück zum Start")
        case .optimizeStops: return L("LumoGo Reihenfolge optimieren")
        case .openTraffic: return L("Verkehrslage mit LumoGo")
        }
    }

    var symbol: String {
        switch self {
        case .home: return "house.fill"
        case .favorite: return "star.fill"
        case .fuel: return "fuelpump.fill"
        case .search: return "magnifyingglass"
        case .status: return "clock.fill"
        case .car: return "car.fill"
        case .stop: return "xmark.circle.fill"
        case .next: return "arrow.turn.up.right"
        case .marker: return "mappin.and.ellipse"
        case .walkToCar: return "figure.walk"
        case .toggleVoice: return "speaker.wave.2.fill"
        case .alongRoute: return "magnifyingglass.circle.fill"
        case .traffic, .openTraffic: return "car.2.fill"
        case .avoidJam: return "arrow.triangle.turn.up.right.diamond.fill"
        case .returnToStart: return "arrow.uturn.backward.circle.fill"
        case .optimizeStops: return "wand.and.stars"
        }
    }

    /** Aktivität für Siri; [favorite] nur bei `.favorite`, [markerKind] bei `.marker`. */
    func activity(favorite: Favorite? = nil, markerKind: MarkerKind = .speedCamera) -> NSUserActivity {
        let activity = NSUserActivity(activityType: activityType)
        activity.isEligibleForSearch = true
        activity.isEligibleForPrediction = true
        activity.persistentIdentifier = activityType + (favorite.map { "." + $0.id } ?? "")
        switch self {
        case .favorite:
            if let favorite {
                activity.title = L("Zu %@ navigieren", "\(favorite.name)")
                activity.suggestedInvocationPhrase = L("Mit LumoGo zu %@", "\(favorite.name)")
                activity.userInfo = ["id": favorite.id]
            } else {
                activity.title = title
                activity.suggestedInvocationPhrase = phrase
            }
        case .marker:
            activity.title = L("%@ markieren", "\(markerKind.label)")
            activity.suggestedInvocationPhrase = L("Markiere mit LumoGo %@", "\(markerKind.label)")
            activity.userInfo = ["kind": markerKind.rawValue]
        default:
            activity.title = title
            activity.suggestedInvocationPhrase = phrase
        }
        return activity
    }

    /** Aktivität ausführen (AppDelegate → `continue userActivity`). */
    static func perform(_ activity: NSUserActivity, model: AppModel) -> Bool {
        guard activity.activityType.hasPrefix(typePrefix),
              let shortcut = SiriShortcut(rawValue: String(activity.activityType.dropFirst(typePrefix.count))) else { return false }
        switch shortcut {
        case .home: model.handle(.home)
        case .favorite:
            if let id = activity.userInfo?["id"] as? String {
                model.handle(.favorite(id: id))
            } else {
                model.handle(.favorites)
            }
        case .fuel: model.handle(.nearbyFuel)
        case .search: model.handle(.search)
        case .status: model.speakAnswer(model.navigationStatusSentence() ?? L("Gerade läuft keine Navigation."))
        case .car: model.speakAnswer(ParkingStore.spokenLocation(from: model.currentPosition))
        case .stop:
            let stopped = model.stopNavigationBySiri()
            model.speakAnswer(stopped ? L("Navigation beendet.") : L("Gerade läuft keine Navigation."))
        case .next: model.speakAnswer(model.nextInstructionSentence() ?? L("Gerade läuft keine Navigation."))
        case .marker:
            let kind = (activity.userInfo?["kind"] as? String).flatMap(MarkerKind.init(rawValue:)) ?? .speedCamera
            _ = model.addMarker(kind)
        case .walkToCar: model.handle(.walkToCar)
        case .toggleVoice:
            model.settings.voiceEnabled.toggle()
            model.showToast(model.settings.voiceEnabled ? L("Ansagen sind wieder an.") : L("Ansagen sind aus."))
        case .alongRoute: model.openAlongRoute()
        case .traffic: model.speakAnswer(model.trafficSummarySentence())
        case .avoidJam:
            // Übernehmen/Suchen sagt die App selbst an — dann nur anzeigen, sonst doppelt gesprochen.
            let speaksItself = model.navigationActive && model.routeTraffic != nil
            let text = model.avoidJamBySiri()
            if speaksItself { model.showToast(text) } else { model.speakAnswer(text) }
        case .returnToStart: _ = model.startReturnTrip()
        case .optimizeStops: model.optimizeWaypointOrder()
        case .openTraffic: model.openTraffic()
        }
        return true
    }

    /** Für die Vorschläge von Siri: die üblichen Aktionen einmal „anbieten“. */
    static func donateDefaults() {
        let activities = [SiriShortcut.home, .fuel, .search, .status, .car, .stop, .next, .walkToCar].map { $0.activity() }
        // Nur ein paar Sekunden behalten — die Spende zählt, sobald `becomeCurrent` lief.
        donationHolder = activities
        for activity in activities { activity.becomeCurrent() }
    }

    private static var donationHolder: [NSUserActivity] = []
}

/** Öffnet den Systemdialog „Zu Siri hinzufügen“ für eine Aktivität. */
final class SiriShortcutPresenter: NSObject, INUIAddVoiceShortcutViewControllerDelegate {
    static let shared = SiriShortcutPresenter()

    func present(_ activity: NSUserActivity, from controller: UIViewController) {
        let shortcut = INShortcut(userActivity: activity)
        let add = INUIAddVoiceShortcutViewController(shortcut: shortcut)
        add.delegate = self
        controller.present(add, animated: true)
    }

    func addVoiceShortcutViewController(_ controller: INUIAddVoiceShortcutViewController,
                                        didFinishWith voiceShortcut: INVoiceShortcut?, error: Error?) {
        controller.dismiss(animated: true)
    }

    func addVoiceShortcutViewControllerDidCancel(_ controller: INUIAddVoiceShortcutViewController) {
        controller.dismiss(animated: true)
    }
}
