import Foundation

/// The first part of a shift on Home: last shift's notes for tomorrow and a few quick steps. The four
/// built-in steps (plan who's on what, pick the top 3, huddle, floor walk) tick themselves when the
/// app can tell they're done; each coach can rename, hide or reorder them and add their own steps,
/// which they tick by hand (see `StepList`). Shown from an hour before the shift until a few hours in.
public enum ShiftStart {
    public enum Step: String, CaseIterable, Codable, Sendable {
        case team, topThree, huddle, walk

        /// The built-in name, used unless the person renames it.
        public var defaultTitle: String {
            switch self {
            case .team: return "Plan who's on what"
            case .topThree: return "Pick today's top 3"
            case .huddle: return "Hold the huddle"
            case .walk: return "Walk the floor"
            }
        }

        /// When it ticks itself, for the list of steps in Settings.
        public var autoHint: String {
            switch self {
            case .team: return "Ticks itself when everyone working has an assignment"
            case .topThree: return "Ticks itself when your top 3 is set"
            case .huddle: return "Ticks itself when the huddle is shared or saved"
            case .walk: return "Ticks itself when a floor walk is finished"
            }
        }
    }

    public struct Item: Hashable, Identifiable, Sendable {
        /// The built-in step's name ("team") or your own step's id.
        public let id: String
        /// The built-in step, or nil for one of your own (ticked by hand).
        public let step: Step?
        public let title: String
        public let detail: String
        public let done: Bool
        /// Ticked by the app from what it knows (everyone has an assignment, the top 3 is set), so
        /// it can't be unticked by hand.
        public let auto: Bool

        public init(id: String, step: Step?, title: String, detail: String, done: Bool, auto: Bool = false) {
            self.id = id
            self.step = step
            self.title = title
            self.detail = detail
            self.done = done
            self.auto = auto
        }

        public var isCustom: Bool { step == nil }
        /// You can tick or untick it yourself: anything the app didn't tick from what it knows.
        public var canTick: Bool { !auto }
    }

    /// What the app knows about today so far.
    public struct Status: Equatable, Sendable {
        /// People working today across your Planner teams, and how many of them have an assignment.
        public var working: Int
        public var assigned: Int
        public var hasTopThree: Bool
        /// Checks marked so far in a floor walk started today (0 when none is in progress).
        public var walkChecked: Int
        /// Built-in steps recorded today: a huddle shared or saved, a walk finished, or ticked by hand.
        public var marked: Set<Step>
        /// Your own steps ticked today, by id.
        public var ticked: Set<String>

        public init(working: Int = 0, assigned: Int = 0, hasTopThree: Bool = false, walkChecked: Int = 0,
                    marked: Set<Step> = [], ticked: Set<String> = []) {
            self.working = working
            self.assigned = assigned
            self.hasTopThree = hasTopThree
            self.walkChecked = walkChecked
            self.marked = marked
            self.ticked = ticked
        }
    }

    /// Kept for the shift's day: steps recorded and whether the card was hidden.
    public struct DayState: Codable, Equatable, Sendable {
        public var day: String
        public var marked: Set<Step>
        public var hidden: Bool
        /// Your own steps ticked today, by id.
        public var ticked: Set<String>

        public init(day: String, marked: Set<Step> = [], hidden: Bool = false, ticked: Set<String> = []) {
            self.day = day
            self.marked = marked
            self.hidden = hidden
            self.ticked = ticked
        }

        enum CodingKeys: String, CodingKey { case day, marked, hidden, ticked }

        /// Days saved before your own steps existed have no `ticked`; they read as nothing ticked.
        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            day = try c.decode(String.self, forKey: .day)
            marked = (try? c.decodeIfPresent(Set<Step>.self, forKey: .marked)) ?? []
            hidden = (try? c.decodeIfPresent(Bool.self, forKey: .hidden)) ?? false
            ticked = (try? c.decodeIfPresent(Set<String>.self, forKey: .ticked)) ?? []
        }

        /// The saved state if it's for `day`; a fresh one otherwise, so yesterday's ticks never carry over.
        public static func current(_ saved: DayState?, day: String) -> DayState {
            guard let saved, saved.day == day else { return DayState(day: day) }
            return saved
        }

        /// True when the step (a built-in step's name or your own step's id) was recorded or ticked today.
        public func isMarked(_ id: String) -> Bool {
            if let step = Step(rawValue: id) { return marked.contains(step) }
            return ticked.contains(id)
        }

        /// Ticks or unticks a step by id: a built-in step's name or your own step's id.
        public mutating func set(_ id: String, done: Bool) {
            if let step = Step(rawValue: id) {
                if done { marked.insert(step) } else { marked.remove(step) }
            } else if done {
                ticked.insert(id)
            } else {
                ticked.remove(id)
            }
        }
    }

    public static let minutesBefore = 60
    public static let minutesAfter = 180

    /// The steps on your list, in your order. Built-in steps tick themselves from `status`; your own
    /// steps are done when you ticked them. Hidden steps are left out.
    public static func items(_ status: Status, list: StepList = .standard) -> [Item] {
        list.visible.map { entry in
            guard let step = entry.builtIn else {
                return Item(id: entry.id, step: nil, title: entry.title, detail: "",
                            done: status.ticked.contains(entry.id))
            }
            return builtIn(step, title: entry.title, status: status)
        }
    }

    private static func builtIn(_ step: Step, title: String, status: Status) -> Item {
        let marked = status.marked.contains(step)
        switch step {
        case .team:
            let auto = status.working > 0 && status.assigned >= status.working
            let detail: String
            if status.working == 0 {
                detail = "No one planned for today yet"
            } else if status.assigned >= status.working {
                detail = "Everyone working has an assignment"
            } else {
                detail = "\(status.assigned) of \(status.working) working have an assignment"
            }
            return Item(id: step.rawValue, step: step, title: title, detail: detail, done: auto || marked, auto: auto)
        case .topThree:
            let done = status.hasTopThree || marked
            return Item(id: step.rawValue, step: step, title: title, detail: done ? "Set" : "Suggestions are ready",
                        done: done, auto: status.hasTopThree)
        case .huddle:
            return Item(id: step.rawValue, step: step, title: title, detail: marked ? "Done" : "Built from today", done: marked)
        case .walk:
            let detail = marked ? "Done" : status.walkChecked > 0 ? "\(status.walkChecked) checked so far" : "Safety first, then the floor"
            return Item(id: step.rawValue, step: step, title: title, detail: detail, done: marked)
        }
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

    /// When the start-of-shift steps show for a shift: from `before` minutes ahead of it until
    /// `after` minutes in, never past its end.
    public static func showing(_ window: (start: Date, end: Date), before: Int = minutesBefore,
                               after: Int = minutesAfter) -> (opens: Date, closes: Date) {
        (window.start.addingTimeInterval(TimeInterval(-before * 60)),
         min(window.start.addingTimeInterval(TimeInterval(after * 60)), window.end))
    }

    /// The next shift whose start-of-shift steps haven't started showing yet, from `windows` (in any order).
    public static func nextShift(after now: Date, windows: [(start: Date, end: Date)],
                                 before: Int = minutesBefore) -> (start: Date, end: Date)? {
        windows.filter { $0.start.addingTimeInterval(TimeInterval(-before * 60)) > now }.min { $0.start < $1.start }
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
