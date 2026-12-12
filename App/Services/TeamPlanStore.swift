import Foundation
import SwiftData
import WidgetKit
import SecondBrainCore

/// After the Planner changes: the Lock Screen widget, the Watch and the close-out reminder catch up.
enum PlannerSync {
    @MainActor
    static func plansChanged() {
        WidgetCenter.shared.reloadTimelines(ofKind: "SecondBrainPlannerNow")
        WidgetCenter.shared.reloadTimelines(ofKind: "SecondBrainShiftStart")   // "Plan who's on what" ticks there too
        WatchSyncService.shared.requestPush()
        NotificationService.shared.requestResync()
        SecondBrainShortcuts.updateAppShortcutParameters()   // Siri learns today's names and tasks
    }
}

/// Adds imported people to the Associates list: from the Planner, or a screenshot in Associates.
enum PlannerAssociates {
    /// New names are added with their job as the role and the area from their title (or `area`), and
    /// an empty role or area is filled for people already there. Nothing else about anyone changes.
    @MainActor
    @discardableResult
    static func add(_ entries: [RosterEntry], area: String? = nil, in context: ModelContext, now: Date = Date()) -> AssociateMatch.Result {
        add(people: entries.map { (name: $0.name, job: $0.jobText) }, area: area, in: context, now: now)
    }

    @MainActor
    @discardableResult
    static func add(people: [(name: String, job: String?)], area: String?, in context: ModelContext, now: Date = Date()) -> AssociateMatch.Result {
        let everyone = TaskActions.associates(in: context)
        let existing = everyone.map { AssociateMatch.Existing(id: $0.id, name: $0.name, role: $0.role, department: $0.department) }
        let result = AssociateMatch.plan(people: people, existing: existing, area: area)
        for person in everyone {
            let role = result.fillRole[person.id], department = result.fillDepartment[person.id]
            guard role != nil || department != nil else { continue }
            if let role { person.role = role }
            if let department { person.department = department }
            person.updatedAt = now
        }
        for new in result.add {
            context.insert(Associate(name: new.name, department: new.department, role: new.role))
        }
        if !result.add.isEmpty || !result.fillRole.isEmpty || !result.fillDepartment.isEmpty { TaskActions.save(context) }
        return result
    }

    /// "2 new in Associates · 3 already there", for a toast.
    static func summary(_ result: AssociateMatch.Result) -> String {
        var parts: [String] = []
        if !result.add.isEmpty { parts.append("\(result.add.count) new in Associates") }
        if result.alreadyThere > 0 { parts.append("\(result.alreadyThere) already there") }
        return parts.isEmpty ? "No one to add" : parts.joined(separator: " · ")
    }
}
