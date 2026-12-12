import SwiftUI
import UIKit
import UniformTypeIdentifiers
import SecondBrainCore

/// Copy from another day of this team: people and their shift times, assignments, and time blocks.
/// Nothing already set on this day is changed, except the time blocks if you copy them.
struct CopyDaySheet: View {
    @Environment(\.dismiss) private var dismiss
    let plan: TeamDayPlan
    let teamName: String
    let onCopy: (_ source: TeamDayPlan, _ people: Bool, _ assignments: Bool, _ blocks: Bool) -> Void
    private let days: [TeamDayPlan]
    private let sameDayLastWeek: String?
    @State private var chosen: String?
    @State private var people: Bool
    @State private var assignments = true
    @State private var blocks: Bool

    init(plan: TeamDayPlan, teamName: String, history: [TeamDayPlan],
         onCopy: @escaping (_ source: TeamDayPlan, _ people: Bool, _ assignments: Bool, _ blocks: Bool) -> Void) {
        self.plan = plan
        self.teamName = teamName
        self.onCopy = onCopy
        let calendar = Calendar.current
        let lastWeek = TeamDayPlan.date(fromKey: plan.day, calendar: calendar)
            .flatMap { calendar.date(byAdding: .day, value: -7, to: $0) }
            .map { TeamDayPlan.dayKey($0, calendar: calendar) }
        sameDayLastWeek = lastWeek
        days = history.filter { $0.day != plan.day && (!$0.people.isEmpty || !$0.blocks.isEmpty) }
            .sorted { a, b in
                if a.day == lastWeek { return true }
                if b.day == lastWeek { return false }
                return a.day > b.day
            }
        _chosen = State(initialValue: days.first?.day)
        _people = State(initialValue: plan.people.isEmpty)
        _blocks = State(initialValue: plan.blocks.isEmpty)
    }

    private func title(_ key: String) -> String {
        guard let date = TeamDayPlan.date(fromKey: key, calendar: .current) else { return key }
        return date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
    }

    var body: some View {
        NavigationStack {
            Form {
                if days.isEmpty {
                    Section {
                        Text("No other days of \(teamName) to copy from yet. Days are kept for 14 days.")
                    }
                } else {
                    Section {
                        ForEach(days, id: \.key) { day in
                            Button { chosen = day.day } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(title(day.day) + (day.day == sameDayLastWeek ? " · same day last week" : ""))
                                            .foregroundStyle(Color.primary)
                                        Text("\(day.working.count) working · \(day.assigned.count) with assignments · \(day.blocks.count) time blocks")
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if chosen == day.day {
                                        Image(systemName: "checkmark").foregroundStyle(Theme.accent)
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("copyDay-\(day.day)")
                        }
                    } header: {
                        Text("Copy from")
                    }
                    Section {
                        Toggle("People and shift times", isOn: $people)
                        Toggle("Assignments", isOn: $assignments)
                        Toggle("Time blocks and areas", isOn: $blocks)
                    } footer: {
                        Text("People not on this day yet are added with that day's times. Assignments go to anyone here without one, matched by name. Time blocks replace this day's, with areas for people working both days.")
                    }
                }
            }
            .navigationTitle("Copy a day")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Copy") {
                        if let source = days.first(where: { $0.day == chosen }) {
                            onCopy(source, people, assignments, blocks)
                        }
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(chosen == nil || !(people || assignments || blocks))
                    .accessibilityIdentifier("copyDayConfirm")
                }
            }
        }
    }
}

/// The next seven days for each team: how many are working, call-offs, days that look short next
/// to the team's usual headcount, and jobs below the team's coverage goals. Tap a team on a day to plan it.
struct WeekView: View {
    @Environment(\.dismiss) private var dismiss
    let teams: [PlannerTeam]
    let start: Date
    let onPick: (_ day: Date, _ teamID: String?) -> Void

    var body: some View {
        let goals = CoverageGoalsStore.load()
        let week = WeekOverview.build(teams: teams, plans: TeamPlanStore.all(), start: start, calendar: .current, goals: goals)
        NavigationStack {
            List {
                ForEach(week) { day in
                    Section {
                        ForEach(day.cells) { cell in
                            Button {
                                onPick(day.date, cell.teamID)
                                dismiss()
                            } label: {
                                cellLabel(cell)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("week-\(day.key)-\(cell.name)")
                        }
                    } header: {
                        Text(day.date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                    }
                }
                Section {
                } footer: {
                    Text(footerText(hasGoals: !goals.isEmpty))
                }
            }
            .navigationTitle("Week")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }

    private func cellLabel(_ cell: WeekOverview.Cell) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(cell.name).foregroundStyle(Color.primary)
                Spacer()
                if cell.planned {
                    if cell.isShort {
                        Text("Short").font(.caption.weight(.bold)).foregroundStyle(Theme.warning)
                    }
                    Text("\(cell.working) working" + (cell.calledOff > 0 ? " · \(cell.calledOff) off" : ""))
                        .font(.subheadline).monospacedDigit()
                        .foregroundStyle(cell.isShort ? Theme.warning : Color.secondary)
                } else {
                    Text("Not planned yet").font(.subheadline).foregroundStyle(.tertiary)
                }
            }
            if !cell.goalGaps.isEmpty {
                Label("Below goal: " + cell.goalGaps.map(\.shortText).joined(separator: ", "), systemImage: "person.2.slash")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.warning)
            }
        }
        .contentShape(Rectangle())
    }

    private func footerText(hasGoals: Bool) -> String {
        var text = "Short means fewer than about 80% of the people the team usually has, from the last two weeks."
        if hasGoals {
            text += " Below goal counts the people planned in each job (call-offs left out) against More › Coverage goals."
        }
        return text + " Import more days from the Planner to fill this in."
    }
}

/// Every team on one day: headcount, call-offs, things to look at and whether it's closed out.
struct AllTeamsView: View {
    @Environment(\.dismiss) private var dismiss
    let teams: [PlannerTeam]
    let day: Date
    let keyTasks: [JobKeyTasks]
    var skills = CrossTraining()
    let onPick: (_ teamID: String) -> Void

    var body: some View {
        let key = TeamDayPlan.dayKey(day, calendar: .current)
        let plans = TeamPlanStore.all()
        let goals = CoverageGoalsStore.load()
        let rows = teams.map { team in
            (team: team, summary: summary(for: plans.first { $0.day == key && $0.team == team.team } ?? TeamDayPlan(day: key, team: team.team),
                                          goals: goals.goals(for: team.id)))
        }
        let working = rows.reduce(0) { $0 + $1.summary.working }
        NavigationStack {
            List {
                Section {
                    ForEach(rows, id: \.team.id) { row in
                        Button {
                            onPick(row.team.id)
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(row.team.name).font(.body.weight(.semibold)).foregroundStyle(Color.primary)
                                    Spacer()
                                    if row.summary.closedOut {
                                        Label("Closed out", systemImage: "checkmark.circle.fill")
                                            .font(.caption.weight(.semibold)).foregroundStyle(Theme.success)
                                    }
                                }
                                Text(detail(row.summary)).font(.subheadline).foregroundStyle(.secondary)
                                if let first = row.summary.warnings.first {
                                    Text(first.text + (row.summary.warnings.count > 1 ? " · +\(row.summary.warnings.count - 1) more" : ""))
                                        .font(.caption).foregroundStyle(Theme.warning)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("allTeams-\(row.team.name)")
                    }
                } header: {
                    Text("\(working) working across \(rows.filter { $0.summary.planned }.count) of \(rows.count) teams")
                }
            }
            .navigationTitle(day.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }

    /// The team's day, with who's still there now (someone who left early counts as gone once it's past their time).
    private func summary(for plan: TeamDayPlan, goals: [CoverageGoal]) -> TeamDaySummary {
        plan.summary(keyTasks: keyTasks, skills: skills, goals: goals, at: plan.minute(at: Date(), calendar: .current))
    }

    private func detail(_ summary: TeamDaySummary) -> String {
        guard summary.planned else { return summary.carried > 0 ? "Not planned yet · \(summary.carried) left from earlier" : "Not planned yet" }
        var parts = ["\(summary.working) working"]
        if summary.calledOff > 0 { parts.append("\(summary.calledOff) called off") }
        if summary.carried > 0 { parts.append("\(summary.carried) left from earlier") }
        if !summary.closedOut, let progress = summary.progress.text { parts.append(progress) }
        return parts.joined(separator: " · ")
    }
}

/// The day's plan as a one-page PDF (more pages if it's long) to post in the backroom or hand to
/// team leads. Made on the iPhone when you share it.
struct PlanPrintout: Transferable {
    let plan: TeamDayPlan
    let teamName: String
    let dateTitle: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .pdf) { printout in
            PlanPDF.render(plan: printout.plan, teamName: printout.teamName, dateTitle: printout.dateTitle)
        }
        .suggestedFileName { "\($0.teamName) \($0.plan.day).pdf" }
    }
}

enum PlanPDF {
    static func render(plan: TeamDayPlan, teamName: String, dateTitle: String) -> Data {
        let page = CGRect(x: 0, y: 0, width: 612, height: 792)   // US Letter
        let margin: CGFloat = 40
        let width = page.width - margin * 2
        let renderer = UIGraphicsPDFRenderer(bounds: page)
        return renderer.pdfData { ctx in
            var y: CGFloat = 0
            func newPage() {
                ctx.beginPage()
                y = margin
            }
            func draw(_ text: String, font: UIFont, color: UIColor = .black, indent: CGFloat = 0, after: CGFloat = 4) {
                let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
                let box = CGRect(x: margin + indent, y: 0, width: width - indent, height: .greatestFiniteMagnitude)
                let height = ceil((text as NSString).boundingRect(with: box.size, options: [.usesLineFragmentOrigin], attributes: attributes, context: nil).height)
                if y + height > page.height - margin { newPage() }
                (text as NSString).draw(with: CGRect(x: box.minX, y: y, width: box.width, height: height),
                                        options: [.usesLineFragmentOrigin], attributes: attributes, context: nil)
                y += height + after
            }
            func heading(_ text: String) {
                y += 10
                draw(text.uppercased(), font: .systemFont(ofSize: 11, weight: .bold), color: .darkGray, after: 6)
            }

            newPage()
            draw("\(teamName) · \(dateTitle)", font: .systemFont(ofSize: 22, weight: .bold), after: 2)
            var counts = "\(plan.working.count) working"
            if !plan.calledOffPeople.isEmpty { counts += " · \(plan.calledOffPeople.count) called off" }
            draw(counts, font: .systemFont(ofSize: 12), color: .darkGray, after: 8)

            if !plan.working.isEmpty {
                heading("Who's on what")
                for person in plan.working {
                    var line = "\(person.name)   \(person.shiftText)"
                    if let lunch = person.lunchText { line += " · \(lunch.lowercased())" }
                    if let job = person.jobText { line += " · \(job)" }
                    if let left = person.leftText { line += " · \(left.lowercased())" }
                    draw(line, font: .systemFont(ofSize: 12, weight: .semibold), after: 1)
                    var doing = person.assignmentText ?? "No assignment yet"
                    if plan.isClosedOut, person.assignmentText != nil {
                        let passed = plan.handedOff(person).map { $0.lowercased() }
                        let left = person.unfinishedParts.filter { !passed.contains($0.lowercased()) }
                        doing += left.isEmpty ? "  ✓ all done" : "  · not finished: " + left.joined(separator: ", ")
                    }
                    draw(doing, font: .systemFont(ofSize: 12), color: .darkGray, indent: 14, after: 6)
                }
            }

            if !plan.blocks.isEmpty {
                heading("The day")
                for block in plan.orderedBlocks {
                    draw("\(PlanTime.range(block.start, block.end))  \(block.displayTitle)", font: .systemFont(ofSize: 12, weight: .semibold), after: 2)
                    for person in plan.onShift(during: block) {
                        if let area = plan.area(for: person.id, in: block) ?? plan.dayAssignment(for: person.id, in: block) {
                            draw("\(person.name): \(area)", font: .systemFont(ofSize: 11), color: .darkGray, indent: 14, after: 1)
                        }
                    }
                    y += 5
                }
            }

            if !plan.carryOver.isEmpty {
                heading("Left from earlier")
                for item in plan.carryOver {
                    draw("\(item.text) (\(item.person))", font: .systemFont(ofSize: 12), after: 2)
                }
            }
        }
    }
}
