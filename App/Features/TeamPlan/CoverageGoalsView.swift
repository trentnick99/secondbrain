import SwiftUI
import SecondBrainCore

/// Planner › More › Coverage goals: simple minimums for a team, like "Stocking 2 TL: at least 1 every
/// day" or "Unloader TA: at least 3 on Mon, Wed, Fri". Heads up, the week and the cover sheet warn
/// when a day falls short. Goals only warn: nobody's assignment changes. Saved as you go.
struct CoverageGoalsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var goals: [CoverageGoal]
    @State private var editing: GoalDraft?
    let teamID: String
    let teamName: String
    /// Jobs to offer: your key-task jobs, then the jobs on this team's plans.
    let jobs: [String]

    init(teamID: String, teamName: String, jobs: [String]) {
        _goals = State(initialValue: CoverageGoalsStore.goals(for: teamID))
        self.teamID = teamID
        self.teamName = teamName
        self.jobs = jobs
    }

    var body: some View {
        NavigationStack {
            List {
                goalsSection
            }
            .navigationTitle("Coverage goals")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("goalsDone")
                }
            }
            .sheet(item: $editing) { draft in
                CoverageGoalEditor(goal: draft.goal, isNew: draft.isNew, jobs: jobs) { saved in
                    if let index = goals.firstIndex(where: { $0.id == saved.id }) {
                        goals[index] = saved
                    } else {
                        goals.append(saved)
                    }
                    persist()
                } onDelete: {
                    goals.removeAll { $0.id == draft.goal.id }
                    persist()
                }
            }
        }
    }

    private var goalsSection: some View {
        Section {
            if goals.isEmpty {
                Text("No goals for \(teamName) yet. Add the fewest people you need in a job, like 1 Stocking 2 TL every day, or 3 Unloader TAs on truck days.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(goals) { goal in
                Button { editing = GoalDraft(goal: goal, isNew: false) } label: { row(goal) }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("goal-\(goal.job)")
            }
            .onDelete { offsets in
                goals.remove(atOffsets: offsets)
                persist()
            }
            Button {
                editing = GoalDraft(goal: CoverageGoal(job: ""), isNew: true)
            } label: {
                Label("Add a goal", systemImage: "plus.circle")
            }
            .accessibilityIdentifier("goalAdd")
        } header: {
            Text(teamName)
        } footer: {
            Text("Heads up warns when fewer people in a job are working than its goal (call-offs and anyone who left early don't count). The week marks days that look short before they come. Goals only warn: nobody's assignment changes. Swipe left to delete one.")
        }
    }

    private func row(_ goal: CoverageGoal) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(goal.job).font(.body.weight(.semibold)).foregroundStyle(Color.primary)
                Text("At least \(goal.minimum) · " + Self.sentenceCase(goal.daysText))
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary).accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func persist() {
        CoverageGoalsStore.save(goals, for: teamID)
    }

    /// "every day" → "Every day".
    private static func sentenceCase(_ text: String) -> String {
        guard let first = text.first else { return text }
        return String(first).uppercased() + String(text.dropFirst())
    }
}

private struct GoalDraft: Identifiable {
    let goal: CoverageGoal
    let isNew: Bool
    var id: UUID { goal.id }
}

/// One goal: the job, at least how many, and which days (every day unless you pick some).
struct CoverageGoalEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var job: String
    @State private var minimum: Int
    @State private var days: Set<Int>
    @State private var confirmDelete = false
    let goalID: UUID
    let isNew: Bool
    let jobs: [String]
    let onSave: (CoverageGoal) -> Void
    let onDelete: () -> Void

    init(goal: CoverageGoal, isNew: Bool, jobs: [String],
         onSave: @escaping (CoverageGoal) -> Void, onDelete: @escaping () -> Void) {
        _job = State(initialValue: goal.job)
        _minimum = State(initialValue: goal.minimum)
        _days = State(initialValue: Set(goal.weekdays))
        goalID = goal.id
        self.isNew = isNew
        self.jobs = jobs
        self.onSave = onSave
        self.onDelete = onDelete
    }

    private var goal: CoverageGoal {
        CoverageGoal(id: goalID, job: job, minimum: minimum, weekdays: Array(days))
    }

    private var trimmedJob: String { job.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                jobSection
                minimumSection
                daysSection
                if !isNew {
                    Section {
                        Button("Delete goal", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(isNew ? "Add a goal" : "Edit goal")
            .navigationBarTitleDisplayMode(.inline)
            .confirmationDialog("Delete this goal?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    onDelete()
                    dismiss()
                }
            } message: {
                Text(goal.text)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(goal)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(trimmedJob.isEmpty)
                    .accessibilityIdentifier("goalSave")
                }
            }
        }
    }

    private var jobSection: some View {
        Section {
            TextField("Job, like Stocking 2 TL", text: $job)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .accessibilityIdentifier("goalJob")
            if !jobs.isEmpty {
                FlowLayout(spacing: 8) {
                    ForEach(jobs, id: \.self) { choice in
                        Chip(title: choice, isSelected: JobKeyTasks.normalized(choice) == JobKeyTasks.normalized(job)) {
                            job = choice
                        }
                        .accessibilityIdentifier("goalJobChip-\(choice)")
                    }
                }
                .padding(.vertical, 4)
            }
        } header: {
            Text("Job")
        }
    }

    private var minimumSection: some View {
        Section {
            Stepper(value: $minimum, in: 1...30) {
                Text("At least \(minimum) working")
            }
            .accessibilityIdentifier("goalMinimum")
        }
    }

    private var daysSection: some View {
        Section {
            FlowLayout(spacing: 8) {
                Chip(title: "Every day", isSelected: days.isEmpty) { days = [] }
                    .accessibilityIdentifier("goalEveryDay")
                ForEach(CoverageGoal.mondayFirst, id: \.self) { weekday in
                    Chip(title: CoverageGoal.dayNames[weekday - 1], isSelected: days.contains(weekday)) { toggle(weekday) }
                        .accessibilityIdentifier("goalDay-\(weekday)")
                }
            }
            .padding(.vertical, 4)
        } header: {
            Text("Days")
        } footer: {
            Text(trimmedJob.isEmpty ? "Pick or type a job." : goal.text)
        }
    }

    /// Picking all seven days is the same as every day.
    private func toggle(_ weekday: Int) {
        if days.contains(weekday) { days.remove(weekday) } else { days.insert(weekday) }
        if days.count == 7 { days = [] }
    }
}
