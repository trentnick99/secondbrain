import Foundation

/// A one-tap date choice, always shown with the date it means ("Tomorrow · Fri, Dec 11") so
/// nothing moves to a day you didn't see.
public struct QuickDate: Equatable, Sendable, Identifiable {
    public enum Kind: String, Sendable, CaseIterable {
        case laterToday, today, tomorrow, nextShift, nextWeek
    }

    public var kind: Kind
    /// For `laterToday`, the new due time. Otherwise the start of the day.
    public var date: Date
    /// "Later today", "Today", "Tomorrow", "Next shift", "Next week".
    public var title: String
    /// "4:00 PM", "Fri, Dec 11", or "Sat, Dec 12 · day off".
    public var detail: String
    /// Whether the time of day is part of the choice (only "Later today").
    public var hasTime: Bool { kind == .laterToday }

    public var id: String { kind.rawValue }
    /// "Tomorrow · Fri, Dec 11".
    public var label: String { "\(title) · \(detail)" }

    public init(kind: Kind, date: Date, title: String, detail: String) {
        self.kind = kind
        self.date = date
        self.title = title
        self.detail = detail
    }
}

public enum QuickDates {
    /// Ways to push a task later, from the long-press menu, the Reschedule sheet and Select:
    /// * **Later today** (tasks with a due time due today or earlier): an hour after the later of now
    ///   and the due time, on the quarter hour, while that's still today.
    /// * **Tomorrow**, marked "day off" when your schedule has tomorrow off.
    /// * **Next shift**, only when your next scheduled shift isn't tomorrow.
    /// * **Next week**: the first weekday (Mon–Fri) of next week, the same day "next week" means in
    ///   Capture, moved to a workday when your schedule has that day off.
    public static func pushChoices(dueDate: Date?, hasDueTime: Bool, now: Date, calendar: Calendar,
                                   schedule: ShiftSchedule?, weekStartsOn: Int) -> [QuickDate] {
        var choices: [QuickDate] = []
        if let later = laterToday(dueDate: dueDate, hasDueTime: hasDueTime, now: now, calendar: calendar) {
            choices.append(later)
        }
        choices.append(tomorrow(now: now, calendar: calendar, schedule: schedule))
        if let shift = nextShift(now: now, calendar: calendar, schedule: schedule) { choices.append(shift) }
        choices.append(nextWeek(now: now, calendar: calendar, schedule: schedule, weekStartsOn: weekStartsOn))
        return choices
    }

    /// Capture's date chips: Today, Tomorrow, and Next shift when it isn't tomorrow.
    public static func captureChoices(now: Date, calendar: Calendar, schedule: ShiftSchedule?) -> [QuickDate] {
        var choices = [today(now: now, calendar: calendar), tomorrow(now: now, calendar: calendar, schedule: schedule)]
        if let shift = nextShift(now: now, calendar: calendar, schedule: schedule) { choices.append(shift) }
        return choices
    }

    public static func today(now: Date, calendar: Calendar) -> QuickDate {
        let day = calendar.startOfDay(for: now)
        return QuickDate(kind: .today, date: day, title: "Today", detail: RelativeDateText.mediumDate(day, calendar: calendar))
    }

    public static func tomorrow(now: Date, calendar: Calendar, schedule: ShiftSchedule?) -> QuickDate {
        let math = DateMath(calendar: calendar)
        let day = math.addingDays(1, to: math.startOfDay(now))
        var detail = RelativeDateText.mediumDate(day, calendar: calendar)
        if let schedule, schedule.workdayCount > 0, !schedule.isWorkday(day, calendar: calendar) {
            detail += " · day off"
        }
        return QuickDate(kind: .tomorrow, date: day, title: "Tomorrow", detail: detail)
    }

    /// Your next scheduled shift, when it isn't simply tomorrow.
    public static func nextShift(now: Date, calendar: Calendar, schedule: ShiftSchedule?) -> QuickDate? {
        guard let schedule, schedule.workdayCount > 0 else { return nil }
        let math = DateMath(calendar: calendar)
        let day = schedule.nextWorkday(after: now, calendar: calendar)
        guard math.daysBetween(now, day) > 1 else { return nil }
        return QuickDate(kind: .nextShift, date: day, title: "Next shift", detail: RelativeDateText.mediumDate(day, calendar: calendar))
    }

    public static func nextWeek(now: Date, calendar: Calendar, schedule: ShiftSchedule?, weekStartsOn: Int) -> QuickDate {
        let math = DateMath(calendar: calendar)
        let start = math.addingDays(7, to: math.startOfWeek(containing: now, firstWeekday: weekStartsOn))
        let days = (0..<7).map { math.addingDays($0, to: start) }
        let weekdays = days.filter { (2...6).contains(math.weekday($0)) }
        var day = weekdays.first ?? start
        if let schedule, schedule.workdayCount > 0,
           let workday = weekdays.first(where: { schedule.isWorkday($0, calendar: calendar) })
            ?? days.first(where: { schedule.isWorkday($0, calendar: calendar) }) {
            day = workday
        }
        return QuickDate(kind: .nextWeek, date: day, title: "Next week", detail: RelativeDateText.mediumDate(day, calendar: calendar))
    }

    /// An hour later, for a timed task due today (or already late). Nil for date-only tasks, which are
    /// already due by the end of the day, and when an hour later would be tomorrow.
    public static func laterToday(dueDate: Date?, hasDueTime: Bool, now: Date, calendar: Calendar) -> QuickDate? {
        guard let due = dueDate, hasDueTime else { return nil }
        let math = DateMath(calendar: calendar)
        guard math.startOfDay(due) <= math.startOfDay(now) else { return nil }
        let base = max(due, now)
        let target = roundUpToQuarterHour(math.addingMinutes(60, to: base), calendar: calendar)
        guard math.isSameDay(target, now) else { return nil }
        return QuickDate(kind: .laterToday, date: target, title: "Later today", detail: RelativeDateText.timeText(target, calendar: calendar))
    }

    /// 3:07 → 3:15, 3:15:00 → 3:15, 3:15:20 → 3:30.
    static func roundUpToQuarterHour(_ date: Date, calendar: Calendar) -> Date {
        let math = DateMath(calendar: calendar)
        let minutes = math.minutesSinceMidnight(date)
        let wholeMinute = math.date(on: date, minutes: minutes)
        let remainder = minutes % 15
        if remainder == 0 && wholeMinute >= date { return wholeMinute }
        return math.addingMinutes(15 - remainder, to: wholeMinute)
    }
}
