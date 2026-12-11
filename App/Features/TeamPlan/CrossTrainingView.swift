import SwiftUI
import SecondBrainCore

/// Who can run what: for each person, tap the jobs they can run. Job skills only, as a yes per job:
/// no dates, notes or reasons. Plan the day and covering a call-off suggest people who can run a
/// job, and Heads up says when no one working can. Saved as you tap.
struct CrossTrainingView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var skills: CrossTraining
    @State private var search = ""
    /// Worked out once, so a job doesn't jump off the list when its last mark is taken off.
    private let jobs: [String]
    private let teamPeople: [String]
    private let lastJob: [String: String]
    let teamName: String
    let plan: TeamDayPlan

    /// `history` is this team's plans; `plan` is the day you're on.
    init(teamName: String, plan: TeamDayPlan, history: [TeamDayPlan], keyTasks: [JobKeyTasks]) {
        let board = CrossTrainingStore.load()
        let plans = history.filter { $0.day != plan.day } + [plan]
        _skills = State(initialValue: board)
        self.teamName = teamName
        self.plan = plan
        jobs = CrossTraining.jobChoices(keyTasks: keyTasks, plans: plans, skills: board)
        teamPeople = CrossTraining.people(in: plans)
        var last: [String: String] = [:]
        for day in plans.sorted(by: { $0.day > $1.day }) {
            for person in day.people {
                let key = AssociateMatch.key(person.name)
                if last[key] == nil, let job = person.jobText { last[key] = job }
            }
        }
        lastJob = last
    }

    /// Working on the day you're on first, then the rest of the team by name.
    private var teamRows: [String] {
        let todayKeys = plan.working.map { AssociateMatch.key($0.name) }
        let today = plan.working.map(\.name)
        let rest = teamPeople.filter { !todayKeys.contains(AssociateMatch.key($0)) }
        return filtered(today + rest)
    }

    /// People on the board who aren't on this team's plans lately.
    private var otherRows: [String] {
        let known = Set(teamPeople.map { AssociateMatch.key($0) } + plan.people.map { AssociateMatch.key($0.name) })
        return filtered(skills.everyone.map(\.name).filter { !known.contains(AssociateMatch.key($0)) })
    }

    private func filtered(_ names: [String]) -> [String] {
        let wanted = search.trimmingCharacters(in: .whitespaces).lowercased()
        guard !wanted.isEmpty else { return names }
        return names.filter { $0.lowercased().contains(wanted) }
    }

    var body: some View {
        NavigationStack {
            List {
                introSection
                if jobs.isEmpty || (teamRows.isEmpty && otherRows.isEmpty) {
                    emptySection
                } else {
                    if !teamRows.isEmpty {
                        Section {
                            ForEach(teamRows, id: \.self) { name in row(name) }
                        } header: {
                            Text(teamName)
                        }
                    }
                    if !otherRows.isEmpty {
                        Section {
                            ForEach(otherRows, id: \.self) { name in row(name) }
                        } header: {
                            Text("Others on the board")
                        }
                    }
                    byJobSection
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .searchable(text: $search, prompt: "Find someone")
            .navigationTitle("Who can run what")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                        .accessibilityIdentifier("canRunDone")
                }
            }
        }
    }

    private var introSection: some View {
        Section {
        } footer: {
            Text("Tap each job a person can run. Job skills only: no dates or notes. Plan the day and covering a call-off suggest people who can run the job, and Heads up tells you when no one working can. People with nothing marked are left alone.")
        }
    }

    private var emptySection: some View {
        Section {
            Text(jobs.isEmpty
                 ? "Give people a job when you tap them, or add jobs under Key tasks by job. Then mark who can run each one here."
                 : (search.isEmpty ? "Add who's working first." : "No one by that name."))
                .foregroundStyle(.secondary)
        }
    }

    private func row(_ name: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(name).font(.body.weight(.semibold))
                Spacer(minLength: 8)
                if let note = note(for: name) {
                    Text(note).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            FlowLayout(spacing: 8) {
                ForEach(jobs, id: \.self) { job in
                    chip(name, job)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func chip(_ name: String, _ job: String) -> some View {
        let on = skills.canRun(name, job: job)
        return Chip(title: job, systemImage: on ? "checkmark" : nil, isSelected: on) {
            skills.set(name, job: job, canRun: !on)
            CrossTrainingStore.save(skills)
        }
        .accessibilityLabel("\(name) can run \(job)")
        .accessibilityIdentifier("canRun-\(name)-\(job)")
        .accessibilityValue(on ? "Marked" : "Not marked")
    }

    /// "Working as Stocking 2 TA" on the day you're on, or the job they had last.
    private func note(for name: String) -> String? {
        let key = AssociateMatch.key(name)
        if let today = plan.working.first(where: { AssociateMatch.key($0.name) == key }) {
            return today.jobText.map { "Working as \($0)" } ?? "Working"
        }
        return lastJob[key]
    }

    /// Each job and who can run it, so you can see where only one person can.
    @ViewBuilder
    private var byJobSection: some View {
        let rows = jobs.map { (job: $0, names: skills.names(whoCanRun: $0)) }.filter { !$0.names.isEmpty }
        if !rows.isEmpty && search.isEmpty {
            Section {
                ForEach(rows, id: \.job) { item in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(item.job).font(.subheadline.weight(.semibold))
                            Spacer()
                            Text(item.names.count == 1 ? "Only 1" : "\(item.names.count) can run")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(item.names.count == 1 ? Theme.warning : Color.secondary)
                        }
                        Text(item.names.joined(separator: ", ")).font(.caption).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            } header: {
                Text("By job")
            } footer: {
                Text("A job only one person can run is a good one to cross-train someone on.")
            }
        }
    }
}
