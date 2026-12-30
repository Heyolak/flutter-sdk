import Foundation

/// Counts what users do. Calls return at once and can come from any thread; events are kept
/// on the device and sent in batches when the app leaves the screen.
///
/// Names have 1 to 64 letters, digits, spaces or `_ - . : /`. Use fixed names (`Home`), never
/// text about the user. An event with a bad name is not counted, and the log says why.
public final class Analytics: Sendable {
    /// Long sessions (a TV left on) are sent from time to time too.
    static let flushAt = 100

    private let queue: EventQueue
    private let state: StateStore
    private let enabledByDefault: Bool
    private let sender: Sender
    private let now: @Sendable () -> Date

    init(
        queue: EventQueue, state: StateStore, session: Session, customer: Customer, enabledByDefault: Bool,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.queue = queue
        self.state = state
        self.enabledByDefault = enabledByDefault
        self.now = now
        sender = Sender(queue: queue, session: session, customer: customer, now: now)
    }

    /// Whether anything is collected. Turning it off also drops what was not sent yet.
    public var isEnabled: Bool {
        get { state.current.analyticsEnabled ?? enabledByDefault }
        set {
            state.update { $0.analyticsEnabled = newValue }
            if !newValue { queue.removeAll() }
        }
    }

    /// A screen was shown.
    public func screen(_ name: String) {
        add(Event(type: .screen, screen: name))
    }

    /// Something on a screen was tapped or, on Apple TV, selected.
    public func tap(_ name: String, on screen: String, count: Int = 1) {
        add(Event(type: .tap, screen: screen, name: name, count: count))
    }

    /// An event of your own. Send one when something fails, too: it shows why users leave.
    public func event(_ name: String, count: Int = 1) {
        add(Event(type: .event, name: name, count: count))
    }

    /// A step of a flow was reached, numbered from 1.
    public func step(_ step: String, index: Int, in funnel: String) {
        add(Event(type: .step, funnel: funnel, step: step, index: index))
    }

    /// Sends what is waiting. The SDK does this when the app leaves the screen.
    public func flush() async {
        await sender.flush()
    }

    /// Deletes this install's analytics from the server, for a user who asks.
    public func deleteData() async throws {
        queue.removeAll()
        try await sender.deleteData()
    }

    func open() { add(Event(type: .open)) }

    private func add(_ event: Event) {
        guard isEnabled else { return }
        if let problem = EventRules.problem(event) {
            Log.error("Event not counted: \(problem)")
            return
        }
        var event = event
        event.day = Day.text(now())
        queue.append(event)
        if queue.count >= Self.flushAt { Task { await sender.flushIfDue() } }
    }
}

/// Sends the queue, one batch at a time.
private actor Sender {
    private let queue: EventQueue
    private let session: Session
    private let customer: Customer
    private let now: @Sendable () -> Date
    private var sending: Task<Void, Never>?
    private var retryAfter = Date.distantPast

    init(queue: EventQueue, session: Session, customer: Customer, now: @escaping @Sendable () -> Date) {
        self.queue = queue
        self.session = session
        self.customer = customer
        self.now = now
    }

    /// Not again right after a failure: the queue stays long until one succeeds.
    func flushIfDue() async {
        if now() >= retryAfter { await flush() }
    }

    func flush() async {
        if let sending { return await sending.value }
        guard queue.count > 0 else { return }
        let task = Task {
            defer { sending = nil }
            await sendAll()
        }
        sending = task
        await task.value
    }

    func deleteData() async throws {
        await sending?.value
        try await session.send(.delete("api/v1/me/analytics"))
    }

    private func sendAll() async {
        struct Body: Encodable { var events: [Event] }
        struct Reply: Decodable { var dropped: [String] }
        // Without the link the server counts a paying user as free. Not worth losing events for.
        try? await customer.link()
        while true {
            let batch = queue.nextBatch(at: now())
            guard let last = batch.last else { return }
            do {
                let reply = try await session.send(.post("api/v1/analytics/events", Body(events: batch.map(\.event)))).data
                if let dropped = try? JSON.decode(Reply.self, from: reply).dropped, !dropped.isEmpty {
                    Log.error("This app uses more than 500 names. Not counted: \(dropped.joined(separator: ", "))")
                }
            } catch let HeyolakError.server(400, _, message) {
                // It would be refused every time, and hold up everything after it.
                Log.error("The server refused a batch of events: \(message)")
            } catch {
                Log.info("Events are kept for later: \(error.localizedDescription)")
                retryAfter = now().addingTimeInterval(60)
                return
            }
            queue.remove(through: last.id)
        }
    }
}
