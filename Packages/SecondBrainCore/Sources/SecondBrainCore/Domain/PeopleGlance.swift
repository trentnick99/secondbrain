import Foundation

/// A one-line glance at where you stand with someone: when you last talked and when you owe them a
/// follow-up, like "Talked 3 days ago · Follow up Friday". Built only from what you already logged
/// (conversations, their requests, follow-ups) — no extra personnel details are kept.
public enum PeopleGlance {
    /// One logged interaction.
    public struct Touch: Hashable, Sendable {
        public var kind: InteractionKind
        public var date: Date

        public init(kind: InteractionKind, date: Date) {
            self.kind = kind
            self.date = date
        }
    }

    /// After this many days without a talk, someone shows as "quiet".
    public static let quietDays = 14

    /// Conversations, requests they made, follow-ups and resolved items mean you talked. A note you
    /// wrote about them doesn't.
    public static func countsAsTalk(_ kind: InteractionKind) -> Bool {
        kind != .note
    }

    /// The last time you talked, or nil if you haven't logged a talk.
    public static func lastTalked(_ touches: [Touch]) -> Date? {
        touches.filter { countsAsTalk($0.kind) }.map(\.date).max()
    }

    /// "Talked today", "Talked yesterday", "Talked 3 days ago", "Talked 2 weeks ago", or
    /// "Talked Oct 3" after about two months. Nil when you haven't talked.
    public static func talkedText(_ last: Date?, now: Date, calendar: Calendar) -> String? {
        guard let last else { return nil }
        let days = max(0, DateMath(calendar: calendar).daysBetween(last, now))
        switch days {
        case 0: return "Talked today"
        case 1: return "Talked yesterday"
        case 2...13: return "Talked \(days) days ago"
        case 14...59: return "Talked \(days / 7) weeks ago"
        default:
            let f = DateFormatter()
            f.calendar = calendar
            f.timeZone = calendar.timeZone
            f.locale = calendar.locale ?? Locale(identifier: "en_US")
            let sameYear = calendar.component(.year, from: last) == calendar.component(.year, from: now)
            f.setLocalizedDateFormatFromTemplate(sameYear ? "MMMd" : "MMMdyyyy")
            return "Talked " + f.string(from: last)
        }
    }

    /// "Follow-up overdue", "Follow up today", "Follow up tomorrow", "Follow up Friday" or
    /// "Follow up Dec 18" for the next open follow-up. Nil when there's no dated follow-up.
    public static func followUpText(_ due: Date?, hasTime: Bool, now: Date, calendar: Calendar) -> String? {
        guard let due else { return nil }
        let math = DateMath(calendar: calendar)
        let overdue = hasTime ? due < now : math.startOfDay(due) < math.startOfDay(now)
        if overdue { return "Follow-up overdue" }
        let day = RelativeDateText.dayLabel(for: due, now: now, calendar: calendar)
        return "Follow up " + (day == "Today" || day == "Tomorrow" ? day.lowercased() : day)
    }

    /// True when you haven't talked in two weeks or more (or ever, if you've logged nothing).
    public static func isQuiet(_ last: Date?, now: Date, calendar: Calendar) -> Bool {
        guard let last else { return true }
        return DateMath(calendar: calendar).daysBetween(last, now) >= quietDays
    }

    /// "Talked 3 days ago · Follow up Friday". Nil when there's nothing to say.
    public static func line(lastTalked: Date?, nextFollowUp: Date?, hasTime: Bool = false,
                            now: Date, calendar: Calendar) -> String? {
        let parts = [talkedText(lastTalked, now: now, calendar: calendar),
                     followUpText(nextFollowUp, hasTime: hasTime, now: now, calendar: calendar)].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// Quick summaries offered when you log a talk, so it's one tap on the floor. Work topics only.
    public static let quickSummaries = ["Checked in", "Answered a question", "Gave a shout-out", "Went over training",
                                        "Talked about their schedule", "Gave feedback on their work"]
}
