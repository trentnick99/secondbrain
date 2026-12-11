import SwiftUI
import SecondBrainCore

/// People read from a roster or schedule screenshot of any area, to check before they go on the
/// Associates list with their job title as the role and the area it belongs to. Nothing is added
/// until you tap Add, and the picture isn't kept.
struct AssociateImportSheet: View {
    struct Row: Identifiable {
        let id = UUID()
        var include: Bool
        var name: String
        var job: String
    }

    @Environment(\.dismiss) private var dismiss
    @State private var rows: [Row]
    @State private var area: String
    /// Names already in Associates, matched the way adding them is (capitals, dots and a middle
    /// initial don't matter). Checked as you edit a name, not just when the screen opens.
    private let known: Set<String>
    let onAdd: ([(name: String, job: String?)], String?) -> Void

    init(people: [ImportedPerson], existingNames: [String], defaultArea: String,
         onAdd: @escaping ([(name: String, job: String?)], String?) -> Void) {
        known = Set(existingNames.map(AssociateMatch.key))
        _rows = State(initialValue: people.map { person in
            Row(include: true, name: person.name, job: person.job ?? "")
        })
        _area = State(initialValue: defaultArea)
        self.onAdd = onAdd
    }

    private var chosen: [(name: String, job: String?)] {
        rows.filter { $0.include && !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }
            .map { (name: $0.name.trimmingCharacters(in: .whitespacesAndNewlines),
                    job: $0.job.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0.job) }
    }

    private func isAlreadyThere(_ row: Row) -> Bool { known.contains(AssociateMatch.key(row.name)) }

    private var newCount: Int { rows.filter { $0.include && !isAlreadyThere($0) }.count }

    var body: some View {
        NavigationStack {
            Form {
                if rows.isEmpty {
                    Section {
                        Text("No names were found. Try a screenshot of a roster or schedule where each name has its job title under it.")
                    }
                } else {
                    Section {
                        Picker("Area when the title doesn't say", selection: $area) {
                            Text("None").tag("")
                            ForEach(StoreAreas.all, id: \.self) { Text($0).tag($0) }
                        }
                        .accessibilityIdentifier("associateImportArea")
                    } footer: {
                        Text("Each person's area comes from their job title: Produce TA is Fresh, GM TL is GM, Cashier is Front End. TA is grouped with Associates, TL with Team Leads and Coach with Coaches.")
                    }
                    Section {
                        ForEach($rows) { $row in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Button { row.include.toggle() } label: {
                                        Image(systemName: row.include ? "checkmark.circle.fill" : "circle")
                                            .font(.title3)
                                            .foregroundStyle(row.include ? Theme.accent : Color.secondary)
                                    }
                                    .buttonStyle(.borderless)
                                    .accessibilityLabel(row.include ? "Will be added" : "Won't be added")
                                    TextField("Name", text: $row.name)
                                        .textInputAutocapitalization(.words)
                                        .autocorrectionDisabled()
                                }
                                HStack(spacing: 6) {
                                    Image(systemName: "briefcase").font(.caption).foregroundStyle(.secondary)
                                        .accessibilityHidden(true)
                                    TextField("Job title", text: $row.job)
                                        .font(.subheadline)
                                        .textInputAutocapitalization(.words)
                                        .autocorrectionDisabled()
                                }
                                Text(details(row))
                                    .font(.caption)
                                    .foregroundStyle(isAlreadyThere(row) ? Theme.warning : Color.secondary)
                            }
                            .padding(.vertical, 2)
                        }
                    } header: {
                        Text("\(rows.count) found")
                    } footer: {
                        Text("Check each name and title. Nothing is added until you tap Add. Someone already in Associates isn't added twice, and a role or area you've set isn't changed. Only names, job titles and areas are added; the picture isn't kept.")
                    }
                }
            }
            .navigationTitle("Check the people")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(newCount > 0 ? "Add \(newCount)" : "Add") {
                        onAdd(chosen, area.isEmpty ? nil : area)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(chosen.isEmpty)
                    .accessibilityIdentifier("associateImportAdd")
                }
            }
        }
    }

    /// "Team Lead · Fresh", or "Already in Associates".
    private func details(_ row: Row) -> String {
        let group = StoreRole.infer(from: row.job)?.title ?? "No role"
        let rowArea = StoreAreas.area(forTitle: row.job) ?? (area.isEmpty ? nil : area)
        let text = [group, rowArea.map(StoreAreas.shortName)].compactMap { $0 }.joined(separator: " · ")
        return isAlreadyThere(row) ? "Already in Associates · \(text)" : text
    }
}
