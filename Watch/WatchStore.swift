import Foundation
import Observation
import WatchConnectivity

struct WatchItem: Identifiable, Hashable {
    let id: String
    let title: String
    let safety: Bool
}

/// A team to check in on, from the iPhone: each person's pieces and where they stand.
struct WatchCheckInTeam: Identifiable, Hashable {
    struct Piece: Hashable {
        let text: String
        var status: String   // "open", "done" or "behind"
    }

    struct Person: Identifiable, Hashable {
        let id: String
        let name: String
        var pieces: [Piece]
    }

    let id: String
    let name: String
    let day: String
    var people: [Person]
}

/// A Planner time block from the iPhone: who's on what during it.
struct WatchBlock: Identifiable, Hashable {
    let team: String
    let title: String
    let start: Date
    let end: Date
    let lines: [String]
    var id: String { "\(team)|\(start.timeIntervalSince1970)|\(title)" }
}

/// Talks to the iPhone app. Keys must match `WatchSyncService` in the iPhone app.
@MainActor
@Observable
final class WatchStore: NSObject, WCSessionDelegate {
    static let shared = WatchStore()

    private(set) var items: [WatchItem] = []
    private(set) var shiftLabel = ""
    private(set) var shiftEnd: Date?
    private(set) var done = 0
    private(set) var total = 0
    private(set) var updated: Date?
    private(set) var blocks: [WatchBlock] = []
    private(set) var checkIn: [WatchCheckInTeam] = []
    /// The start-of-shift steps for the shift showing now or next (see WatchShiftStart.swift).
    private(set) var shiftStart: WatchShiftStart?

    /// Ticks or unticks a start-of-shift step you tick by hand; the iPhone saves it for that shift.
    func tickShiftStep(_ id: String) {
        guard var start = shiftStart, let i = start.steps.firstIndex(where: { $0.id == id }), start.steps[i].hand else { return }
        start.steps[i].done.toggle()
        shiftStart = start
        send(["action": "shiftStep", "id": id, "day": start.day, "status": start.steps[i].done ? "done" : "open"])
    }

    /// Tapping a piece goes open → done → behind → open; the iPhone saves it.
    func cycle(team: String, person: String, piece: String) {
        guard let t = checkIn.firstIndex(where: { $0.id == team }),
              let p = checkIn[t].people.firstIndex(where: { $0.id == person }),
              let i = checkIn[t].people[p].pieces.firstIndex(where: { $0.text == piece }) else { return }
        let next: String
        switch checkIn[t].people[p].pieces[i].status {
        case "open": next = "done"
        case "done": next = "behind"
        default: next = "open"
        }
        checkIn[t].people[p].pieces[i].status = next
        send(["action": "piece", "team": team, "day": checkIn[t].day, "person": person, "piece": piece, "status": next])
    }

    /// The blocks going on at `date`, one per team; or the next one within 12 hours.
    func planner(at date: Date) -> (blocks: [WatchBlock], isNext: Bool) {
        let now = blocks.filter { $0.start <= date && date < $0.end }
        var seen = Set<String>()
        let current = now.filter { seen.insert($0.team).inserted }
        if !current.isEmpty { return (current, false) }
        if let next = blocks.filter({ $0.start > date && $0.start.timeIntervalSince(date) < 12 * 3600 }).min(by: { $0.start < $1.start }) {
            return ([next], true)
        }
        return ([], false)
    }

    private var waiting: [[String: Any]] = []
    private static let savedKey = "lastContext"

    override init() {
        super.init()
        apply(UserDefaults.standard.dictionary(forKey: Self.savedKey) ?? [:], save: false)
    }

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Marks an item done (after the person confirmed on the watch); the iPhone completes the task.
    func complete(_ item: WatchItem) {
        items.removeAll { $0.id == item.id }
        done += 1
        send(["action": "complete", "id": item.id])
    }

    /// Sends a note to be saved in Notes on the iPhone, exactly as written.
    func addNote(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        send(["action": "note", "text": trimmed])
    }

    /// Sends a task to the Inbox on the iPhone, exactly as written: no date or person is added,
    /// so it's sorted later on the iPhone.
    func addToInbox(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        send(["action": "inbox", "text": trimmed])
    }

    /// Moves an item to your next shift (after the person confirmed on the watch); the iPhone moves it.
    func moveToNextShift(_ item: WatchItem) {
        items.removeAll { $0.id == item.id }
        send(["action": "nextShift", "id": item.id])
    }

    private func send(_ info: [String: Any]) {
        guard WCSession.isSupported() else { return }
        if WCSession.default.activationState == .activated {
            WCSession.default.transferUserInfo(info)   // queued and delivered even if the iPhone is away
        } else {
            waiting.append(info)
        }
    }

    private func apply(_ context: [String: Any], save: Bool = true) {
        guard !context.isEmpty else { return }
        if save { UserDefaults.standard.set(context, forKey: Self.savedKey) }
        shiftLabel = context["shift"] as? String ?? ""
        let end = context["end"] as? Double ?? 0
        shiftEnd = end > 0 ? Date(timeIntervalSince1970: end) : nil
        done = context["done"] as? Int ?? 0
        total = context["total"] as? Int ?? 0
        let stamp = context["updated"] as? Double ?? 0
        updated = stamp > 0 ? Date(timeIntervalSince1970: stamp) : nil
        shiftStart = WatchShiftStart(context["shiftStart"] as? [String: Any] ?? [:])
        checkIn = (context["checkin"] as? [[String: Any]] ?? []).compactMap { raw in
            guard let id = raw["team"] as? String, let name = raw["teamName"] as? String, let day = raw["day"] as? String else { return nil }
            let people = (raw["people"] as? [[String: Any]] ?? []).compactMap { person -> WatchCheckInTeam.Person? in
                guard let pid = person["id"] as? String, let pname = person["name"] as? String else { return nil }
                let pieces = (person["pieces"] as? [[String: Any]] ?? []).compactMap { piece -> WatchCheckInTeam.Piece? in
                    guard let text = piece["text"] as? String else { return nil }
                    return WatchCheckInTeam.Piece(text: text, status: piece["status"] as? String ?? "open")
                }
                return WatchCheckInTeam.Person(id: pid, name: pname, pieces: pieces)
            }
            return WatchCheckInTeam(id: id, name: name, day: day, people: people)
        }
        blocks = (context["planner"] as? [[String: Any]] ?? []).compactMap { raw in
            guard let team = raw["team"] as? String, let title = raw["title"] as? String,
                  let start = raw["start"] as? Double, let end = raw["end"] as? Double else { return nil }
            return WatchBlock(team: team, title: title, start: Date(timeIntervalSince1970: start),
                              end: Date(timeIntervalSince1970: end), lines: raw["lines"] as? [String] ?? [])
        }
        items = (context["items"] as? [[String: Any]] ?? []).compactMap { raw in
            guard let id = raw["id"] as? String, let title = raw["title"] as? String else { return nil }
            return WatchItem(id: id, title: title, safety: raw["safety"] as? Bool ?? false)
        }
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        let context = session.receivedApplicationContext
        Task { @MainActor in
            self.apply(context)
            if activationState == .activated {
                for info in self.waiting { session.transferUserInfo(info) }
                self.waiting.removeAll()
            }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        Task { @MainActor in self.apply(applicationContext) }
    }
}
