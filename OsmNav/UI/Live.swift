import Foundation

/**
 * Ersatz für `@Published`/`ObservableObject` (Combine gibt es erst ab iOS 13): Jede Änderung einer
 * `@Live`-Eigenschaft meldet sich bei [Changes]; die Oberfläche zeichnet sich dann (gebündelt, einmal
 * pro Runloop-Durchgang) neu. `didSet` an der Eigenschaft funktioniert wie gewohnt.
 */
@propertyWrapper
struct Live<Value> {
    private var value: Value

    init(wrappedValue: Value) {
        value = wrappedValue
    }

    var wrappedValue: Value {
        get { value }
        set {
            value = newValue
            Changes.post()
        }
    }
}

/** Sammelt Änderungen und benachrichtigt alle Beobachter einmal pro Runloop-Durchgang. */
enum Changes {
    private final class Observer {
        weak var owner: AnyObject?
        let block: () -> Void
        init(owner: AnyObject, block: @escaping () -> Void) {
            self.owner = owner
            self.block = block
        }
    }

    private static var observers: [Observer] = []
    private static var scheduled = false

    static func post() {
        if Thread.isMainThread {
            schedule()
        } else {
            DispatchQueue.main.async { schedule() }
        }
    }

    private static func schedule() {
        guard !scheduled else { return }
        scheduled = true
        DispatchQueue.main.async {
            scheduled = false
            observers.removeAll { $0.owner == nil }
            for observer in observers where observer.owner != nil {
                observer.block()
            }
        }
    }

    /** [block] läuft nach jeder Änderung, solange [owner] lebt. */
    static func observe(_ owner: AnyObject, _ block: @escaping () -> Void) {
        observers.append(Observer(owner: owner, block: block))
    }

    static func stopObserving(_ owner: AnyObject) {
        observers.removeAll { $0.owner === owner || $0.owner == nil }
    }
}
