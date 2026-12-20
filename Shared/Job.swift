import Foundation

/**
 * Ersatz für Swift Concurrency (`Task`, `async/await`, `TaskGroup` gibt es erst ab iOS 13).
 *
 * Eine [Job] ist eine abbrechbare Hintergrund-Arbeit auf einem eigenen Thread. Netzwerk & Co.
 * laufen darin BLOCKIEREND (siehe `HTTP`), Abbrechen bricht laufende Anfragen sofort ab
 * (über [onCancel]). Zustand der Oberfläche wird nur über [onMain] verändert.
 *
 * Regel: Der Main-Thread wartet nie auf eine Job — sonst könnte [onMain] hängen.
 */
struct CancellationError: Error {}

struct TimeoutError: Error {}

final class Job {
    private let lock = NSLock()
    private var cancelled = false
    private var handlers: [Int: () -> Void] = [:]
    private var nextHandler = 0

    private static let threadKey = "lumogo.job.current"
    static let queue = DispatchQueue(label: "lumogo.jobs", qos: .userInitiated, attributes: .concurrent)

    /** Die Job des aktuellen Threads (nil auf dem Main-Thread). */
    static var current: Job? {
        Thread.current.threadDictionary[threadKey] as? Job
    }

    /** Wie `Task.isCancelled`. */
    static var isCancelled: Bool { current?.isCancelled ?? false }

    /** Wie `try Task.checkCancellation()`. */
    static func checkCancellation() throws {
        if isCancelled { throw CancellationError() }
    }

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    func cancel() {
        lock.lock()
        guard !cancelled else {
            lock.unlock()
            return
        }
        cancelled = true
        let toRun = Array(handlers.values)
        handlers = [:]
        lock.unlock()
        toRun.forEach { $0() }
    }

    /** Wird beim Abbrechen gerufen (sofort, falls schon abgebrochen). Rückgabe: Kennung für [removeHandler]. */
    @discardableResult
    func onCancel(_ handler: @escaping () -> Void) -> Int {
        lock.lock()
        if cancelled {
            lock.unlock()
            handler()
            return -1
        }
        nextHandler += 1
        let id = nextHandler
        handlers[id] = handler
        lock.unlock()
        return id
    }

    func removeHandler(_ id: Int) {
        lock.lock()
        handlers[id] = nil
        lock.unlock()
    }

    /** Führt [body] mit dieser Job als „aktueller“ auf dem jetzigen Thread aus. */
    func execute<T>(_ body: () throws -> T) rethrows -> T {
        let dictionary = Thread.current.threadDictionary
        let previous = dictionary[Job.threadKey]
        dictionary[Job.threadKey] = self
        defer { dictionary[Job.threadKey] = previous }
        return try body()
    }

    /** Wie `Task { … }`: Arbeit im Hintergrund; Fehler (auch Abbruch) werden geschluckt. */
    @discardableResult
    static func run(_ work: @escaping () throws -> Void) -> Job {
        let job = Job()
        queue.async {
            job.execute { try? work() }
        }
        return job
    }

    /** Wie [run], aber mit niedrigerer Priorität (lange Rechenarbeit, die Bedienung und Karte nicht bremsen soll). */
    @discardableResult
    static func run(qos: DispatchQoS.QoSClass, _ work: @escaping () throws -> Void) -> Job {
        let job = Job()
        DispatchQueue.global(qos: qos).async {
            job.execute { try? work() }
        }
        return job
    }

    /** Kind-Job: wird mit der aktuellen Job abgebrochen (wie `async let`/TaskGroup). */
    static func child() -> Job {
        let job = Job()
        if let parent = current {
            let id = parent.onCancel { [weak job] in job?.cancel() }
            _ = id
        }
        return job
    }

    /** Wie `try await Task.sleep(nanoseconds:)` — wacht beim Abbrechen sofort auf und wirft. */
    static func sleep(nanoseconds: UInt64) throws {
        try sleep(seconds: Double(nanoseconds) / 1_000_000_000)
    }

    static func sleep(seconds: Double) throws {
        try checkCancellation()
        let semaphore = DispatchSemaphore(value: 0)
        let id = current?.onCancel { semaphore.signal() }
        _ = semaphore.wait(timeout: .now() + seconds)
        if let id { current?.removeHandler(id) }
        try checkCancellation()
    }

    /**
     * Wie ein `withThrowingTaskGroup` mit Zeitlimit: [work] läuft als Kind-Job; dauert es länger
     * als [seconds], wird es abgebrochen und `TimeoutError` geworfen.
     */
    static func withTimeout<T>(seconds: Double, _ work: @escaping () throws -> T) throws -> T {
        try checkCancellation()
        let child = Job.child()
        let semaphore = DispatchSemaphore(value: 0)
        var result: Result<T, Error>?
        let resultLock = NSLock()
        queue.async {
            let value = child.execute { Result { try work() } }
            resultLock.lock()
            result = value
            resultLock.unlock()
            semaphore.signal()
        }
        let parentId = current?.onCancel { semaphore.signal() }
        let finished = semaphore.wait(timeout: .now() + seconds) == .success
        if let parentId { current?.removeHandler(parentId) }
        try checkCancellation()
        resultLock.lock()
        let value = result
        resultLock.unlock()
        guard finished, let value else {
            child.cancel()
            throw TimeoutError()
        }
        return try value.get()
    }

    /** Wie `async let a = …; async let b = …`: beide parallel, wartet auf beide. */
    static func both<A, B>(_ first: @escaping () -> A, _ second: @escaping () -> B) -> (A, B) {
        let results = concurrentMap([0, 1], maxParallel: 2) { index -> Any in
            index == 0 ? first() as Any : second() as Any
        }
        // swiftlint:disable:next force_cast
        return (results[0] as! A, results[1] as! B)
    }

    /**
     * Wie eine TaskGroup mit begrenzter Parallelität: [transform] für jedes Element, höchstens
     * [maxParallel] gleichzeitig; Ergebnis in der Reihenfolge der Eingabe.
     */
    static func concurrentMap<T, R>(_ items: [T], maxParallel: Int, _ transform: @escaping (T) -> R) -> [R] {
        guard !items.isEmpty else { return [] }
        let parentJob = current
        var results = [R?](repeating: nil, count: items.count)
        let resultLock = NSLock()
        let group = DispatchGroup()
        let slots = DispatchSemaphore(value: max(1, maxParallel))
        for (index, item) in items.enumerated() {
            slots.wait()
            group.enter()
            let child = Job()
            if let parentJob { parentJob.onCancel { [weak child] in child?.cancel() } }
            queue.async {
                let value = child.execute { transform(item) }
                resultLock.lock()
                results[index] = value
                resultLock.unlock()
                slots.signal()
                group.leave()
            }
        }
        group.wait()
        return results.map { $0! }
    }

    /** Wie `concurrentMap`, aber die Arbeit darf werfen; der erste Fehler bricht alle anderen ab. */
    static func concurrentMapThrowing<T, R>(_ items: [T], maxParallel: Int, _ transform: @escaping (T) throws -> R) throws -> [R] {
        guard !items.isEmpty else { return [] }
        let parentJob = current
        let groupJob = Job()
        if let parentJob { parentJob.onCancel { [weak groupJob] in groupJob?.cancel() } }
        var results = [R?](repeating: nil, count: items.count)
        var firstError: Error?
        let resultLock = NSLock()
        let group = DispatchGroup()
        let slots = DispatchSemaphore(value: max(1, maxParallel))
        for (index, item) in items.enumerated() {
            slots.wait()
            resultLock.lock()
            let failed = firstError != nil
            resultLock.unlock()
            if failed || groupJob.isCancelled {
                slots.signal()
                break
            }
            group.enter()
            let child = Job()
            groupJob.onCancel { [weak child] in child?.cancel() }
            queue.async {
                let value = child.execute { Result { try transform(item) } }
                resultLock.lock()
                switch value {
                case .success(let r): results[index] = r
                case .failure(let error): if firstError == nil { firstError = error }
                }
                resultLock.unlock()
                if case .failure = value { groupJob.cancel() }
                slots.signal()
                group.leave()
            }
        }
        group.wait()
        try checkCancellation()
        if let firstError { throw firstError }
        if groupJob.isCancelled { throw CancellationError() }
        return results.map { $0! }
    }
}

/**
 * Ergebnis einer Hintergrund-Arbeit, auf das man später (blockierend) warten kann — Ersatz für
 * `let task = Task { … }; await task.value`. Wird NICHT automatisch mit der aufrufenden Job abgebrochen.
 */
final class Future<T> {
    let job = Job()
    private let condition = NSCondition()
    private var result: T?

    init(_ work: @escaping () -> T) {
        let job = self.job
        Job.queue.async { [self] in
            let value = job.execute { work() }
            condition.lock()
            result = value
            condition.broadcast()
            condition.unlock()
        }
    }

    /** Wartet auf das Ergebnis. */
    var value: T {
        condition.lock()
        defer { condition.unlock() }
        while result == nil { condition.wait() }
        return result!
    }

    /** Wartet höchstens [seconds]; nil = noch nicht fertig. */
    func value(timeout seconds: Double) -> T? {
        let deadline = Date().addingTimeInterval(max(seconds, 0))
        condition.lock()
        defer { condition.unlock() }
        while result == nil {
            if !condition.wait(until: deadline) { break }
        }
        return result
    }

    func cancel() { job.cancel() }
}

/**
 * Ersatz für `withThrowingTaskGroup`: Aufgaben laufen parallel, [next] liefert Ergebnisse in der
 * Reihenfolge ihres Fertigwerdens (wirft den Fehler einer Aufgabe). Wird mit der aufrufenden Job
 * abgebrochen.
 */
final class JobGroup<T> {
    private let condition = NSCondition()
    private var completed: [Result<T, Error>] = []
    /** Hinzugefügt, aber noch nicht über [next] abgeholt. */
    private var pending = 0
    /** Noch laufend. */
    private var unfinished = 0
    private let groupJob = Job.child()

    func addTask(_ work: @escaping () throws -> T) {
        condition.lock()
        pending += 1
        unfinished += 1
        condition.unlock()
        let child = Job()
        groupJob.onCancel { [weak child] in child?.cancel() }
        Job.queue.async { [self] in
            let result = child.execute { Result { try work() } }
            condition.lock()
            completed.append(result)
            unfinished -= 1
            condition.broadcast()
            condition.unlock()
        }
    }

    /** Nächstes fertiges Ergebnis; nil = keine Aufgaben mehr. */
    func next() throws -> T? {
        condition.lock()
        while completed.isEmpty && pending > 0 { condition.wait() }
        guard !completed.isEmpty else {
            condition.unlock()
            return nil
        }
        let result = completed.removeFirst()
        pending -= 1
        condition.unlock()
        return try result.get()
    }

    func cancelAll() { groupJob.cancel() }

    fileprivate func waitForAll() {
        condition.lock()
        while unfinished > 0 { condition.wait() }
        condition.unlock()
    }
}

/** Wie `withThrowingTaskGroup(of:)`: am Ende (auch bei Fehlern) wird alles Übrige abgebrochen und abgewartet. */
func withJobGroup<T, R>(of type: T.Type, _ body: (JobGroup<T>) throws -> R) throws -> R {
    let group = JobGroup<T>()
    do {
        let result = try body(group)
        group.waitForAll()
        return result
    } catch {
        group.cancelAll()
        group.waitForAll()
        throw error
    }
}

/** Führt [body] auf dem Main-Thread aus und wartet darauf (Ersatz für `await MainActor.run`). */
/// Die aufrufende Job gilt im Block weiter (`Job.isCancelled` prüft sie) — so ist ein Abbruch vom
/// Main-Thread aus hier drin zuverlässig erkennbar.
@discardableResult
func onMain<T>(_ body: () throws -> T) rethrows -> T {
    if Thread.isMainThread { return try body() }
    let job = Job.current
    return try DispatchQueue.main.sync {
        if let job { return try job.execute(body) }
        return try body()
    }
}

/** Blockierend auf ein Ergebnis einer Callback-API warten (nur im Hintergrund benutzen). */
func awaitCallback<T>(_ start: (@escaping (T) -> Void) -> Void) -> T {
    let semaphore = DispatchSemaphore(value: 0)
    var value: T?
    let lock = NSLock()
    start { result in
        lock.lock()
        value = result
        lock.unlock()
        semaphore.signal()
    }
    semaphore.wait()
    lock.lock()
    defer { lock.unlock() }
    return value!
}
