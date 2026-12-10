import Foundation
import EventKit
import UserNotifications

/** Ein Kalendertermin mit Ort (für „Ankommen um …“). */
struct CalendarTrip: Identifiable, Hashable {
    let id: String
    let title: String
    let start: Date
    let location: String
    /** Koordinaten, falls der Termin einen Kartenort hat (in Apple Kalender gewählt). */
    let point: LatLon?
}

/**
 * „Ankommen um …“: Losfahrzeit = Ankunft − Fahrzeit − Puffer, Erinnerung als lokale Mitteilung (Tippen
 * startet die Navigation, siehe [NotificationHandler]), Termine mit Ort aus dem Kalender.
 * Fahrzeiten kommen von OSRM ohne Verkehrslage — deshalb der Puffer.
 */
enum DeparturePlanner {
    static let notificationId = "lumogo.departure"
    static let category = "LUMOGO_DEPARTURE"

    /** Losfahrzeit für eine gewünschte Ankunft. */
    static func departure(arrival: Date, durationSeconds: Double, bufferMinutes: Int) -> Date {
        arrival.addingTimeInterval(-durationSeconds - Double(bufferMinutes) * 60)
    }

    /** Erinnerung zur Losfahrzeit (bzw. sofort, wenn die schon vorbei ist); false = Mitteilungen aus.
     *  Blockiert — nur im Hintergrund aufrufen. */
    static func scheduleReminder(departure: Date, arrival: Date, destination: String, point: LatLon) -> Bool {
        let center = UNUserNotificationCenter.current()
        let granted: Bool = awaitCallback { done in
            center.requestAuthorization(options: [.alert, .sound]) { granted, _ in done(granted) }
        }
        guard granted else { return false }
        center.removePendingNotificationRequests(withIdentifiers: [notificationId])
        let content = UNMutableNotificationContent()
        content.title = L("Zeit zum Losfahren")
        let time = Fmt.time(arrival)
        content.body = L("Für %@ um %@ jetzt losfahren. Tippen startet die Navigation.", "\(destination)", "\(time)")
        content.sound = .default
        content.categoryIdentifier = category
        content.userInfo = ["lat": point.latitude, "lon": point.longitude, "name": destination]
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(departure.timeIntervalSinceNow, 1), repeats: false)
        let request = UNNotificationRequest(identifier: notificationId, content: content, trigger: trigger)
        return awaitCallback { done in center.add(request) { error in done(error == nil) } }
    }

    static func cancelReminder() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [notificationId])
    }

    /** Geplante Losfahr-Erinnerung (Zeitpunkt), nil = keine. Blockiert — nur im Hintergrund aufrufen. */
    static func pendingReminder() -> Date? {
        let requests: [UNNotificationRequest] = awaitCallback { done in
            UNUserNotificationCenter.current().getPendingNotificationRequests { done($0) }
        }
        guard let request = requests.first(where: { $0.identifier == notificationId }),
              let trigger = request.trigger as? UNTimeIntervalNotificationTrigger else { return nil }
        return trigger.nextTriggerDate()
    }

    // MARK: - Kalender

    private static let store = EKEventStore()

    /** Zugriff auf den Kalender erfragen (iOS 17: „Vollzugriff“, davor klassisch). Blockiert — nur im Hintergrund. */
    static func requestCalendarAccess() -> Bool {
        if #available(iOS 17.0, *) {
            return awaitCallback { done in store.requestFullAccessToEvents { granted, _ in done(granted) } }
        }
        return awaitCallback { done in store.requestAccess(to: .event) { granted, _ in done(granted) } }
    }

    static var hasCalendarAccess: Bool {
        if #available(iOS 17.0, *) { return EKEventStore.authorizationStatus(for: .event) == .fullAccess }
        return EKEventStore.authorizationStatus(for: .event) == .authorized
    }

    /** Termine der nächsten [hours] Stunden mit Ort (ganztägige ausgenommen), früheste zuerst. */
    static func upcomingTrips(hours: Double = 48) -> [CalendarTrip] {
        guard hasCalendarAccess else { return [] }
        let now = Date()
        let predicate = store.predicateForEvents(withStart: now, end: now.addingTimeInterval(hours * 3600), calendars: nil)
        return store.events(matching: predicate)
            .filter { !$0.isAllDay && !($0.location ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .sorted { $0.startDate < $1.startDate }
            .prefix(20)
            .map { event in
                let geo = event.structuredLocation?.geoLocation?.coordinate
                return CalendarTrip(id: event.eventIdentifier ?? UUID().uuidString, title: event.title ?? L("Termin"),
                                    start: event.startDate,
                                    location: event.location?.replacingOccurrences(of: "\n", with: ", ") ?? "",
                                    point: geo.map { LatLon($0) })
            }
    }
}

/** Tippen auf die Losfahr-Mitteilung startet die Navigation; Mitteilungen erscheinen auch bei offener App. */
final class NotificationHandler: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationHandler()

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        // `.banner` gibt es erst ab iOS 14.
        completionHandler([.alert, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        if response.notification.request.content.categoryIdentifier == DeparturePlanner.category,
           let lat = info["lat"] as? Double, let lon = info["lon"] as? Double {
            let name = info["name"] as? String ?? L("Ziel")
            DispatchQueue.main.async {
                AppModel.current?.navigateNow(to: Favorite(id: "departure", name: name, point: LatLon(lat, lon), isHome: false))
            }
        }
        completionHandler()
    }
}
