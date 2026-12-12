import AppIntents
import Foundation
import SecondBrainCore

// Siri and Shortcuts for the Planner: what's going on, who's on a task, giving someone a task,
// and opening a check-in, the close-out or Plan the day. Answers come from today's plans on this
// iPhone; changes ask you to confirm first.

/// Today's plans for your teams, in the Planner's order.
enum PlannerIntentData {
    static func today(now: Date = Date()) -> [(name: String, plan: TeamDayPlan)] {
        PlannerDay.plans(on: now).map { (name: $0.team.name, plan: $0.plan) }
    }

    static func minuteNow(_ now: Date = Date()) -> Int {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: now)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    /// Pieces of today's assignments and your key tasks, for Siri to suggest.
    static func taskNames() -> [String] {
        var names: [String] = []
        for team in today() {
            for person in team.plan.working {
                for part in RosterEntry.parts(of: person.assignment) where !names.contains(where: { $0.lowercased() == part.lowercased() }) {
                    names.append(part)
                }
            }
        }
        for list in JobKeyTasksStore.all() {
            for task in list.tasks where !names.contains(where: { $0.lowercased() == task.lowercased() }) {
                names.append(task)
            }
        }
        return names
    }
}

/// A task or area, like Zone or Dairy.
struct PlannerTaskEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Task or area"
    static var defaultQuery = PlannerTaskQuery()

    let id: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(id)") }
}

struct PlannerTaskQuery: EntityStringQuery {
    func entities(for identifiers: [String]) async throws -> [PlannerTaskEntity] {
        identifiers.map { PlannerTaskEntity(id: $0) }
    }

    func entities(matching string: String) async throws -> [PlannerTaskEntity] {
        let wanted = string.trimmingCharacters(in: .whitespacesAndNewlines)
        let known = PlannerIntentData.taskNames().filter { $0.lowercased().contains(wanted.lowercased()) }
        return (known.isEmpty && !wanted.isEmpty ? [wanted] : known).map { PlannerTaskEntity(id: $0) }
    }

    func suggestedEntities() async throws -> [PlannerTaskEntity] {
        PlannerIntentData.taskNames().map { PlannerTaskEntity(id: $0) }
    }
}

/// Someone working today, on one of your teams.
struct PlannerPersonEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Person working today"
    static var defaultQuery = PlannerPersonQuery()

    /// "teamID|personID"
    let id: String
    let name: String
    let team: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)", subtitle: "\(team)") }
}

struct PlannerPersonQuery: EntityStringQuery {
    /// Working today and still there (someone marked as left early isn't offered).
    private func all() -> [PlannerPersonEntity] {
        PlannerDay.plans(on: Date()).flatMap { item in
            item.plan.stillHere().map { PlannerPersonEntity(id: "\(item.team.id)|\($0.id.uuidString)", name: $0.name, team: item.team.name) }
        }
    }

    func entities(for identifiers: [String]) async throws -> [PlannerPersonEntity] {
        let everyone = all()
        return identifiers.compactMap { id in everyone.first { $0.id == id } }
    }

    func entities(matching string: String) async throws -> [PlannerPersonEntity] {
        let teams = PlannerDay.plans(on: Date())
        return PlannerVoice.people(named: string, in: teams.map { (name: $0.team.name, plan: $0.plan) }).map { match in
            let team = teams[match.team]
            return PlannerPersonEntity(id: "\(team.team.id)|\(match.person.id.uuidString)", name: match.person.name, team: team.team.name)
        }
    }

    func suggestedEntities() async throws -> [PlannerPersonEntity] { all() }
}

/// "What's going on in Coach Spark?" — the Planner's block now (or next) and who's on what.
struct PlannerNowIntent: AppIntent {
    static var title: LocalizedStringResource = "What's Going On Now"
    static var description = IntentDescription("Tells you the Planner's time block going on now and who's on what.")

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        .result(dialog: IntentDialog(stringLiteral: PlannerVoice.now(PlannerToday.blocks(), at: Date())))
    }
}

/// "Who's on Zone in Coach Spark?"
struct WhoIsOnIntent: AppIntent {
    static var title: LocalizedStringResource = "Who's On a Task"
    static var description = IntentDescription("Tells you who's on a task or area today, from the Planner.")

    @Parameter(title: "Task or area", requestValueDialog: IntentDialog("Which task or area?"))
    var task: PlannerTaskEntity

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let answer = PlannerVoice.whoIsOn(task.id, teams: PlannerIntentData.today(), at: PlannerIntentData.minuteNow())
        return .result(dialog: IntentDialog(stringLiteral: answer))
    }
}

/// "Give a task in Coach Spark" — adds a piece to someone's assignment today, after you confirm.
struct GiveTaskIntent: AppIntent {
    static var title: LocalizedStringResource = "Give Someone a Task"
    static var description = IntentDescription("Adds a task to someone's assignment for today in the Planner. Asks you to confirm first.")

    @Parameter(title: "Person", requestValueDialog: IntentDialog("Who should get it?"))
    var person: PlannerPersonEntity

    @Parameter(title: "Task", requestValueDialog: IntentDialog("What should they do?"))
    var task: PlannerTaskEntity

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let parts = person.id.split(separator: "|").map(String.init)
        guard parts.count == 2, let personID = UUID(uuidString: parts[1]) else {
            return .result(dialog: "I couldn't find them in today's plan.")
        }
        let key = TeamDayPlan.dayKey(Date(), calendar: .current)
        var plan = TeamPlanStore.plan(day: key, team: PlanTeam(rawValue: parts[0]))
        guard let index = plan.people.firstIndex(where: { $0.id == personID }) else {
            return .result(dialog: IntentDialog(stringLiteral: "\(person.name) isn't on today's plan anymore."))
        }
        if RosterEntry.contains(task.id, in: plan.people[index].assignment) {
            return .result(dialog: IntentDialog(stringLiteral: "\(person.name) already has \(task.id)."))
        }
        try await requestConfirmation(result: .result(dialog: IntentDialog(stringLiteral: "Add \(task.id) to \(person.name)'s assignment?")))
        plan.people[index].assignment = RosterEntry.adding(task.id, to: plan.people[index].assignment)
        TeamPlanStore.save(plan)
        PlannerSync.plansChanged()
        return .result(dialog: IntentDialog(stringLiteral: "Added \(task.id) to \(person.name)'s assignment."))
    }
}

/// "Who can run a job" — from the Planner's Who can run what, and who of them is working today.
/// In the Shortcuts app (the built-in phrases are full).
struct WhoCanRunIntent: AppIntent {
    static var title: LocalizedStringResource = "Who Can Run a Job"
    static var description = IntentDescription("Tells you who's marked as able to run a job under the Planner's Who can run what, and who of them is working today.")

    @Parameter(title: "Job", requestValueDialog: IntentDialog("Which job?"))
    var job: String

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let answer = PlannerVoice.whoCanRun(job, skills: CrossTrainingStore.load(), teams: PlannerIntentData.today())
        return .result(dialog: IntentDialog(stringLiteral: answer))
    }
}

/// "Check in on the team in Coach Spark" — opens the check-in.
struct CheckInIntent: AppIntent {
    static var title: LocalizedStringResource = "Check In on the Team"
    static var description = IntentDescription("Opens the Planner's mid-shift check-in: mark what's done and what's behind.")
    static var openAppWhenRun: Bool = true

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        RouteRequest.post(DeepLink.teamPlanner(PlannerAction.checkIn.rawValue))
        return .result()
    }
}

/// "Close out the day in Coach Spark."
struct CloseOutIntent: AppIntent {
    static var title: LocalizedStringResource = "Close Out the Day"
    static var description = IntentDescription("Opens the Planner's close-out: tap what each person finished.")
    static var openAppWhenRun: Bool = true

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        RouteRequest.post(DeepLink.teamPlanner(PlannerAction.closeOut.rawValue))
        return .result()
    }
}

/// "Plan the day in Coach Spark."
struct PlanTheDayIntent: AppIntent {
    static var title: LocalizedStringResource = "Plan the Day"
    static var description = IntentDescription("Opens Plan the day: suggested assignments for everyone working without one.")
    static var openAppWhenRun: Bool = true

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        RouteRequest.post(DeepLink.teamPlanner(PlannerAction.planDay.rawValue))
        return .result()
    }
}
