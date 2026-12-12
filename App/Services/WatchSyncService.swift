import Foundation
import SwiftData
import WatchConnectivity
import SecondBrainCore

/// Keeps the Apple Watch app up to date with today's top three and the Planner's time blocks, and
/// handles what the watch sends: marking a task done or moving it to the next shift (confirmed on
/// the watch), quick notes and quick Inbox tasks (saved exactly as written), and check-in taps.
/// Keys must match `WatchStore` in the watch app.
@MainActor
final class WatchSyncService: NSObject, WCSessionDelegate {
    static let shared = WatchSyncService()

    private var pending: Task<Void, Never>?

    func activate() {
        guard WCSession.isSupported(), !PersistenceController.isUITesting else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Debounced push after data changes.
    func requestPush() {
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            guard !Task.isCancelled else { return }
            push()
        }
    }

    func push() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
        try? session.updateApplicationContext(Self.payload(in: PersistenceController.shared.mainContext))
    }

    static func payload(in context: ModelContext, now: Date = Date()) -> [String: Any] {
        let tasks = TaskActions.allTasks(in: context).map(\.snapshot)
        let top = Huddle.topThree(tasks: tasks, now: now, calendar: .current)
        let state = ShiftActivityController.state(in: context, now: now)
        let window = AppSettings.shiftWindow(on: now)
        let label = AppSettings.shiftSchedule.shift(on: now, calendar: .current).map { "Shift \($0.shortLabel)" } ?? ""
        // The Planner's blocks from an hour ago to a day ahead; the watch picks the current one itself.
        let planner = PlannerToday.blocks(around: now)
            .filter { $0.end > now.addingTimeInterval(-3600) && $0.start < now.addingTimeInterval(24 * 3600) }
            .prefix(24)
            .map { block -> [String: Any] in
                ["team": block.team, "title": block.title, "start": block.start.timeIntervalSince1970,
                 "end": block.end.timeIntervalSince1970, "lines": Array(block.lines.prefix(12))]
            }
        // Today's teams to check in on: each person's pieces and where they stand (less anything
        // someone took over after a person left early, like the check-in on the phone).
        let checkIn = PlannerDay.needingCloseOut(on: now).map { item -> [String: Any] in
            ["team": item.team.id, "teamName": item.team.name, "day": item.plan.day,
             "people": item.plan.peopleToTrack.map { person -> [String: Any] in
                 ["id": person.id.uuidString, "name": PlannerNow.shortName(person.name),
                  "pieces": item.plan.trackedPieces(for: person).map { ["text": $0, "status": person.status(of: $0).rawValue] }]
             }]
        }
        return [
            "checkin": checkIn,
            "planner": Array(planner),
            "updated": now.timeIntervalSince1970,
            "shift": label,
            "end": window?.end.timeIntervalSince1970 ?? 0,
            "done": state.done,
            "total": state.total,
            "items": top.map { ["id": $0.id.uuidString, "title": $0.title, "safety": $0.category == .safety] as [String: Any] },
            "shiftStart": ShiftStartStore.watchPayload(in: context, now: now)   // start-of-shift steps (WatchShiftStart)
        ]
    }

    private func handle(action: String?, id: String?, text: String?, info: [String: Any] = [:]) {
        let context = PersistenceController.shared.mainContext
        switch action {
        case "piece":
            // A check-in from the watch: one piece of someone's assignment marked done, behind or neither.
            guard let team = info["team"] as? String, let day = info["day"] as? String,
                  let personID = (info["person"] as? String).flatMap(UUID.init(uuidString:)),
                  let piece = info["piece"] as? String,
                  let status = (info["status"] as? String).flatMap(PieceStatus.init(rawValue:)) else { break }
            var plan = TeamPlanStore.plan(day: day, team: PlanTeam(rawValue: team))
            guard let index = plan.people.firstIndex(where: { $0.id == personID }),
                  RosterEntry.contains(piece, in: plan.people[index].assignment), !plan.isClosedOut else { break }
            plan.people[index].setStatus(status, for: piece)
            plan.checkedInAt = Date()
            TeamPlanStore.save(plan)
            PlannerSync.plansChanged()
            return
        case "complete":
            if let id, let uuid = UUID(uuidString: id),
               let task = TaskActions.allTasks(in: context).first(where: { $0.id == uuid }), task.status.isOpen {
                _ = TaskActions.complete(task, in: context)
            }
        case "note":
            if let text { QuickNoteSaver.save(text, in: context) }
        case "inbox":
            // A quick task from the wrist: saved to the Inbox exactly as said, with no date or person.
            if let text { CaptureSaver.saveToInbox(text, in: context) }
        case "nextShift":
            // Confirmed on the watch: the task moves to your next shift, like the widget's arrow.
            if let id, let uuid = UUID(uuidString: id), let task = TaskActions.task(with: uuid, in: context), task.isOpen {
                if task.category != .safety {
                    TaskActions.carryForward([task], to: AppSettings.nextShiftDay(), in: context, from: "Apple Watch")
                }
            }
        case "shiftStep":
            // A start-of-shift step ticked on the watch, for the shift it was showing (ignored once that shift is over).
            if let id, let day = info["day"] as? String, let status = info["status"] as? String {
                ShiftStartStore.set(id, done: status == "done", day: day)
            }
        default:
            break
        }
        push()
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in self.push() }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()   // switching to another paired watch
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in self.push() }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        let action = userInfo["action"] as? String
        let id = userInfo["id"] as? String
        let text = userInfo["text"] as? String
        // Only plain values cross over, so the dictionary is rebuilt as strings for the main actor.
        var info: [String: String] = [:]
        for key in ["team", "day", "person", "piece", "status"] { if let value = userInfo[key] as? String { info[key] = value } }
        Task { @MainActor in self.handle(action: action, id: id, text: text, info: info) }
    }
}
