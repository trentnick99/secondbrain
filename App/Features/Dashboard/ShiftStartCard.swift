import SwiftData
import SwiftUI
import SecondBrainCore

/// Home's start-of-shift card: last shift's notes for tomorrow, then your start-of-shift steps. The
/// built-in ones (plan who's on what, top 3, huddle, floor walk) tick themselves when the app can
/// tell; your own steps are ticked by hand. It shows from an hour before your shift until three
/// hours in, and goes away once everything's done, when you hide it for today, or when it's off in
/// Settings. The steps are changed from ⋯ › Edit steps… or Settings › Display. The store behind it
/// (`ShiftStartStore`) is in Shared, so the widget and the Watch read the same steps.
struct ShiftStartCard: View {
    let now: Date
    let hasTopThree: Bool
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @Query(sort: \ShiftLog.endedAt, order: .reverse) private var logs: [ShiftLog]
    @AppStorage(SettingsKey.shiftStartDay, store: AppGroup.defaults) private var stateJSON = ""
    @AppStorage(SettingsKey.shiftStartSteps, store: AppGroup.defaults) private var stepsJSON = ""
    @AppStorage(SettingsKey.floorWalkState, store: AppGroup.defaults) private var walkJSON = ""
    @AppStorage(SettingsKey.teamPlans, store: AppGroup.defaults) private var plansJSON = ""
    @AppStorage(SettingsKey.shiftStartCard, store: AppGroup.defaults) private var enabled = true
    @State private var editing = false

    var body: some View {
        if let shift = ShiftStart.startingShift(now: now, windows: ShiftStartStore.windows(now: now)) {
            content(shiftStart: shift.start)
        }
    }

    @ViewBuilder
    private func content(shiftStart: Date) -> some View {
        let items = currentItems(shiftStart: shiftStart)
        let note = ShiftStart.lastShiftNote(logs.prefix(10).map { (endedAt: $0.endedAt, text: $0.reflection) },
                                            shiftStart: shiftStart)
        let done = items.filter(\.done).count
        let hidden = ShiftStartStore.state(from: stateJSON, now: now).hidden
        // Kept on screen while its steps are being edited, so the sheet isn't pulled away.
        if enabled && !hidden && (done < items.count || note != nil || editing) {
            VStack(alignment: .leading, spacing: 10) {
                header(done: done, total: items.count)
                if let note { noteView(note) }
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    row(item)
                    if index < items.count - 1 { Divider().padding(.leading, 40) }
                }
            }
            .card()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("shiftStartCard")
            .sheet(isPresented: $editing) {
                NavigationStack { ShiftStepsEditorView(showsDone: true) }
            }
        }
    }

    /// Your steps for the shift that starts at `shiftStart`, read for the day it started.
    private func currentItems(shiftStart: Date) -> [ShiftStart.Item] {
        // Read from the shared store, so a tick from the widget shows when Home comes back. The
        // stored values below are read too, so the card updates when they change in the app.
        _ = (stateJSON.isEmpty, walkJSON.isEmpty, plansJSON.isEmpty)
        let state = ShiftStartStore.load(now: now)
        let topThree = hasTopThree || !TaskActions.focusedTasks(on: shiftStart, in: context).isEmpty
        let status = ShiftStartStore.status(state, shiftStart: shiftStart, hasTopThree: topThree)
        return ShiftStart.items(status, list: ShiftStart.StepList.decode(stepsJSON))
    }

    private func header(done: Int, total: Int) -> some View {
        HStack {
            SectionTitle(title: "Start your shift", systemImage: "sunrise.fill", tint: Theme.accent)
            Text("\(done) of \(total)")
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(.secondary)
            Menu {
                Button { editing = true } label: { Label("Edit steps…", systemImage: "list.bullet") }
                    .accessibilityIdentifier("shiftStartEditSteps")
                Button { hideForToday() } label: { Label("Hide for today", systemImage: "eye.slash") }
                    .accessibilityIdentifier("shiftStartHide")
                Button {
                    enabled = false
                    WatchSyncService.shared.requestPush()   // the Watch stops showing the steps too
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

    @ViewBuilder
    private func row(_ item: ShiftStart.Item) -> some View {
        if item.isCustom {
            customRow(item)
        } else {
            builtInRow(item)
        }
    }

    /// A built-in step: the circle ticks it (unless the app already did), the rest opens its tool.
    private func builtInRow(_ item: ShiftStart.Item) -> some View {
        HStack(spacing: 10) {
            Button { toggle(item) } label: { checkmark(item) }
                .buttonStyle(.plain)
                .disabled(item.auto)
                .accessibilityLabel(item.title)
                .accessibilityValue(item.done ? "Done" : "Not done")
            Button { open(item.step) } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        title(item)
                        Text(item.detail).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("shiftStartStep-\(item.id)")
        }
    }

    /// One of your own steps: there's no tool to open, so the whole row ticks it.
    private func customRow(_ item: ShiftStart.Item) -> some View {
        Button { toggle(item) } label: {
            HStack(spacing: 10) {
                checkmark(item)
                title(item)
                Spacer(minLength: 8)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.title)
        .accessibilityValue(item.done ? "Done" : "Not done")
        .accessibilityHint(item.done ? "Unticks this step" : "Ticks this step")
        .accessibilityIdentifier("shiftStartOwnStep")
    }

    private func checkmark(_ item: ShiftStart.Item) -> some View {
        Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
            .font(.title3)
            .foregroundStyle(item.done ? Theme.success : Color.secondary)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }

    private func title(_ item: ShiftStart.Item) -> some View {
        Text(item.title)
            .font(.subheadline.weight(.semibold))
            .strikethrough(item.done, color: .secondary)
            .foregroundStyle(item.done ? Color.secondary : Color.primary)
            .multilineTextAlignment(.leading)
    }

    private func open(_ step: ShiftStart.Step?) {
        guard let step else { return }
        switch step {
        case .team: router.open(.tab(.planner))
        case .topThree: router.open(.planner)
        case .huddle: router.open(.huddle)
        case .walk: router.open(.floorWalk)
        }
    }

    private func toggle(_ item: ShiftStart.Item) {
        guard item.canTick else { return }
        ShiftStartStore.set(item.id, done: !item.done, now: now)
    }

    private func hideForToday() {
        var state = ShiftStartStore.load(now: now)
        state.hidden = true
        ShiftStartStore.save(state)
    }
}

/// The Settings rows for the start-of-shift card (Settings › Display): on or off, and its steps.
struct ShiftStartCardToggle: View {
    @AppStorage(SettingsKey.shiftStartCard, store: AppGroup.defaults) private var enabled = true
    @AppStorage(SettingsKey.shiftStartSteps, store: AppGroup.defaults) private var stepsJSON = ""

    var body: some View {
        Toggle(isOn: $enabled) {
            Label("Start-of-shift card on Home", systemImage: "sunrise")
        }
        .accessibilityIdentifier("settingsShiftStartCard")
        .settingsAnchor(.shiftStartCard)   // Settings search (SettingsSearchView.swift)
        .onChange(of: enabled) { _, _ in WatchSyncService.shared.requestPush() }   // the Watch follows the switch
        NavigationLink {
            ShiftStepsEditorView()
        } label: {
            LabeledContent {
                Text("\(ShiftStart.StepList.decode(stepsJSON).visible.count)")
            } label: {
                Label("Start-of-shift steps", systemImage: "checklist")
            }
        }
        .accessibilityIdentifier("settingsShiftSteps")
        .settingsAnchor(.shiftSteps)
    }
}
