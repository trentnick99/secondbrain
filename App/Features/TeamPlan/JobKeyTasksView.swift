import SwiftUI
import SecondBrainCore

/// Key tasks per job, like Stocking 2 TA: Throw truck, Breakdown, Pull. When you give someone with
/// that job an assignment in the Planner, these are the pieces you tap.
struct JobKeyTasksView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var lists: [JobKeyTasks] = []
    @State private var newJob = ""
    @State private var newTasks: [UUID: String] = [:]
    @State private var renaming: JobKeyTasks?
    @State private var renameText = ""
    @State private var deleting: JobKeyTasks?
    @State private var loaded = false
    @FocusState private var focusedJob: UUID?
    /// Opened from someone whose job has no key tasks yet: that job is added and ready to fill.
    var startWith: String?

    /// Jobs people have in your plans that don't have key tasks yet.
    private var suggestedJobs: [String] {
        Array(JobKeyTasks.jobsWithoutLists(in: TeamPlanStore.all(), lists: lists).prefix(4))
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        TextField("New job, like Stocking 2 TA", text: $newJob)
                            .textInputAutocapitalization(.words)
                            .autocorrectionDisabled()
                            .submitLabel(.done)
                            .onSubmit { addJob(newJob) }
                            .accessibilityIdentifier("jobNewName")
                        Button("Add") { addJob(newJob) }
                            .fontWeight(.semibold)
                            .disabled(newJob.trimmingCharacters(in: .whitespaces).isEmpty)
                            .accessibilityIdentifier("jobAdd")
                    }
                    ForEach(suggestedJobs, id: \.self) { job in
                        Button { addJob(job) } label: {
                            Label("Add \(job)", systemImage: "plus.circle")
                        }
                    }
                } header: {
                    Text("Jobs")
                } footer: {
                    Text(lists.isEmpty
                         ? "Add a job for each kind of associate you plan, then the key tasks you hand out for it. When you give someone with that job an assignment, those are the ones you tap."
                         : "Star a key task someone should be on every day; the Planner warns when no one is. Swipe left on a key task to delete it, and tap Edit to change the order.")
                }

                ForEach($lists) { $list in
                    Section {
                        ForEach(list.tasks, id: \.self) { task in
                            HStack {
                                Text(task)
                                Spacer()
                                Button {
                                    if list.isEveryDay(task) {
                                        list.everyDay.removeAll { $0.lowercased() == task.lowercased() }
                                    } else {
                                        list.everyDay.append(task)
                                    }
                                    save()
                                } label: {
                                    Image(systemName: list.isEveryDay(task) ? "star.fill" : "star")
                                        .foregroundStyle(list.isEveryDay(task) ? Theme.warning : Color.secondary)
                                }
                                .buttonStyle(.borderless)
                                .accessibilityLabel(list.isEveryDay(task) ? "\(task), every day" : "\(task), not every day")
                                .accessibilityIdentifier("jobEveryDay-\(task)")
                            }
                        }
                        .onDelete { offsets in
                            let removed = offsets.map { list.tasks[$0].lowercased() }
                            list.tasks.remove(atOffsets: offsets)
                            list.everyDay.removeAll { removed.contains($0.lowercased()) }
                            save()
                        }
                        .onMove { from, to in
                            list.tasks.move(fromOffsets: from, toOffset: to)
                            save()
                        }
                        HStack {
                            TextField("Add a key task", text: taskBinding(list.id))
                                .submitLabel(.done)
                                .focused($focusedJob, equals: list.id)
                                .onSubmit { addTask(to: list.id) }
                                .accessibilityIdentifier("jobNewTask-\(list.job)")
                            Button { addTask(to: list.id) } label: {
                                Image(systemName: "plus.circle.fill").font(.title3)
                            }
                            .buttonStyle(.borderless)
                            .disabled((newTasks[list.id] ?? "").trimmingCharacters(in: .whitespaces).isEmpty)
                            .accessibilityLabel("Add key task")
                        }
                    } header: {
                        HStack {
                            Text(list.job)
                            Spacer()
                            Menu {
                                Button {
                                    renameText = list.job
                                    renaming = list
                                } label: {
                                    Label("Rename", systemImage: "pencil")
                                }
                                Button(role: .destructive) { deleting = list } label: {
                                    Label("Delete job", systemImage: "trash")
                                }
                            } label: {
                                Image(systemName: "ellipsis.circle")
                                    .padding(.vertical, 4)
                                    .padding(.leading, 12)
                            }
                            .accessibilityLabel("Options for \(list.job)")
                        }
                        .textCase(nil)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Key tasks by job")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                        .accessibilityIdentifier("jobDone")
                }
                if lists.contains(where: { $0.tasks.count > 1 }) {
                    ToolbarItem(placement: .topBarLeading) { EditButton() }
                }
            }
            .alert("Rename job", isPresented: renamingBinding) {
                TextField("Job", text: $renameText)
                Button("Save") { rename() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("People with the old name keep it; change their job when you next edit them.")
            }
            .confirmationDialog("Delete \(deleting?.job ?? "this job")?", isPresented: deletingBinding, titleVisibility: .visible) {
                Button("Delete job and its key tasks", role: .destructive) {
                    if let deleting { lists.removeAll { $0.id == deleting.id } }
                    save()
                }
            } message: {
                Text("People keep their job and their assignments for the day.")
            }
            .onAppear(perform: load)
        }
    }

    private var renamingBinding: Binding<Bool> {
        Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })
    }

    private var deletingBinding: Binding<Bool> {
        Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })
    }

    private func taskBinding(_ id: UUID) -> Binding<String> {
        Binding(get: { newTasks[id] ?? "" }, set: { newTasks[id] = $0 })
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        lists = JobKeyTasksStore.all()
        if let startWith, !startWith.trimmingCharacters(in: .whitespaces).isEmpty {
            addJob(startWith)
        }
    }

    private func save() {
        JobKeyTasksStore.save(lists)
    }

    private func addJob(_ job: String) {
        let result = JobKeyTasks.addingJob(job, to: lists)
        guard let id = result.id else { return }
        lists = result.lists
        newJob = ""
        save()
        focusedJob = id
    }

    private func addTask(to id: UUID) {
        guard let index = lists.firstIndex(where: { $0.id == id }) else { return }
        let updated = JobKeyTasks.adding(newTasks[id] ?? "", to: lists[index].tasks)
        newTasks[id] = ""
        guard updated != lists[index].tasks else { return }
        lists[index].tasks = updated
        save()
        focusedJob = id
    }

    private func rename() {
        guard let renaming, let index = lists.firstIndex(where: { $0.id == renaming.id }) else { return }
        let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let other = JobKeyTasks.list(for: trimmed, in: lists), other.id != renaming.id { return }
        lists[index].job = trimmed
        save()
    }
}
