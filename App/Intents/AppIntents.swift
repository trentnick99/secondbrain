import AppIntents
import Foundation
import SwiftData
import SecondBrainCore

/// "Add a task to Coach Spark" — Siri asks what to add, interprets it on-device and saves it.
/// Anything ambiguous is saved to the Inbox exactly as spoken, so nothing is invented.
struct AddTaskIntent: AppIntent {
    static var title: LocalizedStringResource = "Add to Coach Spark"
    static var description = IntentDescription("Captures a task, follow-up or reminder in Coach Spark.")

    @Parameter(title: "What should I add?", requestValueDialog: IntentDialog("What should I add?"))
    var text: String

    init() {}

    init(text: String) { self.text = text }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let message = IntentCapture.capture(text)
        return .result(dialog: IntentDialog(stringLiteral: message))
    }
}

/// "Quick note in Coach Spark" — made for the Action button. Asks for a note (type or tap the mic) and
/// saves it exactly as given, without opening the app. Nothing is interpreted, so no dates or people are added.
struct QuickNoteIntent: AppIntent {
    static var title: LocalizedStringResource = "Quick Note"
    static var description = IntentDescription("Saves a note to Coach Spark without opening the app. Great for the Action button.")

    @Parameter(title: "Note", requestValueDialog: IntentDialog("What's the note?"))
    var text: String

    init() {}

    init(text: String) { self.text = text }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        .result(dialog: IntentDialog(stringLiteral: QuickNoteSaver.save(text, in: PersistenceController.shared.mainContext)))
    }
}

/// Saves a quick note verbatim. Shared by the intent and tests.
@MainActor
enum QuickNoteSaver {
    static let tag = "quick note"

    @MainActor
    @discardableResult
    static func save(_ text: String, in context: ModelContext) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "I didn't catch a note." }
        let firstLine = trimmed.components(separatedBy: .newlines).first ?? trimmed
        let title = firstLine.count > 60 ? String(firstLine.prefix(57)) + "…" : firstLine
        let note = Note(title: title, body: trimmed, type: .general)
        note.tagsRaw = tag
        context.insert(note)
        TaskActions.save(context)
        var reply = "Saved to Notes."
        if let notice = SensitiveContent.check(trimmed) {
            reply += " Heads up: " + notice.message
        }
        return reply
    }
}

/// "Remind me in Coach Spark" — e.g. "check the backroom tomorrow".
struct AddReminderIntent: AppIntent {
    static var title: LocalizedStringResource = "Remind Me"
    static var description = IntentDescription("Creates a reminder in Coach Spark, e.g. “check the backroom tomorrow”.")

    @Parameter(title: "Remind you to…", requestValueDialog: IntentDialog("What should I remind you about, and when?"))
    var text: String

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let message = IntentCapture.capture("Remind me to " + text)
        return .result(dialog: IntentDialog(stringLiteral: message))
    }
}

/// "Look up a store term in Coach Spark" — Siri asks which term and reads the meaning.
struct LookUpStoreTermIntent: AppIntent {
    static var title: LocalizedStringResource = "Look Up a Store Term"
    static var description = IntentDescription("Explains a store acronym or term, like FTPR, WOSH or remix. Works offline.")

    @Parameter(title: "Term", requestValueDialog: IntentDialog("Which term?"))
    var term: String

    init() {}

    init(term: String) { self.term = term }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        .result(dialog: IntentDialog(stringLiteral: StoreTermAnswer.answer(for: term)))
    }
}

/// "Import notes into Coach Spark" — opens the import screen with text from Shortcuts or the clipboard.
struct ImportNotesIntent: AppIntent {
    static var title: LocalizedStringResource = "Import Notes"
    static var description = IntentDescription("Opens Coach Spark's import screen with notes to sort into tasks. Nothing is added until you review it.")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Notes", description: "The email or notes to import. Leave empty to paste in the app.")
    var text: String?

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        var components = URLComponents()
        components.scheme = DeepLink.scheme
        components.host = "import"
        if let text, !text.isEmpty { components.queryItems = [URLQueryItem(name: "text", value: text)] }
        RouteRequest.post(components.url ?? DeepLink.capture)
        return .result()
    }
}

/// Builds the spoken answer for a term lookup.
enum StoreTermAnswer {
    static func answer(for spoken: String) -> String {
        let word = spoken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !word.isEmpty else { return "Which term should I look up?" }
        var matches = StoreGlossary.lookup(word)
        if matches.isEmpty {
            // Siri may hear "F T P R" or "ftp r" — try without spaces and dots, then a search.
            let squeezed = word.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: ".", with: "")
            matches = StoreGlossary.lookup(squeezed)
            if matches.isEmpty, let best = StoreGlossary.search(word).first { matches = [best] }
        }
        guard let first = matches.first else { return "I don't have “\(word)” in Store Terms yet." }
        if matches.count == 1 {
            let note = first.usage.label.map { " (\($0.lowercased()))" } ?? ""
            return "\(first.displayTerm): \(first.meaning)\(note)."
        }
        let meanings = matches.prefix(3).map { "\($0.meaning) — \($0.category.title)" }.joined(separator: "; or ")
        return "\(first.term) can mean \(meanings)."
    }
}

@MainActor
enum IntentCapture {
    static func capture(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "I didn't catch anything to add." }
        let context = PersistenceController.shared.mainContext
        let known = TaskActions.associates(in: context).filter { !$0.isArchived }.map(\.name)
        let parsed = NaturalLanguageParser().parse(trimmed, context: AppSettings.captureContext(knownAssociates: known))
        let draft = CaptureDraft(parsed: parsed).applyingDueTodaySetting()
        if draft.needsReview {
            CaptureSaver.saveToInbox(trimmed, in: context)
            let reason = draft.ambiguities.first?.message ?? "a detail needs checking"
            return "Saved to your Inbox so you can confirm it — \(reason)"
        }
        guard let result = CaptureSaver.save(draft, in: context) else { return "I couldn't save that." }
        switch result {
        case .task(let task):
            var reply = "Added “\(task.displayTitle)”"
            if let due = task.dueDate {
                reply += " for " + RelativeDateText.dueText(due: due, hasTime: task.hasDueTime, now: Date(), calendar: .current).lowercased()
            }
            if task.reminderDate != nil { reply += ", with a reminder" }
            return reply + "."
        case .note(let note):
            return "Saved the note “\(note.displayTitle)”."
        case .series(let series):
            return "Added “\(series.title)” — \(series.summary().lowercased())."
        }
    }
}

/// "What are my priorities today?"
struct TodayPrioritiesIntent: AppIntent {
    static var title: LocalizedStringResource = "Today's Priorities"
    static var description = IntentDescription("Hear your top priorities, overdue items and follow-ups for today.")

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = PersistenceController.shared.mainContext
        let snapshots = TaskActions.allTasks(in: context).map(\.snapshot)
        let agenda = DayAgenda.build(tasks: snapshots, day: Date(), now: Date(), calendar: .current)
        let focus = agenda.topPriorities.isEmpty ? agenda.suggestedPriorities : agenda.topPriorities
        var parts: [String] = []
        if focus.isEmpty {
            parts.append("You have no open priorities for today.")
        } else {
            let list = focus.prefix(3).enumerated().map { "\($0.offset + 1), \($0.element.title)" }.joined(separator: ". ")
            parts.append("Your top priorities: \(list).")
        }
        parts.append(BriefingBuilder.countsLine(agenda) + ".")
        return .result(dialog: IntentDialog(stringLiteral: parts.joined(separator: " ")))
    }
}

/// "What's next in Coach Spark?" Answers without opening the app: the next timed item today,
/// the top priority, and anything overdue.
struct WhatsNextIntent: AppIntent {
    static var title: LocalizedStringResource = "What's Next"
    static var description = IntentDescription("Tells you what's next today: the next timed item, your top priority and anything overdue.")

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = PersistenceController.shared.mainContext
        let summary = NextUp.summary(tasks: TaskActions.allTasks(in: context).map(\.snapshot), now: Date(), calendar: .current)
        return .result(dialog: IntentDialog(stringLiteral: summary))
    }
}

/// "Show my overdue tasks."
struct OverdueTasksIntent: AppIntent {
    static var title: LocalizedStringResource = "Show Overdue Tasks"
    static var description = IntentDescription("Lists overdue tasks and opens them in Coach Spark.")
    static var openAppWhenRun: Bool = true

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = PersistenceController.shared.mainContext
        let overdue = TaskActions.openTasks(in: context).filter { $0.isOverdue() }
        RouteRequest.post(DeepLink.overdue)
        if overdue.isEmpty { return .result(dialog: "Nothing is overdue. Nice work.") }
        let names = overdue.prefix(5).map(\.displayTitle).joined(separator: ", ")
        return .result(dialog: IntentDialog(stringLiteral: "\(overdue.count) overdue: \(names)."))
    }
}

/// "Show my associate follow-ups."
struct FollowUpsIntent: AppIntent {
    static var title: LocalizedStringResource = "Show Associate Follow-ups"
    static var description = IntentDescription("Opens your outstanding associate follow-ups.")
    static var openAppWhenRun: Bool = true

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = PersistenceController.shared.mainContext
        let open = TaskActions.openTasks(in: context).filter { $0.kind == .followUp }
        RouteRequest.post(DeepLink.associates)
        let overdue = open.filter { $0.isOverdue() }.count
        var text = "\(open.count) open follow-up\(open.count == 1 ? "" : "s")"
        if overdue > 0 { text += ", \(overdue) overdue" }
        return .result(dialog: IntentDialog(stringLiteral: text + "."))
    }
}

/// "End my shift in Coach Spark."
struct EndShiftIntent: AppIntent {
    static var title: LocalizedStringResource = "End My Shift"
    static var description = IntentDescription("Opens the End My Shift review.")
    static var openAppWhenRun: Bool = true

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        RouteRequest.post(DeepLink.shift)
        return .result()
    }
}

struct SecondBrainShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: AddTaskIntent(), phrases: [
            "Add a task to \(.applicationName)",
            "Add to \(.applicationName)",
            "Capture in \(.applicationName)"
        ], shortTitle: "Add Task", systemImageName: "plus.circle")
        AppShortcut(intent: QuickNoteIntent(), phrases: [
            "Quick note in \(.applicationName)",
            "Take a note in \(.applicationName)",
            "Note in \(.applicationName)"
        ], shortTitle: "Quick Note", systemImageName: "square.and.pencil")
        AppShortcut(intent: AddReminderIntent(), phrases: [
            "Remind me in \(.applicationName)",
            "Set a reminder in \(.applicationName)"
        ], shortTitle: "Remind Me", systemImageName: "bell")
        AppShortcut(intent: TodayPrioritiesIntent(), phrases: [
            "What are my priorities in \(.applicationName)",
            "What are my priorities today in \(.applicationName)",
            "Brief me with \(.applicationName)"
        ], shortTitle: "Today's Priorities", systemImageName: "star")
        AppShortcut(intent: WhatsNextIntent(), phrases: [
            "What's next in \(.applicationName)",
            "What's next on \(.applicationName)",
            "What should I do next in \(.applicationName)",
            "What's overdue in \(.applicationName)"
        ], shortTitle: "What's Next", systemImageName: "arrow.forward.circle")
        AppShortcut(intent: EndShiftIntent(), phrases: [
            "End my shift in \(.applicationName)"
        ], shortTitle: "End My Shift", systemImageName: "moon.stars")
        // The Planner. (An app can have 10 of these; Follow-ups, Store Terms, Import Notes and Quick
        // Capture are still in the Shortcuts app as actions.)
        AppShortcut(intent: PlannerNowIntent(), phrases: [
            "What's going on in \(.applicationName)",
            "What's happening now in \(.applicationName)",
            "Who's on what in \(.applicationName)"
        ], shortTitle: "Going On Now", systemImageName: "person.3.sequence")
        AppShortcut(intent: WhoIsOnIntent(), phrases: [
            "Who's on \(\.$task) in \(.applicationName)",
            "Who has \(\.$task) in \(.applicationName)",
            "Who's on a task in \(.applicationName)"
        ], shortTitle: "Who's On", systemImageName: "person.crop.circle.badge.questionmark")
        AppShortcut(intent: GiveTaskIntent(), phrases: [
            "Give \(\.$person) a task in \(.applicationName)",
            "Give someone a task in \(.applicationName)",
            "Hand out work in \(.applicationName)"
        ], shortTitle: "Give a Task", systemImageName: "arrow.turn.down.right")
        AppShortcut(intent: CheckInIntent(), phrases: [
            "Check in on the team in \(.applicationName)",
            "Check in with \(.applicationName)"
        ], shortTitle: "Check In", systemImageName: "checklist")
    }
}
