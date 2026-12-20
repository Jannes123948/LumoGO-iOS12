import Foundation

/** Version und Codename (erscheinen im Kopf der Einstellungen und im Release-Titel „LumoGO v x.x.x“). */
enum AppInfo {
    static var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    }

    /** Lustiger Codename je Version — bei jedem Release einen neuen eintragen. */
    static let codename = "Wachgerüttelte Schnecke"
}
