import SwiftUI
import SecondBrainCore

/// The Planner's teams. They start from your role (Stock 1 and CAP 2 for a stocking coach, the GM
/// departments for a GM coach, and so on); add, rename, reorder or remove them to fit your store.
struct PlannerTeamsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var teams: [PlannerTeam] = PlannerTeamsStore.teams()
    @State private var isCustom = PlannerTeamsStore.isCustom()
    @State private var editing: TeamDraft?
    @State private var confirmReset = false
    private let role = AppSettings.userRole

    private struct TeamDraft: Identifiable {
        var team: PlannerTeam
        let isNew: Bool
        var id: String { team.id }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(teams) { team in
                        Button { editing = TeamDraft(team: team, isNew: false) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(team.name).font(.body.weight(.semibold)).foregroundStyle(Color.primary)
                                Text([team.note, team.hours.title, team.area.isEmpty ? "" : StoreAreas.shortName(team.area)]
                                    .filter { !$0.isEmpty }.joined(separator: " · "))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("plannerTeam-\(team.name)")
                    }
                    .onDelete { offsets in
                        guard teams.count - offsets.count >= 1 else { return }
                        teams.remove(atOffsets: offsets)
                        save()
                    }
                    .onMove { from, to in
                        teams.move(fromOffsets: from, toOffset: to)
                        save()
                    }
                    Button {
                        editing = TeamDraft(team: PlannerTeam(id: PlannerTeam.newID(), name: "", hours: .day,
                                                              area: role?.primaryArea ?? ""), isNew: true)
                    } label: {
                        Label("Add a team", systemImage: "plus.circle.fill")
                    }
                    .accessibilityIdentifier("plannerAddTeam")
                } header: {
                    Text(role.map { "Teams · \($0.title)" } ?? "Teams")
                } footer: {
                    Text(isCustom
                         ? "These are your own teams. Removing a team hides its day plans; they're removed after 14 days like any other."
                         : "These come from your role in Settings, and change if you change your role. Edit them to make them your own.")
                }

                if isCustom {
                    Section {
                        Button("Use the teams for my role") { confirmReset = true }
                            .accessibilityIdentifier("plannerResetTeams")
                    } footer: {
                        Text(teamsForRoleSummary)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Teams")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                        .accessibilityIdentifier("plannerTeamsDone")
                }
                if teams.count > 1 {
                    ToolbarItem(placement: .topBarLeading) { EditButton() }
                }
            }
            .sheet(item: $editing) { draft in
                PlannerTeamEditor(team: draft.team, isNew: draft.isNew) { saved in
                    if let index = teams.firstIndex(where: { $0.id == saved.id }) {
                        teams[index] = saved
                    } else {
                        teams.append(saved)
                    }
                    save()
                }
            }
            .confirmationDialog("Use the teams for your role?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Use the teams for my role") {
                    PlannerTeamsStore.reset()
                    teams = PlannerTeamsStore.teams()
                    isCustom = false
                }
            } message: {
                Text("Your own teams are replaced. Day plans for Stock 1, CAP 2 and the other built-in teams come back with them; plans for teams you made yourself are hidden and removed after 14 days.")
            }
        }
    }

    private var teamsForRoleSummary: String {
        let names = PlannerTeam.defaults(for: role).map(\.name)
        return "For \(role?.title ?? "no role set"): \(names.joined(separator: ", "))."
    }

    private func save() {
        PlannerTeamsStore.save(teams)
        isCustom = true
        PlannerSync.plansChanged()
    }
}

/// One team: its name, a second line, when it works and its area.
struct PlannerTeamEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var team: PlannerTeam
    let isNew: Bool
    let onSave: (PlannerTeam) -> Void

    init(team: PlannerTeam, isNew: Bool, onSave: @escaping (PlannerTeam) -> Void) {
        _team = State(initialValue: team)
        self.isNew = isNew
        self.onSave = onSave
    }

    private var areaChoices: [String] {
        var areas = StoreAreas.all
        if !team.area.isEmpty, !areas.contains(team.area) { areas.append(team.area) }
        return areas
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name, like Produce or Toys", text: $team.name)
                        .textInputAutocapitalization(.words)
                        .accessibilityIdentifier("plannerTeamName")
                    TextField("Second line (optional)", text: $team.note)
                }
                Section {
                    Picker("Works", selection: $team.hours) {
                        ForEach(TeamHours.allCases) { Text($0.title).tag($0) }
                    }
                    Picker("Area", selection: $team.area) {
                        Text("None").tag("")
                        ForEach(areaChoices, id: \.self) { Text($0).tag($0) }
                    }
                } footer: {
                    Text("When the team works helps read a schedule screenshot that leaves off AM and PM. The area is given to people you add to Associates from this team when their job title doesn't say.")
                }
            }
            .navigationTitle(isNew ? "Add a team" : "Edit team")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        var saved = team
                        saved.name = saved.name.trimmingCharacters(in: .whitespacesAndNewlines)
                        saved.note = saved.note.trimmingCharacters(in: .whitespacesAndNewlines)
                        onSave(saved)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(team.name.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("plannerTeamSave")
                }
            }
        }
    }
}
