import SwiftUI
import SecondBrainCore

/// After a call-off: who picks up each piece of their assignment. Suggestions come from Who can run
/// what, who's had the piece lately and who has the least; change or clear any before Give.
/// Their own assignment is kept, so it's back if they come in after all.
struct CoverCallOffSheet: View {
    struct Row: Identifiable {
        let piece: String
        var personID: UUID?
        let suggestedID: UUID
        let reason: String
        var id: String { piece.lowercased() }
    }

    @Environment(\.dismiss) private var dismiss
    @State private var rows: [Row]
    let name: String
    let people: [RosterEntry]
    let onGive: ([(piece: String, personID: UUID)]) -> Void

    init(name: String, suggestions: [CoverSuggestion], people: [RosterEntry],
         onGive: @escaping ([(piece: String, personID: UUID)]) -> Void) {
        _rows = State(initialValue: suggestions.map {
            Row(piece: $0.piece, personID: $0.personID, suggestedID: $0.personID, reason: $0.reason)
        })
        self.name = name
        self.people = people
        self.onGive = onGive
    }

    private var chosen: [(piece: String, personID: UUID)] {
        rows.compactMap { row in row.personID.map { (piece: row.piece, personID: $0) } }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach($rows) { $row in
                        VStack(alignment: .leading, spacing: 4) {
                            Picker(selection: $row.personID) {
                                Text("No one").tag(UUID?.none)
                                ForEach(people) { person in
                                    Text(person.name).tag(UUID?.some(person.id))
                                }
                            } label: {
                                Text(row.piece).font(.body.weight(.semibold))
                            }
                            .pickerStyle(.menu)
                            .accessibilityIdentifier("coverPiece-\(row.piece)")
                            if row.personID == row.suggestedID {
                                Text(row.reason).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    Text("\(name)'s work")
                } footer: {
                    Text("Each piece is added to that person's assignment. Nothing changes until you tap Give. \(name) keeps theirs, so it's back if they come in after all.")
                }
            }
            .navigationTitle("Cover the call-off")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Not now") { dismiss() }
                        .accessibilityIdentifier("coverNotNow")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Give \(chosen.count)") {
                        onGive(chosen)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(chosen.isEmpty)
                    .accessibilityIdentifier("coverGive")
                }
            }
        }
    }
}

/// One task to several people at once, like Zone at the end of the night or Throw truck for the
/// whole crew. It's added to each person's assignment; anyone who has it already is left as is.
struct GiveToSeveralSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var task = ""
    @State private var picked: Set<UUID> = []
    let people: [RosterEntry]
    let suggestions: [String]
    let onGive: (_ task: String, _ people: [UUID]) -> Void

    private var pieces: [String] { RosterEntry.parts(of: task) }

    /// Picked people who'd get something new.
    private var getting: [UUID] {
        people.filter { person in picked.contains(person.id) && !hasAll(person) }.map(\.id)
    }

    private func hasAll(_ person: RosterEntry) -> Bool {
        !pieces.isEmpty && pieces.allSatisfy { RosterEntry.contains($0, in: person.assignment) }
    }

    var body: some View {
        NavigationStack {
            Form {
                taskSection
                peopleSection
            }
            .navigationTitle("Give a task to several")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Give to \(getting.count)") {
                        onGive(pieces.joined(separator: " / "), getting)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(pieces.isEmpty || getting.isEmpty)
                    .accessibilityIdentifier("giveSeveralApply")
                }
            }
        }
    }

    private var taskSection: some View {
        Section {
            TextField("Like Zone or Throw truck", text: $task)
                .textInputAutocapitalization(.sentences)
                .accessibilityIdentifier("giveSeveralTask")
            if !suggestions.isEmpty {
                FlowLayout(spacing: 8) {
                    ForEach(suggestions, id: \.self) { piece in
                        Chip(title: piece, isSelected: RosterEntry.contains(piece, in: task)) {
                            task = RosterEntry.toggling(piece, in: task)
                        }
                        .accessibilityIdentifier("giveSeveralChip-\(piece)")
                    }
                }
                .padding(.vertical, 4)
            }
        } header: {
            Text("Task")
        }
    }

    private var peopleSection: some View {
        Section {
            ForEach(people) { person in
                Button { toggle(person.id) } label: { personRow(person) }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("giveSeveralPerson-\(person.name)")
            }
        } header: {
            HStack {
                Text("Give to")
                Spacer()
                Button(picked.count == people.count ? "None" : "Everyone") {
                    picked = picked.count == people.count ? [] : Set(people.map(\.id))
                }
                .font(.caption.weight(.semibold))
                .textCase(nil)
                .accessibilityIdentifier("giveSeveralEveryone")
            }
        } footer: {
            Text("It's added to each person's assignment for the day. Anyone who has it already is left as is.")
        }
    }

    private func personRow(_ person: RosterEntry) -> some View {
        HStack {
            Image(systemName: picked.contains(person.id) ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(picked.contains(person.id) ? Theme.accent : Color.secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(person.name).foregroundStyle(Color.primary)
                Text(person.assignmentText ?? "No assignment yet").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if hasAll(person) {
                Text("Has it").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(picked.contains(person.id) ? .isSelected : [])
    }

    private func toggle(_ id: UUID) {
        if picked.contains(id) { picked.remove(id) } else { picked.insert(id) }
    }
}
