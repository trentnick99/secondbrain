import SwiftUI
import SecondBrainCore

/// End of the shift: tap what each person finished. What's left can carry to the next day's plan
/// and, if you like, to your tasks, so it isn't lost. Someone who left early is still here with what
/// they didn't finish; a piece someone took over is asked about once, with whoever has it now.
struct CloseOutSheet: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("closeOutCarriesToPlan", store: AppGroup.defaults) private var carryToPlan = true
    @AppStorage("closeOutAddsTasks", store: AppGroup.defaults) private var addTasks = false
    @State private var done: [UUID: Set<String>]
    let plan: TeamDayPlan
    let nextDayTitle: String
    let onSave: (_ finished: [UUID: [String]], _ carryToPlan: Bool, _ addTasks: Bool) -> Void
    /// Who's asked about, and their pieces (worked out once).
    private let people: [RosterEntry]
    private let pieces: [UUID: [String]]

    init(plan: TeamDayPlan, nextDayTitle: String,
         onSave: @escaping (_ finished: [UUID: [String]], _ carryToPlan: Bool, _ addTasks: Bool) -> Void) {
        self.plan = plan
        self.nextDayTitle = nextDayTitle
        self.onSave = onSave
        let people = plan.peopleToTrack
        var pieces: [UUID: [String]] = [:]
        var marked: [UUID: Set<String>] = [:]
        for person in people {
            let tracked = plan.trackedPieces(for: person)
            pieces[person.id] = tracked
            marked[person.id] = Set(person.finishedParts.map { $0.lowercased() })
                .intersection(tracked.map { $0.lowercased() })
        }
        self.people = people
        self.pieces = pieces
        _done = State(initialValue: marked)
    }

    private func parts(_ person: RosterEntry) -> [String] { pieces[person.id] ?? [] }

    private func isDone(_ part: String, _ person: RosterEntry) -> Bool {
        done[person.id, default: []].contains(part.lowercased())
    }

    private var left: [(part: String, person: String)] {
        people.flatMap { person in
            parts(person).filter { !isDone($0, person) }.map { (part: $0, person: person.name) }
        }
    }

    /// "Dana Lee · Left 7:30 PM" for someone who left early.
    private func header(_ person: RosterEntry) -> String {
        person.leftText.map { "\(person.name) · \($0)" } ?? person.name
    }

    var body: some View {
        NavigationStack {
            Form {
                if people.count > 1 {
                    Section {
                        Button(everyoneDone ? "Clear all" : "Everyone's all done") {
                            setEveryone(done: !everyoneDone)
                        }
                        .accessibilityIdentifier("closeOutEveryone")
                    } footer: {
                        Text("Then tap off anything that didn't get finished.")
                    }
                }
                ForEach(people) { person in
                    personSection(person)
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
                        for person in people {
                            finished[person.id] = parts(person).filter { isDone($0, person) }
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

    private func personSection(_ person: RosterEntry) -> some View {
        let list = parts(person)
        let allDone = list.allSatisfy { isDone($0, person) }
        let passed = plan.handedOff(person)
        return Section {
            FlowLayout(spacing: 8) {
                ForEach(list, id: \.self) { part in
                    Chip(title: isDone(part, person) ? "✓ " + part : part, isSelected: isDone(part, person)) {
                        toggle(part, person)
                    }
                    .accessibilityIdentifier("closeOutPiece-\(person.name)-\(part)")
                }
            }
            .padding(.vertical, 4)
            Button(allDone ? "Not all done" : "All done") {
                done[person.id] = allDone ? [] : Set(list.map { $0.lowercased() })
            }
            .accessibilityIdentifier("closeOutAll-\(person.name)")
        } header: {
            Text(header(person))
        } footer: {
            if !passed.isEmpty {
                Text("Taken over by someone else: " + passed.joined(separator: ", ") + ". Asked about with them.")
            }
        }
    }

    private var everyoneDone: Bool {
        people.allSatisfy { person in parts(person).allSatisfy { isDone($0, person) } }
    }

    private func setEveryone(done on: Bool) {
        for person in people {
            done[person.id] = on ? Set(parts(person).map { $0.lowercased() }) : []
        }
    }

    private func toggle(_ part: String, _ person: RosterEntry) {
        var set = done[person.id, default: []]
        let key = part.lowercased()
        if set.contains(key) { set.remove(key) } else { set.insert(key) }
        done[person.id] = set
    }
}
