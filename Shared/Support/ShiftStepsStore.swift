import Foundation
import SwiftData
import WidgetKit
import SecondBrainCore

/// Your start-of-shift steps, kept as JSON in settings (`ShiftStart.StepList`). With nothing saved
/// it's the four built-in steps. Backups include it and Delete all data removes it.
enum ShiftStepsStore {
    static func load(defaults: UserDefaults = AppGroup.defaults) -> ShiftStart.StepList {
        ShiftStart.StepList.decode(defaults.string(forKey: SettingsKey.shiftStartSteps) ?? "")
    }

    /// Saves the list; the four built-in steps as they come are kept as "nothing saved".
    @MainActor
    static func save(_ list: ShiftStart.StepList, defaults: UserDefaults = AppGroup.defaults) {
        let clean = list.normalized()
        if clean == .standard {
            defaults.removeObject(forKey: SettingsKey.shiftStartSteps)
        } else {
            defaults.set(clean.encoded(), forKey: SettingsKey.shiftStartSteps)
        }
        ShiftStartStore.changed()
    }
}

/// The start-of-shift steps for one shift, as Home, the widget and the Watch show them.
struct ShiftStartSnapshot {
    let shiftStart: Date
    /// The shift's day ("2026-12-11"), which ticks are kept for.
    let day: String
    /// When the steps show: an hour before the shift until three hours in.
    let opens: Date
    let closes: Date
    let items: [ShiftStart.Item]

    var progress: ShiftStart.Progress { ShiftStart.progress(items) }
    func isShowing(at date: Date) -> Bool { date >= opens && date < closes }
}

/// Today's start-of-shift steps, kept in settings for the shift's day. The huddle and floor walk
/// record themselves here when they're shared, saved or finished; your own steps are ticked by hand
/// on Home, the widget or the Watch; the rest tick from what the app knows.
enum ShiftStartStore {
    static let widgetKind = "SecondBrainShiftStart"

    /// Yesterday's and today's shifts as clock times.
    static func windows(now: Date = Date(), calendar: Calendar = .current) -> [(start: Date, end: Date)] {
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now) ?? now
        return [AppSettings.shiftWindow(on: yesterday, calendar: calendar), AppSettings.shiftWindow(on: now, calendar: calendar)]
            .compactMap { $0 }
    }

    /// Shifts from yesterday through a week ahead, for finding the next one.
    static func upcomingWindows(now: Date = Date(), days: Int = 8, calendar: Calendar = .current) -> [(start: Date, end: Date)] {
        (-1...days).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: now).flatMap { AppSettings.shiftWindow(on: $0, calendar: calendar) }
        }
    }

    /// The day of the shift `now` belongs to (counting the hour before it), or today between shifts.
    static func dayKey(now: Date = Date(), calendar: Calendar = .current) -> String {
        let start = ShiftStart.shiftStart(now: now, windows: windows(now: now, calendar: calendar)) ?? now
        return TeamDayPlan.dayKey(start, calendar: calendar)
    }

    static func state(from json: String, now: Date = Date()) -> ShiftStart.DayState {
        ShiftStart.DayState.current(JSONStorage.decode(ShiftStart.DayState.self, from: json), day: dayKey(now: now))
    }

    static func load(now: Date = Date(), defaults: UserDefaults = AppGroup.defaults) -> ShiftStart.DayState {
        state(from: defaults.string(forKey: SettingsKey.shiftStartDay) ?? "", now: now)
    }

    @MainActor
    static func save(_ state: ShiftStart.DayState, defaults: UserDefaults = AppGroup.defaults) {
        defaults.set(JSONStorage.encode(state), forKey: SettingsKey.shiftStartDay)
        changed()
    }

    /// Records a step as done for this shift (a huddle shared or saved, a walk finished).
    @MainActor
    static func mark(_ step: ShiftStart.Step, now: Date = Date(), defaults: UserDefaults = AppGroup.defaults) {
        var current = load(now: now, defaults: defaults)
        guard !current.marked.contains(step) else { return }
        current.marked.insert(step)
        save(current, defaults: defaults)
    }

    /// Ticks or unticks a step (a built-in step's name or your own step's id) for this shift. A tick
    /// from a widget or the Watch carries the shift's `day`; once that shift is over it's ignored, so
    /// a late tap never ticks the next shift. Returns false when nothing changed.
    @MainActor @discardableResult
    static func set(_ id: String, done: Bool, day: String? = nil, now: Date = Date(),
                    defaults: UserDefaults = AppGroup.defaults) -> Bool {
        var current = load(now: now, defaults: defaults)
        if let day, day != current.day { return false }
        guard current.isMarked(id) != done else { return false }
        current.set(id, done: done)
        save(current, defaults: defaults)
        return true
    }

    /// After the steps or today's ticks change: the widget, the Watch and Home catch up.
    @MainActor
    static func changed() {
        WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
        DataChange.notify()
    }

    // MARK: Reading a shift

    /// What the app knows about the shift starting at `shiftStart`, read for the day it started, so
    /// after midnight on an overnight shift it still sees that shift's plan, top 3 and floor walk.
    static func status(_ state: ShiftStart.DayState, shiftStart: Date, hasTopThree: Bool,
                       defaults: UserDefaults = AppGroup.defaults) -> ShiftStart.Status {
        let plans = PlannerDay.plans(on: shiftStart, defaults: defaults)
        let working = plans.reduce(0) { $0 + $1.plan.working.count }
        let assigned = plans.reduce(0) { $0 + $1.plan.assigned.count }
        var walkChecked = 0
        let walkWindowStart = shiftStart.addingTimeInterval(TimeInterval(-ShiftStart.minutesBefore * 60))
        if let walk = JSONStorage.decode(FloorWalkState.self, from: defaults.string(forKey: SettingsKey.floorWalkState) ?? ""),
           walk.startedAt >= walkWindowStart {
            walkChecked = walk.marks.count
        }
        return ShiftStart.Status(working: working, assigned: assigned, hasTopThree: hasTopThree,
                                 walkChecked: walkChecked, marked: state.marked, ticked: state.ticked)
    }

    /// True when an open task is in the top 3 for any of these days.
    static func hasTopThree(on days: [Date], in context: ModelContext, calendar: Calendar = .current) -> Bool {
        let tasks = (try? context.fetch(FetchDescriptor<TaskItem>())) ?? []
        return tasks.contains { task in
            guard task.isOpen, let focus = task.focusDate else { return false }
            return days.contains { calendar.isDate(focus, inSameDayAs: $0) }
        }
    }

    /// The steps for one shift as they stand at `now`. For a shift that hasn't started showing yet,
    /// nothing is ticked but what the app can already tell.
    static func snapshot(for window: (start: Date, end: Date), now: Date = Date(), context: ModelContext,
                         defaults: UserDefaults = AppGroup.defaults) -> ShiftStartSnapshot {
        let day = TeamDayPlan.dayKey(window.start, calendar: .current)
        let saved = JSONStorage.decode(ShiftStart.DayState.self, from: defaults.string(forKey: SettingsKey.shiftStartDay) ?? "")
        let state = ShiftStart.DayState.current(saved, day: day)
        let shown = ShiftStart.showing(window)
        let days = now >= shown.opens && now < shown.closes ? [window.start, now] : [window.start]
        let known = Self.status(state, shiftStart: window.start, hasTopThree: hasTopThree(on: days, in: context), defaults: defaults)
        return ShiftStartSnapshot(shiftStart: window.start, day: day, opens: shown.opens, closes: shown.closes,
                                  items: ShiftStart.items(known, list: ShiftStepsStore.load(defaults: defaults)))
    }

    /// The steps showing at `now` (an hour before the shift until three hours in), or nil.
    static func current(now: Date = Date(), context: ModelContext, defaults: UserDefaults = AppGroup.defaults) -> ShiftStartSnapshot? {
        ShiftStart.startingShift(now: now, windows: windows(now: now)).map {
            snapshot(for: $0, now: now, context: context, defaults: defaults)
        }
    }

    /// When the next shift starts, counting only shifts whose steps aren't showing yet.
    static func nextShiftStart(after now: Date = Date()) -> Date? {
        ShiftStart.nextShift(after: now, windows: upcomingWindows(now: now))?.start
    }

    /// The Watch's "Start of shift" section: the steps for the shift showing now, or else the next
    /// one within 18 hours, with when to show them. Empty when the card is off or hidden for today.
    static func watchPayload(in context: ModelContext, now: Date = Date(), defaults: UserDefaults = AppGroup.defaults) -> [String: Any] {
        guard defaults.bool(forKey: SettingsKey.shiftStartCard, default: true) else { return [:] }
        let window = ShiftStart.startingShift(now: now, windows: windows(now: now))
            ?? ShiftStart.nextShift(after: now, windows: upcomingWindows(now: now, days: 2))
        guard let window else { return [:] }
        let shift = Self.snapshot(for: window, now: now, context: context, defaults: defaults)
        guard shift.opens.timeIntervalSince(now) < 18 * 3600, !shift.items.isEmpty else { return [:] }
        if shift.isShowing(at: now), load(now: now, defaults: defaults).hidden { return [:] }
        return [
            "day": shift.day,
            "opens": shift.opens.timeIntervalSince1970,
            "closes": shift.closes.timeIntervalSince1970,
            "steps": shift.items.map { item -> [String: Any] in
                ["id": item.id, "title": item.title, "done": item.done, "hand": item.canTick]
            }
        ]
    }
}
