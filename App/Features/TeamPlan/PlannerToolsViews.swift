import SwiftUI
import SecondBrainCore

/// Mid-shift check-in: tap each piece to mark it done (✓) or behind (!). Behind pieces show in
/// Heads up so you can move people; the close-out starts from what's marked here. Someone who left
/// early is still listed (mark what they got done), less anything someone else took over.
struct CheckInSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var marks: [UUID: [String: PieceStatus]]
    let plan: TeamDayPlan
    let onSave: ([UUID: [String: PieceStatus]]) -> Void

    init(plan: TeamDayPlan, onSave: @escaping ([UUID: [String: PieceStatus]]) -> Void) {
        self.plan = plan
        self.onSave = onSave
        var start: [UUID: [String: PieceStatus]] = [:]
        for person in plan.peopleToTrack {
            var row: [String: PieceStatus] = [:]
            for part in plan.trackedPieces(for: person) { row[part] = person.status(of: part) }
            start[person.id] = row
        }
        _marks = State(initialValue: start)
    }

    /// "Dana Lee · Left 7:30 PM" for someone who left early.
    private func header(_ person: RosterEntry) -> String {
        person.leftText.map { "\(person.name) · \($0)" } ?? person.name
    }

    private func status(_ part: String, _ person: RosterEntry) -> PieceStatus {
        marks[person.id]?[part] ?? .open
    }

    private var behindCount: Int { marks.values.reduce(0) { $0 + $1.values.filter { $0 == .behind }.count } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                } footer: {
                    Text("Tap a piece once for done, again for behind, and again to clear it.")
                }
                ForEach(plan.peopleToTrack) { person in
                    Section {
                        FlowLayout(spacing: 8) {
                            ForEach(plan.trackedPieces(for: person), id: \.self) { part in
                                let current = status(part, person)
                                Chip(title: label(part, current), isSelected: current != .open) {
                                    marks[person.id, default: [:]][part] = current.next
                                }
                                .accessibilityIdentifier("checkInPiece-\(person.name)-\(part)")
                                .accessibilityValue(current == .open ? "Not marked" : current == .done ? "Done" : "Behind")
                            }
                        }
                        .padding(.vertical, 4)
                    } header: {
                        Text(header(person))
                    }
                }
            }
            .navigationTitle("Check in")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(marks)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("checkInSave")
                }
            }
            .safeAreaInset(edge: .bottom) {
                if behindCount > 0 {
                    Label("\(behindCount) behind", systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.warning)
                        .padding(8)
                        .background(.regularMaterial, in: Capsule())
                        .padding(.bottom, 8)
                }
            }
        }
    }

    private func label(_ part: String, _ status: PieceStatus) -> String {
        switch status {
        case .open: return part
        case .done: return "✓ " + part
        case .behind: return "! " + part
        }
    }
}

/// Plan the day: suggested assignments for everyone working without one, to check and change
/// before anything is saved.
struct PlanDaySheet: View {
    struct Row: Identifiable {
        let id: UUID
        let name: String
        var text: String
        let reasons: [String]
        var include = true
    }

    @Environment(\.dismiss) private var dismiss
    @State private var rows: [Row]
    let alreadySet: Int
    let onApply: ([UUID: String]) -> Void

    init(proposals: [AssignmentProposal], alreadySet: Int, onApply: @escaping ([UUID: String]) -> Void) {
        _rows = State(initialValue: proposals.map { Row(id: $0.personID, name: $0.name, text: $0.text, reasons: $0.reasons) })
        self.alreadySet = alreadySet
        self.onApply = onApply
    }

    private var chosen: [UUID: String] {
        var result: [UUID: String] = [:]
        for row in rows where row.include {
            let text = RosterEntry(name: "", start: 0, end: 1, assignment: row.text).assignmentText
            if let text { result[row.id] = text }
        }
        return result
    }

    var body: some View {
        NavigationStack {
            Form {
                if rows.isEmpty {
                    Section {
                        Text(alreadySet > 0
                             ? "Everyone working already has an assignment."
                             : "Nothing to suggest yet. Add who's working, give people jobs, and add key tasks for those jobs under More › Key tasks by job.")
                    }
                } else {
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
                                    .accessibilityLabel(row.include ? "Will be given" : "Won't be given")
                                    Text(row.name).font(.body.weight(.semibold))
                                }
                                TextField("Assignment", text: $row.text, axis: .vertical)
                                    .lineLimit(1...3)
                                    .foregroundStyle(Theme.blue)
                                    .accessibilityIdentifier("planDay-\(row.name)")
                                Text(row.reasons.joined(separator: " · "))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 2)
                        }
                    } header: {
                        Text("Suggested")
                    } footer: {
                        Text((alreadySet > 0 ? "\(alreadySet) already with an assignment aren't changed. " : "")
                             + "Suggestions come from what people had last time, your starred key tasks and each job's key tasks. Nothing is saved until you tap Give.")
                    }
                }
            }
            .navigationTitle("Plan the day")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Give \(chosen.count)") {
                        onApply(chosen)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(chosen.isEmpty)
                    .accessibilityIdentifier("planDayApply")
                }
            }
        }
    }
}

/// Everyone's shift across the day as bars, with lunches, and how many are on the floor each hour.
struct CoverageTimelineView: View {
    @Environment(\.dismiss) private var dismiss
    let plan: TeamDayPlan
    let title: String

    var body: some View {
        let timeline = CoverageTimeline(plan: plan)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if timeline.rows.isEmpty {
                        Text("Add who's working to see the day.").foregroundStyle(.secondary).padding()
                    } else {
                        bars(timeline)
                        counts(timeline)
                        if let thin = timeline.thinnest {
                            Label("Thinnest at \(PlanTime.text(thin.minute)): \(thin.onFloor) on the floor", systemImage: "exclamationmark.triangle")
                                .font(.subheadline)
                                .foregroundStyle(Theme.warning)
                        }
                        HStack(spacing: 14) {
                            legend(Theme.accent, "On shift")
                            legend(Theme.warning.opacity(0.8), "Lunch")
                            if timeline.rows.contains(where: { $0.leftAt != nil }) {
                                legend(Color.secondary.opacity(0.3), "Left early")
                            }
                        }
                        .font(.caption)
                    }
                }
                .padding()
            }
            .background(Theme.background)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }

    private let nameWidth: CGFloat = 96

    private func bars(_ timeline: CoverageTimeline) -> some View {
        let span = CGFloat(max(timeline.end - timeline.start, 60))
        return VStack(alignment: .leading, spacing: 8) {
            // Hour marks.
            HStack(spacing: 0) {
                Color.clear.frame(width: nameWidth, height: 1)
                GeometryReader { geo in
                    ForEach(timeline.hours.filter { ($0.minute - timeline.start) % 120 == 0 }) { hour in
                        Text(PlanTime.text(hour.minute).replacingOccurrences(of: ":00", with: ""))
                            .font(.caption2).foregroundStyle(.secondary).fixedSize()
                            .position(x: geo.size.width * CGFloat(hour.minute - timeline.start) / span, y: 6)
                    }
                }
                .frame(height: 14)
            }
            ForEach(timeline.rows) { row in
                HStack(spacing: 0) {
                    Text(PlannerNow.shortName(row.name)).font(.caption).lineLimit(1).frame(width: nameWidth, alignment: .leading)
                    GeometryReader { geo in
                        let w = geo.size.width
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.secondary.opacity(0.12))
                            // The rest of the shift of someone who left early, faded.
                            if let shiftEnd = row.shiftEnd, shiftEnd > row.end {
                                Capsule().fill(Color.secondary.opacity(0.3))
                                    .frame(width: w * CGFloat(shiftEnd - row.start) / span)
                                    .offset(x: w * CGFloat(row.start - timeline.start) / span)
                            }
                            Capsule().fill(Theme.accent)
                                .frame(width: w * CGFloat(row.end - row.start) / span)
                                .offset(x: w * CGFloat(row.start - timeline.start) / span)
                            if let lunch = row.lunchStart, let lunchEnd = row.lunchEnd {
                                Rectangle().fill(Theme.warning.opacity(0.8))
                                    .frame(width: w * CGFloat(lunchEnd - lunch) / span)
                                    .offset(x: w * CGFloat(lunch - timeline.start) / span)
                            }
                        }
                    }
                    .frame(height: 14)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(rowLabel(row))
            }
        }
    }

    /// "Dana Lee, 2:00–11:00 PM, lunch at 6:00 PM, left at 7:30 PM".
    private func rowLabel(_ row: CoverageTimeline.Row) -> String {
        var text = "\(row.name), \(PlanTime.range(row.start, row.shiftEnd ?? row.end))"
        if let lunch = row.lunchStart { text += ", lunch at \(PlanTime.text(lunch))" }
        if let left = row.leftAt { text += ", left at \(PlanTime.text(left))" }
        return text
    }

    private func counts(_ timeline: CoverageTimeline) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("On the floor each hour").font(.subheadline.weight(.semibold))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(timeline.hours) { hour in
                        VStack(spacing: 2) {
                            Text("\(hour.onFloor)").font(.callout.weight(.bold)).monospacedDigit()
                                .foregroundStyle(hour.minute == timeline.thinnest?.minute ? Theme.warning : Color.primary)
                            Text(PlanTime.text(hour.minute).replacingOccurrences(of: ":00", with: ""))
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                        .frame(minWidth: 40)
                        .padding(.vertical, 6)
                        .background(Theme.surfaceRaised, in: RoundedRectangle(cornerRadius: 8))
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .accessibilityIdentifier("timelineCounts")
    }

    private func legend(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text).foregroundStyle(.secondary)
        }
    }
}

/// Day templates: apply one to this day, or delete ones you don't need.
struct TemplatesSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var templates: [DayTemplate] = DayTemplatesStore.all()
    @State private var replaceBlocks = false
    let plan: TeamDayPlan
    let teamName: String
    let onApply: (DayTemplate, Bool) -> Void

    private var forThisTeam: [DayTemplate] {
        templates.filter { $0.team == nil || $0.team == plan.team.rawValue }
    }

    var body: some View {
        NavigationStack {
            List {
                if forThisTeam.isEmpty {
                    Section {
                        Text("No templates for \(teamName) yet. Plan a day the way you like it, then use More › Save as a template.")
                    }
                } else {
                    Section {
                        ForEach(forThisTeam) { template in
                            Button {
                                onApply(template, replaceBlocks)
                                dismiss()
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(template.name).font(.body.weight(.semibold)).foregroundStyle(Color.primary)
                                    Text(template.summary).font(.caption).foregroundStyle(.secondary)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("template-\(template.name)")
                        }
                        .onDelete { offsets in
                            let ids = offsets.map { forThisTeam[$0].id }
                            templates.removeAll { ids.contains($0.id) }
                            DayTemplatesStore.save(templates)
                        }
                    } header: {
                        Text("Apply to this day")
                    } footer: {
                        Text("Assignments go to people working without one, by job; someone who had one of them last time gets that one. Swipe left to delete a template.")
                    }
                    if !plan.blocks.isEmpty {
                        Section {
                            Toggle("Replace this day's time blocks", isOn: $replaceBlocks)
                        } footer: {
                            Text("Off: this day keeps its own time blocks and only assignments are added.")
                        }
                    }
                }
            }
            .navigationTitle("Templates")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
