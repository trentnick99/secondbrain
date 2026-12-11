import Foundation
import SwiftData
import SecondBrainCore

/// Saves an associate follow-up: what they asked, what you committed to, and a date only if you
/// picked one. Used by New Follow-up and the quick follow-up on a person's page.
@MainActor
enum FollowUpSaver {
    /// `logsTalk` adds the request to their talk history (so "Talked today" shows). The quick follow-up on a
    /// person's page passes false: typing what you owe someone isn't a conversation on that date.
    @discardableResult
    static func save(request: String, commitment: String = "", person: Associate?, conversationDate: Date = Date(),
                     followUpDate: Date? = nil, remind: Bool = true, priority: TaskPriority = .normal,
                     logsTalk: Bool = true,
                     now: Date = Date(), calendar: Calendar = .current, in context: ModelContext) -> TaskItem? {
        let title = request.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }
        let task = TaskItem(title: title, kind: .followUp)
        task.request = title
        task.commitment = commitment.trimmingCharacters(in: .whitespacesAndNewlines)
        task.conversationDate = conversationDate
        task.priority = priority
        task.category = .people
        if let date = followUpDate {
            task.dueDate = calendar.startOfDay(for: date)
            if remind {
                let minutes = AppSettings.effectiveDefaultReminderMinutes ?? SettingsDefault.defaultReminderMinutes
                let reminder = DateMath(calendar: calendar).date(on: date, minutes: minutes)
                task.reminderDate = reminder > now ? reminder : nil
            }
        }
        context.insert(task)
        task.associate = person
        if let person { task.department = person.department }
        TaskActions.apply(TaskActions.classification(for: task), to: task)
        TaskActions.log(.created, "Follow-up recorded", task: task, in: context)
        if let person, logsTalk {
            TaskActions.logInteraction(.request, title, associate: person, task: task, in: context, date: conversationDate)
        }
        TaskActions.save(context)
        return task
    }

    /// The quick dates on a person's page: today, tomorrow, your next shift (when it isn't
    /// tomorrow) and a week out. "No date" is always first, and it's the default.
    static func quickDates(now: Date = Date(), calendar: Calendar = .current,
                           schedule: ShiftSchedule = AppSettings.shiftSchedule) -> [QuickFollowUpDate] {
        // The same days, with their dates, as Tasks, Capture and Select ("Next week" is the first
        // workday of next week, not seven days from now).
        var result = QuickDates.captureChoices(now: now, calendar: calendar, schedule: schedule)
            .map { QuickFollowUpDate(title: $0.kind == .today ? $0.title : $0.label, date: $0.date) }
        let week = QuickDates.nextWeek(now: now, calendar: calendar, schedule: schedule,
                                       weekStartsOn: AppSettings.weekStartsOn)
        result.append(QuickFollowUpDate(title: week.label, date: week.date))
        return result
    }
}

/// One of the quick dates offered for a follow-up.
struct QuickFollowUpDate: Identifiable, Equatable {
    let title: String
    let date: Date
    var id: String { title }
}

extension Associate {
    /// What you've logged with this person, for the glance line.
    var touches: [PeopleGlance.Touch] {
        (activity ?? []).compactMap { event in
            guard event.isInteraction, let kind = InteractionKind(rawValue: event.kindRaw) else { return nil }
            return PeopleGlance.Touch(kind: kind, date: event.date)
        }
    }

    /// The last time you talked (a note you wrote doesn't count).
    var lastTalkedAt: Date? { PeopleGlance.lastTalked(touches) }

    /// "Talked 3 days ago · Follow up Friday".
    func glanceLine(now: Date = Date(), calendar: Calendar = .current) -> String? {
        let next = openFollowUps.first { $0.dueDate != nil }
        return PeopleGlance.line(lastTalked: lastTalkedAt, nextFollowUp: next?.dueDate, hasTime: next?.hasDueTime ?? false,
                                 now: now, calendar: calendar)
    }

    /// The tasks handed to this person (by full or first name) that are still open, linked or not.
    func handedOff(in context: ModelContext) -> [TaskItem] {
        let name = self.name.lowercased()
        let first = self.name.split(separator: " ").first.map { $0.lowercased() } ?? name
        let all = (try? context.fetch(FetchDescriptor<TaskItem>())) ?? []
        return all.filter { task in
            guard task.isOpen, !task.delegatedTo.isEmpty else { return false }
            let delegate = task.delegatedTo.lowercased()
            return delegate == name || delegate == first
        }
    }

    /// True for anyone who gets a team lead list: a role with "lead" in it ("Team Lead", "Fresh
    /// Team Lead") or a job title like "Stocking 2 TL" from a screenshot import.
    var isTeamLead: Bool {
        storeRole == .teamLead || role.localizedCaseInsensitiveContains("lead")
    }
}
