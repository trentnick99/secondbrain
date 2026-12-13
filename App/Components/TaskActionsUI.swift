import SwiftData
import SwiftUI
import SecondBrainCore

/// Standard swipe actions and context menu for task rows (complete, tomorrow, reschedule, snooze,
/// due today, priority, top 3, delegate, duplicate, archive, delete-with-confirmation).
/// Completing, archiving and moving offer Undo for a few seconds.
struct TaskInteractions: ViewModifier {
    let task: TaskItem
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @Environment(\.openTaskInPlace) private var openTaskInPlace
    @State private var showReschedule = false
    @State private var showDelegate = false
    @State private var confirmDelete = false
    @State private var confirmStop = false

    private var repeating: RecurrenceSeries? { RecurrenceService.activeSeries(of: task, in: context) }

    func body(content: Content) -> some View {
        content
            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                if task.isOpen {
                    Button {
                        UndoableAction.complete(task, in: context)
                    } label: { Label("Complete", systemImage: "checkmark") }
                        .tint(Theme.success)
                } else {
                    Button {
                        TaskActions.reopen(task, in: context)
                    } label: { Label("Reopen", systemImage: "arrow.uturn.backward") }
                        .tint(.gray)
                }
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                if task.isOpen {
                    Button {
                        let tomorrow = QuickDates.tomorrow(now: Date(), calendar: .current, schedule: AppSettings.shiftSchedule)
                        UndoableAction.push(task, to: tomorrow, in: context)
                    } label: { Label("Tomorrow", systemImage: "sunrise") }
                        .tint(Theme.accentStrong)   // iOS draws swipe labels in white
                    Button {
                        showReschedule = true
                    } label: { Label("Reschedule", systemImage: "calendar") }
                        .tint(.indigo)
                }
            }
            .contextMenu { menu }
            .sheet(isPresented: $showReschedule) {
                RescheduleSheet(task: task)
                    .presentationDetents([.medium, .large])
            }
            .sheet(isPresented: $showDelegate) { DelegateSheet(task: task) }
            .confirmationDialog("Delete this task permanently?", isPresented: $confirmDelete, titleVisibility: .visible) {
                if let series = repeating {
                    Button("Delete and stop repeating", role: .destructive) {
                        stop(series, deletingThisOne: true)
                    }
                    Button("Delete just this one", role: .destructive) {
                        PhotoStore.deleteAll(for: task.id)
                        TaskActions.delete(task, in: context)
                    }
                } else {
                    Button("Delete", role: .destructive) {
                        PhotoStore.deleteAll(for: task.id)
                        TaskActions.delete(task, in: context)
                    }
                }
                Button("Archive instead") { UndoableAction.archive(task, in: context) }
            } message: {
                Text(repeating == nil
                     ? "Archiving keeps it in your history. Deleting can't be undone."
                     : "This one repeats. Deleting just this one leaves the rest coming. Archiving keeps it in your history; deleting can't be undone.")
            }
            .confirmationDialog("Stop repeating “\(task.title)”?", isPresented: $confirmStop, titleVisibility: .visible) {
                if let series = repeating {
                    Button("Stop repeating") { stop(series, deletingThisOne: false) }
                    Button("Stop and delete this one too", role: .destructive) { stop(series, deletingThisOne: true) }
                }
            } message: {
                Text("No more copies are made, and the upcoming ones you haven't started are removed. Finished ones and their history are kept.")
            }
    }

    private func stop(_ series: RecurrenceSeries, deletingThisOne: Bool) {
        RecurrenceService.stop(series, keeping: task.id, in: context)
        if deletingThisOne {
            PhotoStore.deleteAll(for: task.id)
            TaskActions.delete(task, in: context)
        }
        NotificationService.shared.requestResync()
        router.showToast(deletingThisOne ? "Stopped repeating and deleted" : "Stopped repeating")
    }

    @ViewBuilder
    private var menu: some View {
        if task.isOpen {
            Button { UndoableAction.complete(task, in: context) } label: { Label("Complete", systemImage: "checkmark.circle") }
            Menu {
                ForEach(SnoozeOption.allCases) { option in
                    Button(option.title) { TaskActions.snooze(task, option: option, in: context) }
                }
            } label: { Label("Snooze Reminder", systemImage: "bell.badge") }
            rescheduleMenu
            if !(task.dueDate.map { Calendar.current.isDateInToday($0) } ?? false) {
                Button { UndoableAction.dueToday(task, in: context) } label: {
                    Label("Due today", systemImage: "calendar.badge.exclamationmark")
                }
            }
            Menu {
                ForEach(TaskPriority.allCases) { p in
                    Button { TaskActions.setPriority(task, p, in: context) } label: {
                        Label(p.title, systemImage: task.priority == p ? "checkmark" : "flag")
                    }
                }
            } label: { Label("Priority", systemImage: "flag") }
            Button {
                if !TaskActions.toggleFocus(task, in: context) { router.showToast("You already have 3 priorities today") }
            } label: {
                let focused = task.focusDate.map { Calendar.current.isDateInToday($0) } ?? false
                Label(focused ? "Remove from Top 3" : "Add to Today's Top 3", systemImage: focused ? "star.slash" : "star")
            }
            if task.delegatedTo.isEmpty {
                Button { showDelegate = true } label: { Label("Delegate…", systemImage: "person.badge.plus") }
            } else if !task.delegationConfirmed {
                Button { TaskActions.confirmDelegation(task, in: context) } label: {
                    Label("Confirm \(task.delegatedTo) Accepted", systemImage: "person.fill.checkmark")
                }
            }
        } else {
            Button { TaskActions.reopen(task, in: context) } label: { Label("Reopen", systemImage: "arrow.uturn.backward") }
        }
        Button { router.openTask(task.id, inPlace: openTaskInPlace) } label: { Label("Open", systemImage: "arrow.up.forward.square") }
        Button { TaskActions.duplicate(task, in: context) } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
        if task.status != .archived {
            Button { UndoableAction.archive(task, in: context) } label: { Label("Archive", systemImage: "archivebox") }
        }
        if repeating != nil {
            Button(role: .destructive) { confirmStop = true } label: { Label("Stop Repeating…", systemImage: "repeat.circle") }
        }
        Button(role: .destructive) { confirmDelete = true } label: { Label("Delete…", systemImage: "trash") }
    }

    /// Reschedule › Later today, Tomorrow, Next shift, Next week (each with its date), or Pick a date…
    private var rescheduleMenu: some View {
        Menu {
            ForEach(TaskActions.pushChoices(for: task)) { choice in
                Button(choice.label) { UndoableAction.push(task, to: choice, in: context) }
            }
            Divider()
            Button { showReschedule = true } label: { Label("Pick a date…", systemImage: "calendar") }
        } label: { Label("Reschedule", systemImage: "calendar") }
    }
}

extension View {
    func taskInteractions(_ task: TaskItem) -> some View { modifier(TaskInteractions(task: task)) }
}

/// Quick reschedule choices plus a full date picker.
struct RescheduleSheet: View {
    let task: TaskItem
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var customDate = Date()
    @State private var includeTime = false

    var body: some View {
        NavigationStack {
            List {
                Section("Quick") {
                    ForEach(quickDays) { option in
                        Button {
                            if let choice = option.choice {
                                TaskActions.push(task, to: choice, in: context)
                            } else {
                                TaskActions.reschedule(task, to: option.date, in: context)
                            }
                            dismiss()
                        } label: {
                            HStack {
                                Text(option.label)
                                Spacer()
                                Text(option.detail).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Section("Pick a date") {
                    Toggle("Include time", isOn: $includeTime)
                    DatePicker("Date", selection: $customDate,
                               displayedComponents: includeTime ? [.date, .hourAndMinute] : [.date])
                        .datePickerStyle(.graphical)
                        .tint(Theme.accentStrong)  // white on accent is unreadable: today's selected day
                    Button("Move to this date") {
                        if includeTime {
                            let original = task.dueDate
                            TaskActions.setDue(task, date: customDate, hasTime: true, in: context)
                            if task.reminderDate == nil || (task.reminderDate ?? .distantPast) < Date() {
                                task.reminderDate = customDate > Date() ? customDate : nil
                            }
                            TaskActions.noteDueChange(task, from: original, in: context)
                            TaskActions.touch(task, in: context)
                        } else {
                            TaskActions.reschedule(task, to: customDate, in: context)
                        }
                        dismiss()
                    }
                }
                if task.dueDate != nil {
                    Section {
                        Button("Remove due date", role: .destructive) {
                            TaskActions.setDue(task, date: nil, hasTime: false, in: context)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle("Reschedule")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .onAppear {
                customDate = task.dueDate ?? Date()
                includeTime = task.hasDueTime
            }
        }
    }

    struct QuickDay: Identifiable {
        let label: String
        let date: Date
        var detail: String
        /// Set for the shared quick choices ("Later today" moves the time, not the day).
        var choice: QuickDate? = nil
        var id: String { label }
    }

    /// Later today (timed tasks), Today, Tomorrow, Next shift (when it isn't tomorrow), In 2 days, Next week.
    private var quickDays: [QuickDay] {
        let cal = Calendar.current
        let now = Date()
        let today = cal.startOfDay(for: now)
        let inTwo = cal.date(byAdding: .day, value: 2, to: today) ?? today
        var days: [QuickDay] = [QuickDay(label: "Today", date: today, detail: RelativeDateText.mediumDate(today, calendar: cal))]
        for choice in TaskActions.pushChoices(for: task, now: now) {
            let row = QuickDay(label: choice.title, date: choice.date, detail: choice.detail, choice: choice)
            if choice.kind == .laterToday {
                days.insert(row, at: 0)
            } else {
                if choice.kind == .nextWeek {
                    days.append(QuickDay(label: "In 2 days", date: inTwo, detail: RelativeDateText.mediumDate(inTwo, calendar: cal)))
                }
                days.append(row)
            }
        }
        return days
    }
}

/// Asks "Stop repeating?" for the task Home's long-press menu picked. Lives on the root view so the
/// question survives the menu closing.
struct StopRepeatingDialog: ViewModifier {
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router

    private var task: TaskItem? {
        guard let id = router.stopRepeatingTask else { return nil }
        return TaskActions.task(with: id, in: context)
    }

    func body(content: Content) -> some View {
        content.confirmationDialog(
            "Stop repeating “\(task?.title ?? "this task")”?",
            isPresented: Binding(get: { router.stopRepeatingTask != nil }, set: { if !$0 { router.stopRepeatingTask = nil } }),
            titleVisibility: .visible
        ) {
            if let task, let series = RecurrenceService.activeSeries(of: task, in: context) {
                Button("Stop repeating") { stop(series, task: task, deletingThisOne: false) }
                Button("Stop and delete this one too", role: .destructive) { stop(series, task: task, deletingThisOne: true) }
            }
        } message: {
            Text("No more copies are made, and the upcoming ones you haven't started are removed. Finished ones and their history are kept.")
        }
    }

    private func stop(_ series: RecurrenceSeries, task: TaskItem, deletingThisOne: Bool) {
        RecurrenceService.stop(series, keeping: task.id, in: context)
        if deletingThisOne {
            PhotoStore.deleteAll(for: task.id)
            TaskActions.delete(task, in: context)
        }
        NotificationService.shared.requestResync()
        router.stopRepeatingTask = nil
        router.showToast(deletingThisOne ? "Stopped repeating and deleted" : "Stopped repeating")
    }
}
