import SwiftUI
import SecondBrainCore

/// Your start-of-shift steps (Settings › Display › Start-of-shift steps, or Home's card › ⋯ › Edit
/// steps…): rename a step, hide the built-in ones you don't use, reorder, and add your own, with a
/// few suggestions for your area. Built-in steps keep ticking themselves; your own are ticked by hand
/// on Home, the widget or the Watch. Up to eight steps show.
struct ShiftStepsEditorView: View {
    /// Shown in a sheet from Home, with a Done button.
    var showsDone = false
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.shiftStartSteps, store: AppGroup.defaults) private var json = ""
    @AppStorage(SettingsKey.userRole, store: AppGroup.defaults) private var roleJSON = ""
    @State private var newStep = ""
    /// Why the last change couldn't be made (full, already there), shown under the add field.
    @State private var message: String?
    @State private var renaming: ShiftStart.StepEntry?
    @State private var renameText = ""
    @State private var deleting: ShiftStart.StepEntry?
    @State private var confirmReset = false

    private var list: ShiftStart.StepList { ShiftStart.StepList.decode(json) }
    private var role: UserRole? { RoleStorage.decode(roleJSON) }

    var body: some View {
        List {
            stepsSection
            addSection
            suggestionsSection
            resetSection
        }
        .navigationTitle("Start-of-shift steps")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbarContent }
        .alert("Rename step", isPresented: renameBinding, presenting: renaming) { entry in
            renameActions(entry)
        } message: { entry in
            Text(entry.isCustom ? "You tick this one by hand." : "It still ticks itself when Coach Spark can tell.")
        }
        .confirmationDialog(deleteTitle, isPresented: deleteBinding, titleVisibility: .visible, presenting: deleting) { entry in
            Button("Delete step", role: .destructive) {
                var copy = list
                copy.remove(entry.id)
                save(copy)
            }
            .accessibilityIdentifier("shiftStepsDeleteConfirm")
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("It comes off the card on Home, the widget and your Watch.")
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: showsDone ? .topBarLeading : .topBarTrailing) {
            EditButton()
                .accessibilityIdentifier("shiftStepsReorder")
        }
        if showsDone {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
        }
    }

    // MARK: Sections

    private var stepsSection: some View {
        Section {
            ForEach(list.entries) { entry in
                row(entry)
                    .deleteDisabled(!entry.isCustom)
            }
            .onMove { from, to in
                var copy = list
                copy.move(fromOffsets: from, toOffset: to)
                save(copy)
            }
            .onDelete { offsets in
                let entries = list.entries
                if let index = offsets.first, entries.indices.contains(index), entries[index].isCustom {
                    deleting = entries[index]
                }
            }
        } header: {
            Text("Your steps · \(list.visible.count) of \(ShiftStart.maxSteps)")
        } footer: {
            Text("Tap a step to rename it, or the eye to hide one you don't use. Tap Edit to drag steps into your order. Built-in steps tick themselves when Coach Spark can tell.")
        }
    }

    private var addSection: some View {
        Section {
            HStack {
                TextField("Add your own, like “Check temp logs”", text: $newStep)
                    .submitLabel(.done)
                    .onSubmit { add(newStep, fromField: true) }
                    .accessibilityIdentifier("shiftStepsNewField")
                Button("Add") { add(newStep, fromField: true) }
                    .buttonStyle(.borderless)
                    .disabled(newStep.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || list.isFull)
                    .accessibilityIdentifier("shiftStepsAddButton")
            }
        } header: {
            Text("Add a step")
        } footer: {
            Text(addFooter)
                .accessibilityIdentifier("shiftStepsAddFooter")
        }
    }

    @ViewBuilder
    private var suggestionsSection: some View {
        let picks = ShiftStart.suggestions(for: role, excluding: list)
        if !picks.isEmpty && !list.isFull {
            Section {
                ForEach(picks, id: \.self) { name in
                    Button { add(name, fromField: false) } label: {
                        Label(name, systemImage: "plus.circle.fill")
                    }
                    .accessibilityHint("Adds this step")
                    .accessibilityIdentifier("shiftStepSuggestion")
                }
            } header: {
                Text(suggestionsTitle)
            }
        }
    }

    @ViewBuilder
    private var resetSection: some View {
        if !list.isStandard {
            Section {
                Button("Go back to the four built-in steps", role: .destructive) { confirmReset = true }
                    .accessibilityIdentifier("shiftStepsReset")
                    .confirmationDialog("Go back to the four built-in steps?", isPresented: $confirmReset, titleVisibility: .visible) {
                        Button("Go back to built-in steps", role: .destructive) { save(.standard) }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("Your own steps are deleted, and hidden or renamed steps go back to how they came.")
                    }
            }
        }
    }

    // MARK: Rows

    private func row(_ entry: ShiftStart.StepEntry) -> some View {
        HStack(spacing: 8) {
            Button { startRename(entry) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.title)
                        .foregroundStyle(entry.hidden ? Color.secondary : Color.primary)
                    Text(detail(entry))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Renames this step")
            .accessibilityIdentifier("shiftStepRow-\(entry.id)")
            if entry.builtIn != nil {
                Button { toggleHidden(entry) } label: {
                    Image(systemName: entry.hidden ? "eye.slash" : "eye")
                        .foregroundStyle(entry.hidden ? Color.secondary : Theme.accent)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(entry.hidden ? "Show \(entry.title)" : "Hide \(entry.title)")
                .accessibilityIdentifier("shiftStepVisibility-\(entry.id)")
            }
        }
    }

    private func detail(_ entry: ShiftStart.StepEntry) -> String {
        guard let step = entry.builtIn else { return "You tick this one" }
        if entry.hidden { return "Hidden" }
        return entry.isRenamed ? "Built-in: \(step.defaultTitle)" : step.autoHint
    }

    @ViewBuilder
    private func renameActions(_ entry: ShiftStart.StepEntry) -> some View {
        TextField("Step name", text: $renameText)
        Button("Save") {
            var copy = list
            copy.rename(entry.id, to: renameText)
            save(copy)
        }
        if entry.isRenamed, let original = entry.builtIn?.defaultTitle {
            Button("Use “\(original)”") {
                var copy = list
                copy.rename(entry.id, to: "")
                save(copy)
            }
        }
        Button("Cancel", role: .cancel) {}
    }

    // MARK: Changes

    private func add(_ name: String, fromField: Bool) {
        var copy = list
        let cleaned = ShiftStart.cleanTitle(name)
        switch copy.add(name) {
        case .added:
            save(copy)
            message = nil
            if fromField { newStep = "" }
        case .duplicate:
            message = "“\(cleaned)” is already on your list."
        case .full:
            message = fullMessage
        case .empty:
            break
        }
    }

    private func toggleHidden(_ entry: ShiftStart.StepEntry) {
        var copy = list
        if copy.setHidden(entry.id, !entry.hidden) {
            save(copy)
            message = nil
        } else {
            message = fullMessage
        }
    }

    private func startRename(_ entry: ShiftStart.StepEntry) {
        renameText = entry.title
        renaming = entry
    }

    private func save(_ list: ShiftStart.StepList) {
        ShiftStepsStore.save(list)
    }

    // MARK: Text and bindings

    private var fullMessage: String {
        "The card holds \(ShiftStart.maxSteps) steps. Hide or delete one to make room."
    }

    private var addFooter: String {
        if let message { return message }
        if list.isFull { return fullMessage }
        return "Your own steps don't tick themselves. Tick them on Home, the widget or your Apple Watch."
    }

    private var suggestionsTitle: String {
        guard let role else { return "Suggested" }
        if role.seesWholeStore { return "Suggested for the store" }
        return role.primaryArea.map { "Suggested for \(StoreAreas.shortName($0))" } ?? "Suggested"
    }

    private var deleteTitle: String {
        deleting.map { "Delete “\($0.title)”?" } ?? "Delete step?"
    }

    private var renameBinding: Binding<Bool> {
        Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })
    }

    private var deleteBinding: Binding<Bool> {
        Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })
    }
}
