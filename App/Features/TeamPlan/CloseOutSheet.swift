import SwiftUI
import SecondBrainCore

/// End of the shift: tap what each person finished. What's left can carry to the next day's plan
/// and, if you like, to your tasks, so it isn't lost.
struct CloseOutSheet: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("closeOutCarriesToPlan", store: AppGroup.defaults) private var carryToPlan = true
    @AppStorage("closeOutAddsTasks", store: AppGroup.defaults) private var addTasks = false
    @State private var done: [UUID: Set<String>]
    let plan: TeamDayPlan
    let nextDayTitle: String
    let onSave: (_ finished: [UUID: [String]], _ carryToPlan: Bool, _ addTasks: Bool) -> Void

    init(plan: TeamDayPlan, nextDayTitle: String,
         onSave: @escaping (_ finished: [UUID: [String]], _ carryToPlan: Bool, _ addTasks: Bool) -> Void) {
        self.plan = plan
        self.nextDayTitle = nextDayTitle
        self.onSave = onSave
        var marked: [UUID: Set<String>] = [:]
        for person in plan.assigned {
            marked[person.id] = Set(person.finishedParts.map { $0.lowercased() })
        }
        _done = State(initialValue: marked)
    }

    private func isDone(_ part: String, _ person: RosterEntry) -> Bool {
        done[person.id, default: []].contains(part.lowercased())
    }

    private var left: [(part: String, person: String)] {
        plan.assigned.flatMap { person in
            RosterEntry.parts(of: person.assignment).filter { !isDone($0, person) }.map { (part: $0, person: person.name) }
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                if plan.assigned.count > 1 {
                    Section {
                        Button(everyoneDone ? "Clear all" : "Everyone's all done") {
                            setEveryone(done: !everyoneDone)
                        }
                        .accessibilityIdentifier("closeOutEveryone")
                    } footer: {
                        Text("Then tap off anything that didn't get finished.")
                    }
                }
                ForEach(plan.assigned) { person in
                    let parts = RosterEntry.parts(of: person.assignment)
                    let allDone = parts.allSatisfy { isDone($0, person) }
                    Section {
                        FlowLayout(spacing: 8) {
                            ForEach(parts, id: \.self) { part in
                                Chip(title: isDone(part, person) ? "✓ " + part : part, isSelected: isDone(part, person)) {
                                    toggle(part, person)
                                }
                                .accessibilityIdentifier("closeOutPiece-\(person.name)-\(part)")
                            }
                        }
                        .padding(.vertical, 4)
                        Button(allDone ? "Not all done" : "All done") {
                            done[person.id] = allDone ? [] : Set(parts.map { $0.lowercased() })
                        }
                        .accessibilityIdentifier("closeOutAll-\(person.name)")
                    } header: {
                        Text(person.name)
                    }
                }

                Section {
                    if left.isEmpty {
                        Label("Everything got done", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(Theme.success)
                    } else {
                        ForEach(Array(left.enumerated()), id: \.offset) { _, item in
                            HStack {
                                Text(item.part)
                                Spacer()
                                Text(item.person).foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    Text(left.isEmpty ? "Not finished" : "Not finished (\(left.count))")
                }

                if !left.isEmpty {
                    Section {
                        Toggle("Carry to \(nextDayTitle)'s plan", isOn: $carryToPlan)
                            .accessibilityIdentifier("closeOutCarry")
                        Toggle("Also add to my tasks", isOn: $addTasks)
                    } footer: {
                        Text("Carried work waits at the top of the next day's plan until you give it to someone or take it off. Tasks are due \(nextDayTitle).")
                    }
                }
            }
            .navigationTitle("Close out the day")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        var finished: [UUID: [String]] = [:]
                        for person in plan.assigned {
                            finished[person.id] = RosterEntry.parts(of: person.assignment).filter { isDone($0, person) }
                        }
                        onSave(finished, carryToPlan, addTasks)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("closeOutSave")
                }
            }
        }
    }

    private var everyoneDone: Bool {
        plan.assigned.allSatisfy { person in RosterEntry.parts(of: person.assignment).allSatisfy { isDone($0, person) } }
    }

    private func setEveryone(done on: Bool) {
        for person in plan.assigned {
            done[person.id] = on ? Set(RosterEntry.parts(of: person.assignment).map { $0.lowercased() }) : []
        }
    }

    private func toggle(_ part: String, _ person: RosterEntry) {
        var set = done[person.id, default: []]
        let key = part.lowercased()
        if set.contains(key) { set.remove(key) } else { set.insert(key) }
        done[person.id] = set
    }
}
