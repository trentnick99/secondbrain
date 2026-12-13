import SwiftData
import SwiftUI
import SecondBrainCore

/// Tasks › Select: act on several tasks at once. Every action asks first, shows the date it will use,
/// calls out safety items (and offers to leave them where they are when pushing work later), and
/// offers Undo afterwards.
struct TaskSelectionBar: View {
    /// The open tasks that are selected, in the order they're listed.
    let selected: [TaskItem]
    /// Every open task on screen, for Select all.
    let selectable: [TaskItem]
    @Binding var selection: Set<UUID>
    /// Called after an action runs, to leave Select.
    var onFinished: () -> Void

    @Environment(\.modelContext) private var context
    @State private var pending: BulkAction?
    @State private var showDatePicker = false
    @State private var pickedDate = Date()
    /// The day picked in the date sheet, asked about once the sheet has closed.
    @State private var stagedDay: Date?

    enum BulkAction: Identifiable {
        case complete
        case move(day: Date, label: String)
        case archive

        var id: String {
            switch self {
            case .complete: return "complete"
            case .move(let day, _): return "move-\(day.timeIntervalSince1970)"
            case .archive: return "archive"
            }
        }
    }

    private var safetyItems: [TaskItem] { selected.filter { TaskActions.isSafety($0) } }
    private var allSelected: Bool { !selectable.isEmpty && selected.count == selectable.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            buttons
        }
        .padding(.trailing, 72)   // room for the + button that floats over Tasks
        .padding(.horizontal)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.bar)
        .confirmationDialog(dialogTitle, isPresented: isAsking, titleVisibility: .visible, presenting: pending) { action in
            dialogButtons(action)
        } message: { action in
            Text(dialogMessage(action))
        }
        .sheet(isPresented: $showDatePicker, onDismiss: askAboutStagedDay) { datePickerSheet }
    }

    private var header: some View {
        HStack {
            Text(selected.isEmpty ? "Tap tasks to select them" : "\(selected.count) selected")
                .font(.subheadline.weight(.semibold))
                .accessibilityIdentifier("taskSelectionCount")
            Spacer()
            Button(allSelected ? "Select none" : "Select all") {
                selection = allSelected ? [] : Set(selectable.map(\.id))
            }
            .font(.subheadline)
            .disabled(selectable.isEmpty)
        }
    }

    private var buttons: some View {
        HStack(spacing: 10) {
            Button { pending = .complete } label: {
                Label("Complete", systemImage: "checkmark.circle").frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.floorProminent)
            .accessibilityIdentifier("bulkCompleteButton")
            moveMenu
            moreMenu
        }
        .disabled(selected.isEmpty)
    }

    private var moveMenu: some View {
        Menu {
            Button("Due today · \(RelativeDateText.mediumDate(Date(), calendar: .current))") {
                pending = .move(day: Calendar.current.startOfDay(for: Date()), label: "today")
            }
            ForEach(TaskActions.pushChoices(for: nil)) { choice in
                Button(choice.label) { pending = .move(day: choice.date, label: RelativeDateText.mediumDate(choice.date, calendar: .current)) }
            }
            Divider()
            Button { showDatePicker = true } label: { Label("Pick a date…", systemImage: "calendar") }
        } label: {
            Label("Move", systemImage: "calendar").frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.bordered)
        .accessibilityIdentifier("bulkMoveMenu")
    }

    private var moreMenu: some View {
        Menu {
            Section("Priority") {
                ForEach([TaskPriority.critical, .high, .normal]) { priority in
                    Button(priority.title) { setPriority(priority) }
                }
            }
            Button { pending = .archive } label: { Label("Archive…", systemImage: "archivebox") }
        } label: {
            Image(systemName: "ellipsis").frame(width: 44, height: 44)
        }
        .buttonStyle(.bordered)
        .accessibilityLabel("More actions")
    }

    private var datePickerSheet: some View {
        NavigationStack {
            DatePicker("Move to", selection: $pickedDate, in: Calendar.current.startOfDay(for: Date())..., displayedComponents: [.date])
                .datePickerStyle(.graphical)
                .tint(Theme.accentStrong)  // white on accent is unreadable: today's selected day
                .padding()
                .navigationTitle("Move \(selected.count) to…")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showDatePicker = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Next") {
                            stagedDay = Calendar.current.startOfDay(for: pickedDate)
                            showDatePicker = false
                        }
                    }
                }
        }
        .presentationDetents([.medium, .large])
    }

    // MARK: Confirmation

    private func askAboutStagedDay() {
        guard let day = stagedDay else { return }
        stagedDay = nil
        pending = .move(day: day, label: RelativeDateText.mediumDate(day, calendar: .current))
    }

    private var isAsking: Binding<Bool> {
        Binding(get: { pending != nil }, set: { if !$0 { pending = nil } })
    }

    private var dialogTitle: String {
        let count = selected.count
        let noun = count == 1 ? "task" : "tasks"
        switch pending {
        case .complete: return "Complete \(count) \(noun)?"
        case .move(_, let label): return label == "today" ? "Make \(count) \(noun) due today?" : "Move \(count) \(noun) to \(label)?"
        case .archive: return "Archive \(count) \(noun)?"
        case nil: return ""
        }
    }

    @ViewBuilder
    private func dialogButtons(_ action: BulkAction) -> some View {
        let count = selected.count
        let safety = safetyItems.count
        switch action {
        case .complete:
            Button("Complete \(count)") { complete() }
        case .move(let day, _):
            if isLater(day) && safety > 0 && safety < count {
                Button("Move \(count - safety), keep safety items") { move(to: day, includingSafety: false) }
                Button("Move all \(count), safety items too") { move(to: day, includingSafety: true) }
            } else {
                Button("Move \(count)") { move(to: day, includingSafety: true) }
            }
        case .archive:
            Button("Archive \(count)", role: .destructive) { archive() }
        }
        Button("Cancel", role: .cancel) {}
    }

    private func dialogMessage(_ action: BulkAction) -> String {
        let names = safetyItems.prefix(3).map { "“\($0.displayTitle)”" }.joined(separator: ", ")
        let safetyNote = safetyItems.isEmpty ? "" :
            " Includes \(safetyItems.count) safety item\(safetyItems.count == 1 ? "" : "s"): \(names)\(safetyItems.count > 3 ? "…" : "")."
        switch action {
        case .complete:
            return "You can undo right after." + (safetyItems.isEmpty ? "" : safetyNote + " Make sure they're really handled.")
        case .move(let day, _):
            let base = "Each keeps its time of day."
            return isLater(day) ? base + safetyNote : base
        case .archive:
            return "They move to Archived with their history. Nothing is deleted." + safetyNote
        }
    }

    /// Pushing to a later day is what safety items are protected from; pulling into today isn't.
    private func isLater(_ day: Date) -> Bool {
        day >= Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: Date())) ?? Date()
    }

    // MARK: Actions

    private func complete() {
        let tasks = selected
        let before = TaskUndo.capture(tasks)
        let done = TaskActions.complete(tasks, in: context)
        finish(done > 0 ? "Completed \(done)" : nil, before)
    }

    private func move(to day: Date, includingSafety: Bool) {
        let tasks = includingSafety ? selected : selected.filter { !TaskActions.isSafety($0) }
        let before = TaskUndo.capture(tasks)
        let moved = TaskActions.move(tasks, to: day, in: context)
        let kept = selected.count - tasks.count
        var message = "Moved \(moved) to \(RelativeDateText.mediumDate(day, calendar: .current))"
        if kept > 0 { message += " · \(kept) safety kept" }
        finish(moved > 0 ? message : nil, before)
    }

    private func archive() {
        let tasks = selected
        let before = TaskUndo.capture(tasks)
        let archived = TaskActions.archive(tasks, in: context)
        finish(archived > 0 ? "Archived \(archived)" : nil, before)
    }

    private func setPriority(_ priority: TaskPriority) {
        let tasks = selected.filter { $0.priority != priority }
        guard !tasks.isEmpty else { onFinished(); return }
        let before = TaskUndo.capture(tasks)
        TaskActions.setPriority(tasks, priority, in: context)
        finish("Set \(tasks.count) to \(priority.title)", before)
    }

    private func finish(_ message: String?, _ before: [TaskUndoState]) {
        onFinished()
        if let message { UndoCenter.shared.show(message, states: before) }
    }
}
