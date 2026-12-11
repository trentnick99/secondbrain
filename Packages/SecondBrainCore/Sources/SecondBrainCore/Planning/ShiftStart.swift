import Foundation

/// The first part of a shift on Home: last shift's notes for tomorrow and four quick steps (plan who's
/// on what, pick the top 3, huddle, floor walk). Steps tick themselves when the app can tell they're
/// done, and can be ticked by hand. Shown from an hour before the shift until a few hours in.
public enum ShiftStart {
    public enum Step: String, CaseIterable, Codable, Sendable {
        case team, topThree, huddle, walk
    }

    public struct Item: Hashable, Identifiable, Sendable {
        public let step: Step
        public let title: String
        public let detail: String
        public let done: Bool
        public var id: String { step.rawValue }
    }

    /// What the app knows about today so far.
    public struct Status: Equatable, Sendable {
        /// People working today across your Planner teams, and how many of them have an assignment.
        public var working: Int
        public var assigned: Int
        public var hasTopThree: Bool
        /// Checks marked so far in a floor walk started today (0 when none is in progress).
        public var walkChecked: Int
        /// Steps recorded today: a huddle shared or saved, a walk finished, or a step ticked by hand.
        public var marked: Set<Step>

        public init(working: Int = 0, assigned: Int = 0, hasTopThree: Bool = false, walkChecked: Int = 0,
                    marked: Set<Step> = []) {
            self.working = working
            self.assigned = assigned
            self.hasTopThree = hasTopThree
            self.walkChecked = walkChecked
            self.marked = marked
        }
    }

    /// Kept for the shift's day: steps recorded and whether the card was hidden.
    public struct DayState: Codable, Equatable, Sendable {
        public var day: String
        public var marked: Set<Step>
        public var hidden: Bool

        public init(day: String, marked: Set<Step> = [], hidden: Bool = false) {
            self.day = day
            self.marked = marked
            self.hidden = hidden
        }

        /// The saved state if it's for `day`; a fresh one otherwise, so yesterday's ticks never carry over.
        public static func current(_ saved: DayState?, day: String) -> DayState {
            guard let saved, saved.day == day else { return DayState(day: day) }
            return saved
        }
    }

    public static let minutesBefore = 60
    public static let minutesAfter = 180

    /// The four steps, in the order they usually happen.
    public static func items(_ status: Status) -> [Item] {
        let teamDone = status.marked.contains(.team) || (status.working > 0 && status.assigned >= status.working)
        let teamDetail: String
        if status.working == 0 {
            teamDetail = "No one planned for today yet"
        } else if status.assigned >= status.working {
            teamDetail = "Everyone working has an assignment"
        } else {
            teamDetail = "\(status.assigned) of \(status.working) working have an assignment"
        }
        let walkDone = status.marked.contains(.walk)
        let walkDetail = walkDone ? "Done"
            : status.walkChecked > 0 ? "\(status.walkChecked) checked so far" : "Safety first, then the floor"
        let huddleDone = status.marked.contains(.huddle)
        let topDone = status.hasTopThree || status.marked.contains(.topThree)
        return [
            Item(step: .team, title: "Plan who's on what", detail: teamDetail, done: teamDone),
            Item(step: .topThree, title: "Pick today's top 3", detail: topDone ? "Set" : "Suggestions are ready", done: topDone),
            Item(step: .huddle, title: "Hold the huddle", detail: huddleDone ? "Done" : "Built from today", done: huddleDone),
            Item(step: .walk, title: "Walk the floor", detail: walkDetail, done: walkDone)
        ]
    }

    /// The shift whose start is close: from `before` minutes ahead of it until `after` minutes in
    /// (never past its end). `windows` are the shifts to consider, such as yesterday's and today's,
    /// so an overnight shift still counts after midnight.
    public static func startingShift(now: Date, windows: [(start: Date, end: Date)],
                                     before: Int = minutesBefore, after: Int = minutesAfter) -> (start: Date, end: Date)? {
        windows.first { window in
            let open = window.start.addingTimeInterval(TimeInterval(-before * 60))
            let close = min(window.start.addingTimeInterval(TimeInterval(after * 60)), window.end)
            return now >= open && now < close
        }
    }

    /// The shift `now` belongs to, counting the hour before it starts: its start, or nil between shifts.
    public static func shiftStart(now: Date, windows: [(start: Date, end: Date)], before: Int = minutesBefore) -> Date? {
        windows.first { now >= $0.start.addingTimeInterval(TimeInterval(-before * 60)) && now < $0.end }?.start
    }

    /// The newest "Notes for tomorrow" written before this shift started, if it's from the last
    /// `maxDays` days. Notes are (when the shift was finished, the text).
    public static func lastShiftNote(_ notes: [(endedAt: Date, text: String)], shiftStart: Date,
                                     maxDays: Int = 4) -> (endedAt: Date, text: String)? {
        let oldest = shiftStart.addingTimeInterval(TimeInterval(-maxDays * 24 * 3600))
        return notes
            .filter { $0.endedAt < shiftStart && $0.endedAt >= oldest
                && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .max { $0.endedAt < $1.endedAt }
            .map { (endedAt: $0.endedAt, text: $0.text.trimmingCharacters(in: .whitespacesAndNewlines)) }
    }
}
