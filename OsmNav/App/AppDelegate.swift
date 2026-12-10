import UIKit
import UserNotifications

/** Einstieg der App (iOS 12: ohne Szenen, ein Fenster). */
@UIApplicationMain
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    private var model: AppModel?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // Sprachwahl auch für die Teilen-Erweiterung ablegen.
        UserDefaults(suiteName: NavWidgetStore.appGroup)?.set(AppLanguage.selected.rawValue, forKey: AppLanguage.settingsKey)
        // Netzwerk-Einstellungen für MapLibre (User-Agent, Offline-Sperre) vor allem anderen.
        MapController.configureNetwork()
        let settings = AppSettings()
        let model = AppModel(settings: settings)
        self.model = model
        // Losfahr-Erinnerung antippen → Navigation starten.
        UNUserNotificationCenter.current().delegate = NotificationHandler.shared
        // Offline-Suchdaten (mit Adressen) im Hintergrund vorladen.
        OfflinePlacesStore.shared.warmUp()
        // Siri schlägt die üblichen Aktionen vor („Zu Siri hinzufügen“ in den Einstellungen).
        SiriShortcut.donateDefaults()

        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = MainViewController(model: model)
        window.makeKeyAndVisible()
        self.window = window

        if let url = launchOptions?[.url] as? URL {
            DispatchQueue.main.async { model.handle(url) }
        }
        return true
    }

    /** lumogo://… (Teilen-Erweiterung, Links). */
    func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        model?.handle(url)
        return true
    }

    /** Siri-Kurzbefehle und Vorschläge (NSUserActivity). */
    func application(_ application: UIApplication, continue userActivity: NSUserActivity,
                     restorationHandler: @escaping ([UIUserActivityRestoring]?) -> Void) -> Bool {
        guard let model = model else { return false }
        return SiriShortcut.perform(userActivity, model: model)
    }
}
