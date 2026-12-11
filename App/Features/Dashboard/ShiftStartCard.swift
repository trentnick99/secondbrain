import SwiftData
import SwiftUI
import SecondBrainCore

/// Today's start-of-shift steps, kept in settings for the shift's day. The huddle and floor walk
/// record themselves here when they're shared, saved or finished; the rest tick from what Home knows.
enum ShiftStartStore {
    /// Yesterday's and today's shifts as clock times.
    static func windows(now: Date = Date(), calendar: Calendar = .current) -> [(start: Date, end: Date)] {
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now) ?? now
        return [AppSettings.shiftWindow(on: yesterday, calendar: calendar), AppSettings.shiftWindow(on: now, calendar: calendar)]
            .compactMap { $0 }
    }

    /// The day of the shift `now` belongs to (counting the hour before it), or today between shifts.
    static func dayKey(now: Date = Date(), calendar: Calendar = .current) -> String {
        let start = ShiftStart.shiftStart(now: now, windows: windows(now: now, calendar: calendar)) ?? now
        return TeamDayPlan.dayKey(start, calendar: calendar)
    }

    static func state(from json: String, now: Date = Date()) -> ShiftStart.DayState {
        ShiftStart.DayState.current(JSONStorage.decode(ShiftStart.DayState.self, from: json), day: dayKey(now: now))
    }

    static func save(_ state: ShiftStart.DayState, defaults: UserDefaults = AppGroup.defaults) {
        defaults.set(JSONStorage.encode(state), forKey: SettingsKey.shiftStartDay)
    }

    /// Records a step as done for this shift (a huddle shared or saved, a walk finished).
    static func mark(_ step: ShiftStart.Step, now: Date = Date(), defaults: UserDefaults = AppGroup.defaults) {
        var current = state(from: defaults.string(forKey: SettingsKey.shiftStartDay) ?? "", now: now)
        guard !current.marked.contains(step) else { return }
        current.marked.insert(step)
        save(current, defaults: defaults)
    }
}

/// Home's start-of-shift card: last shift's notes for tomorrow, then four steps (plan who's on what,
/// top 3, huddle, floor walk). It shows from an hour before your shift until three hours in, and
/// goes away once everything's done, when you hide it for today, or when it's off in Settings.
struct ShiftStartCard: View {
    let now: Date
    let hasTopThree: Bool
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @Query(sort: \ShiftLog.endedAt, order: .reverse) private var logs: [ShiftLog]
    @AppStorage(SettingsKey.shiftStartDay, store: AppGroup.defaults) private var stateJSON = ""
    @AppStorage(SettingsKey.floorWalkState, store: AppGroup.defaults) private var walkJSON = ""
    @AppStorage(SettingsKey.teamPlans, store: AppGroup.defaults) private var plansJSON = ""
    @AppStorage(SettingsKey.shiftStartCard, store: AppGroup.defaults) private var enabled = true

    var body: some View {
        if let shift = ShiftStart.startingShift(now: now, windows: ShiftStartStore.windows(now: now)) {
            content(shiftStart: shift.start)
        }
    }

    @ViewBuilder
    private func content(shiftStart: Date) -> some View {
        let state = ShiftStartStore.state(from: stateJSON, now: now)
        let status = currentStatus(marked: state.marked, shiftStart: shiftStart)
        let items = ShiftStart.items(status)
        let auto = ShiftStart.items(currentStatus(marked: [], shiftStart: shiftStart))
        let note = ShiftStart.lastShiftNote(logs.prefix(10).map { (endedAt: $0.endedAt, text: $0.reflection) },
                                            shiftStart: shiftStart)
        let done = items.filter(\.done).count
        if enabled && !state.hidden && (done < items.count || note != nil) {
            VStack(alignment: .leading, spacing: 10) {
                header(done: done, total: items.count)
                if let note { noteView(note) }
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    row(item, autoDone: auto[index].done)
                    if index < items.count - 1 { Divider().padding(.leading, 40) }
                }
            }
            .card()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("shiftStartCard")
        }
    }

    /// Read for the day the shift started, so after midnight on an overnight shift the card still sees
    /// that shift's plan, top 3 and floor walk.
    private func currentStatus(marked: Set<ShiftStart.Step>, shiftStart: Date) -> ShiftStart.Status {
        let plans = plansJSON.isEmpty ? [] : PlannerDay.plans(on: shiftStart)
        let working = plans.reduce(0) { $0 + $1.plan.working.count }
        let assigned = plans.reduce(0) { $0 + $1.plan.assigned.count }
        var walkChecked = 0
        let walkWindowStart = shiftStart.addingTimeInterval(TimeInterval(-ShiftStart.minutesBefore * 60))
        if let walk = JSONStorage.decode(FloorWalkState.self, from: walkJSON), walk.startedAt >= walkWindowStart {
            walkChecked = walk.marks.count
        }
        let topThree = hasTopThree || !TaskActions.focusedTasks(on: shiftStart, in: context).isEmpty
        return ShiftStart.Status(working: working, assigned: assigned, hasTopThree: topThree,
                                 walkChecked: walkChecked, marked: marked)
    }

    private func header(done: Int, total: Int) -> some View {
        HStack {
            SectionTitle(title: "Start your shift", systemImage: "sunrise.fill", tint: Theme.accent)
            Text("\(done) of \(total)")
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(.secondary)
            Menu {
                Button { update { $0.hidden = true } } label: { Label("Hide for today", systemImage: "eye.slash") }
                    .accessibilityIdentifier("shiftStartHide")
                Button {
                    enabled = false
                    router.showToast("Turn it back on in Settings › Display")
                } label: { Label("Don't show this card", systemImage: "xmark.circle") }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 44, minHeight: 44)
            }
            .accessibilityLabel("Start of shift options")
        }
    }

    private func noteView(_ note: (endedAt: Date, text: String)) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("From your last shift · " + RelativeDateText.dayLabel(for: note.endedAt, now: now, calendar: .current))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(note.text)
                .font(.subheadline)
                .lineLimit(5)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Theme.tint(Theme.warning, 0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("shiftStartNote")
    }

    private func row(_ item: ShiftStart.Item, autoDone: Bool) -> some View {
        HStack(spacing: 10) {
            Button {
                update { state in
                    if state.marked.contains(item.step) { state.marked.remove(item.step) } else { state.marked.insert(item.step) }
                }
            } label: {
                Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(item.done ? Theme.success : Color.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(autoDone)
            .accessibilityLabel(item.title)
            .accessibilityValue(item.done ? "Done" : "Not done")
            Button { open(item.step) } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title)
                            .font(.subheadline.weight(.semibold))
                            .strikethrough(item.done, color: .secondary)
                            .foregroundStyle(item.done ? Color.secondary : Color.primary)
                        Text(item.detail).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("shiftStartStep-\(item.step.rawValue)")
        }
    }

    private func open(_ step: ShiftStart.Step) {
        switch step {
        case .team: router.open(.tab(.planner))
        case .topThree: router.open(.planner)
        case .huddle: router.open(.huddle)
        case .walk: router.open(.floorWalk)
        }
    }

    private func update(_ change: (inout ShiftStart.DayState) -> Void) {
        var state = ShiftStartStore.state(from: stateJSON, now: now)
        change(&state)
        stateJSON = JSONStorage.encode(state)
    }
}

/// The Settings switch for the start-of-shift card (Settings › Display).
struct ShiftStartCardToggle: View {
    @AppStorage(SettingsKey.shiftStartCard, store: AppGroup.defaults) private var enabled = true

    var body: some View {
        Toggle(isOn: $enabled) {
            Label("Start-of-shift card on Home", systemImage: "sunrise")
        }
        .accessibilityIdentifier("settingsShiftStartCard")
    }
}
