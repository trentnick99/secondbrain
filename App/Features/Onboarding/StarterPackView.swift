import SwiftData
import SwiftUI
import SecondBrainCore

/// Starter packs by area: ready-made key tasks by job and a few routines, shown first with
/// checkboxes. Only what you confirm is added, and nothing you already have is added twice.
/// Opened from the welcome steps (after you pick a role) and from Settings › Your role.
struct StarterPackView: View {
    @Environment(\.modelContext) private var context
    @AppStorage(SettingsKey.userRole, store: AppGroup.defaults) private var roleJSON = ""
    @State private var area: String
    /// "job|task" keys you unticked. Key tasks start ticked.
    @State private var skipped: Set<String> = []
    /// Routine ids you ticked. Routines start unticked, since they repeat on their own.
    @State private var pickedRoutines: Set<String> = []
    @State private var lists: [JobKeyTasks] = []
    @State private var routineTitles: [String] = []
    @State private var addedRoutineIDs: Set<String> = []
    @State private var confirming = false
    @State private var lastResult: StarterPackApplier.Result?

    init(area: String? = nil) {
        let start = area.flatMap { StarterPacks.pack(for: $0)?.area }
            ?? StarterPacks.packs(for: AppSettings.userRole).first?.area
            ?? StarterPacks.all[0].area
        _area = State(initialValue: start)
    }

    private var role: UserRole? { RoleStorage.decode(roleJSON) }
    private var storeRole: StoreRole { role?.role ?? .coach }
    private var pack: StarterPack { StarterPacks.pack(for: area) ?? StarterPacks.all[0] }
    private var yourAreas: Set<String> { Set(StarterPacks.packs(for: role).map(\.area)) }

    var body: some View {
        List {
            areaSection
            ForEach(pack.jobs) { job in
                jobSection(job)
            }
            routinesSection
            addSection
        }
        .navigationTitle("Starter pack")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: load)
        .onChange(of: area) { _, _ in lastResult = nil }
        .confirmationDialog("Add from the \(pack.title) starter pack?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Add to Coach Spark", action: apply)
                .accessibilityIdentifier("starterPackConfirm")
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(confirmMessage)
        }
    }

    // MARK: Sections

    private var areaSection: some View {
        Section {
            Picker("Area", selection: $area) {
                ForEach(StarterPacks.all) { item in
                    Text(yourAreas.contains(item.area) ? "\(item.title) (yours)" : item.title).tag(item.area)
                }
            }
            .accessibilityIdentifier("starterPackArea")
        } footer: {
            Text(pack.summary + " " + StarterPacks.disclaimer)
        }
    }

    private func jobSection(_ job: StarterJob) -> some View {
        let missing = Set(StarterPacks.missingTasks(job, in: lists).map(StarterPacks.normalizedTask))
        return Section {
            ForEach(job.tasks, id: \.self) { task in
                taskRow(job, task, have: !missing.contains(StarterPacks.normalizedTask(task)))
            }
        } header: {
            Text(job.teamName.map { "\(job.job) · \($0)" } ?? job.job)
        } footer: {
            if job.id == pack.jobs.first?.id {
                Text("★ Every day: the Planner warns you when no one has it.")
            }
        }
    }

    private func taskRow(_ job: StarterJob, _ task: String, have: Bool) -> some View {
        let key = taskKey(job, task)
        let isOn = !have && !skipped.contains(key)
        return Button {
            if skipped.contains(key) { skipped.remove(key) } else { skipped.insert(key) }
        } label: {
            checkRow(title: task, subtitle: nil, isOn: isOn, have: have, star: job.isEveryDay(task))
        }
        .buttonStyle(.plain)
        .disabled(have)
        .accessibilityValue(stateText(isOn: isOn, have: have))
        .accessibilityIdentifier("starterTask-\(job.job)-\(task)")
    }

    private var routinesSection: some View {
        let routines = pack.routines(for: storeRole)
        let missing = Set(missingRoutines.map(\.id))
        return Section {
            ForEach(routines) { routine in
                routineRow(routine, have: !missing.contains(routine.id))
            }
        } header: {
            Text("Routines")
        } footer: {
            Text("Routines repeat on their own, so tick only the ones you'll do. Stop or change one any time from the task itself or Tasks › ⋯ › Recurring.")
        }
    }

    private func routineRow(_ routine: RoutineSuggestion, have: Bool) -> some View {
        let isOn = !have && pickedRoutines.contains(routine.id)
        return Button {
            if pickedRoutines.contains(routine.id) { pickedRoutines.remove(routine.id) } else { pickedRoutines.insert(routine.id) }
        } label: {
            checkRow(title: routine.title, subtitle: routine.scheduleText, isOn: isOn, have: have, star: false)
        }
        .buttonStyle(.plain)
        .disabled(have)
        .accessibilityValue(stateText(isOn: isOn, have: have))
        .accessibilityIdentifier("starterRoutine-\(routine.id)")
    }

    private var addSection: some View {
        Section {
            Button {
                confirming = true
            } label: {
                Text(addTitle)
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .disabled(chosenTaskCount + chosenRoutines.count == 0)
            .accessibilityIdentifier("starterPackAdd")
            if let lastResult {
                Label(lastResult.summary, systemImage: "checkmark.circle.fill")
                    .foregroundStyle(Theme.success)
                    .accessibilityIdentifier("starterPackResult")
                if lastResult.addedTasks > 0 {
                    Button("Undo key tasks") { undo(lastResult) }
                        .accessibilityIdentifier("starterPackUndo")
                }
            }
        } footer: {
            Text("Key tasks go to Planner › More › Key tasks by job, where you can rename, reorder or delete them, and give people a job.")
        }
    }

    /// Read out (and checked by UI tests) as the row's value.
    private func stateText(isOn: Bool, have: Bool) -> String {
        have ? "Already added" : (isOn ? "Selected" : "Not selected")
    }

    private func checkRow(title: String, subtitle: String?, isOn: Bool, have: Bool, star: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: have ? "checkmark.circle" : (isOn ? "checkmark.circle.fill" : "circle"))
                .font(.title3)
                .foregroundStyle(isOn ? Theme.accent : Color.secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(have ? Color.secondary : Color.primary)
                if let subtitle {
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }
            }
            if star {
                Image(systemName: "star.fill").font(.caption2).foregroundStyle(Theme.warning)
                    .accessibilityLabel("Every day")
            }
            Spacer(minLength: 8)
            if have {
                Text("Already added").font(.caption).foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
        .contentShape(Rectangle())
    }

    // MARK: What's picked

    private func taskKey(_ job: StarterJob, _ task: String) -> String {
        job.id + "|" + StarterPacks.normalizedTask(task)
    }

    private var chosenJobs: [StarterJob] {
        pack.jobs.map { job in
            job.keeping(StarterPacks.missingTasks(job, in: lists).filter { !skipped.contains(taskKey(job, $0)) })
        }
    }

    private var chosenTaskCount: Int { chosenJobs.reduce(0) { $0 + $1.tasks.count } }

    private var missingRoutines: [RoutineSuggestion] {
        StarterPacks.missingRoutines(pack.routines(for: storeRole), existingTitles: routineTitles, addedIDs: addedRoutineIDs)
    }

    private var chosenRoutines: [RoutineSuggestion] {
        missingRoutines.filter { pickedRoutines.contains($0.id) }
    }

    private var addTitle: String {
        let tasks = chosenTaskCount, routines = chosenRoutines.count
        if tasks + routines == 0 { return "Nothing new to add" }
        var parts: [String] = []
        if tasks > 0 { parts.append("\(tasks) key task\(tasks == 1 ? "" : "s")") }
        if routines > 0 { parts.append("\(routines) routine\(routines == 1 ? "" : "s")") }
        return "Add " + parts.joined(separator: " and ")
    }

    private var confirmMessage: String {
        var lines: [String] = []
        let jobs = chosenJobs.filter { !$0.tasks.isEmpty }
        if chosenTaskCount > 0 {
            lines.append("• \(chosenTaskCount) key task\(chosenTaskCount == 1 ? "" : "s") for \(jobs.map(\.job).joined(separator: ", ")), in Key tasks by job.")
        }
        for routine in chosenRoutines {
            lines.append("• \(routine.title) (\(routine.scheduleText.lowercased())), as a recurring task.")
        }
        lines.append("Nothing you already have is added twice.")
        return lines.joined(separator: "\n")
    }

    // MARK: Actions

    private func load() {
        lists = JobKeyTasksStore.all()
        routineTitles = StarterPackApplier.routineTitles(in: context)
        addedRoutineIDs = StarterPackApplier.addedRoutineIDs()
    }

    private func apply() {
        let routines = chosenRoutines
        let result = StarterPackApplier.apply(jobs: chosenJobs, routines: routines, in: context)
        pickedRoutines.subtract(routines.map(\.id))
        lastResult = result
        load()
    }

    private func undo(_ result: StarterPackApplier.Result) {
        StarterPackApplier.undoKeyTasks(result)
        lastResult = nil
        load()
    }
}
