import Foundation

/// Events waiting to be sent, in the order they happened. Kept in a file, so what happened
/// before a crash, or while offline, is still sent.
final class EventQueue: Sendable {
    static let capacity = 2000

    struct Entry: Codable, Equatable, Sendable {
        var id: Int
        var event: Event
    }

    private struct State: Sendable {
        var entries: [Entry] = []
        var nextId = 0
        var isWriting = false
    }

    private let state = Locked(State())
    private let file: URL?
    private let disk = DispatchQueue(label: "app.heyolak.sdk.events", qos: .utility)

    init(file: URL?) {
        self.file = file
        guard let file, let data = try? Data(contentsOf: file),
              let saved = try? JSONDecoder().decode([Entry].self, from: data) else { return }
        state.withLock { state in
            state.entries = saved
            state.nextId = (saved.last?.id ?? -1) + 1
        }
    }

    var count: Int { state.withLock { $0.entries.count } }

    func append(_ event: Event) {
        state.withLock { state in
            state.entries.append(Entry(id: state.nextId, event: event))
            state.nextId += 1
            if state.entries.count > Self.capacity { state.entries.removeFirst(state.entries.count - Self.capacity) }
        }
        write()
    }

    /// The oldest events that fit in one batch, ready to send. Events too old for the server
    /// are dropped.
    func nextBatch(at now: Date) -> [Entry] {
        let today = Day.text(now)
        let oldest = Day.text(now, daysBack: EventRules.maxAgeDays)
        return state.withLock { state in
            state.entries.removeAll { ($0.event.day ?? today) < oldest }
            var counters = Set<String>()
            var batch: [Entry] = []
            for var entry in state.entries.prefix(EventRules.maxEvents) {
                counters.insert(entry.event.counter)
                if counters.count > EventRules.maxCounters { break }
                // Today is left out: the server uses its own, whatever the device's clock says.
                if let day = entry.event.day, day >= today { entry.event.day = nil }
                batch.append(entry)
            }
            return batch
        }
    }

    func remove(through id: Int) {
        state.withLock { $0.entries.removeAll { $0.id <= id } }
        write()
    }

    func removeAll() {
        state.withLock { $0.entries = [] }
        write()
    }

    /// Writes soon, off the caller's thread; many changes at once make one write.
    private func write() {
        guard let file else { return }
        let isScheduled = state.withLock { state in
            defer { state.isWriting = true }
            return state.isWriting
        }
        guard !isScheduled else { return }
        disk.async { [state] in
            let entries = state.withLock { state in
                state.isWriting = false
                return state.entries
            }
            do {
                try JSONEncoder().encode(entries).write(to: file, options: .atomic)
            } catch {
                Log.info("Events could not be saved: \(error.localizedDescription)")
            }
        }
    }

    /// Returns when everything so far is on disk.
    func waitForWrites() { disk.sync {} }

    /// Caches is the one folder that exists on every Apple platform, Apple TV too.
    static func file(named name: String) -> URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("app.heyolak.sdk.\(name).events.json")
    }
}
