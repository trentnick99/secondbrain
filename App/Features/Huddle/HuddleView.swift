import SwiftUI
import SwiftData
import SecondBrainCore

/// A 5-minute huddle built from today: safety, yesterday, today's top three, who's on what from the
/// Planner, shout-outs, questions.
/// Read it from the phone or share it. Shout-outs go into the shout-out log only after you check
/// them and tap Save; closing with shout-outs you haven't saved asks first.
struct HuddleView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @Query private var tasks: [TaskItem]
    @Query(sort: \Associate.name) private var associates: [Associate]
    @AppStorage(SettingsKey.userRole, store: AppGroup.defaults) private var roleJSON = ""
    @AppStorage(SettingsKey.recognitionLog, store: AppGroup.defaults) private var logJSON = ""
    @State private var shoutOuts = ""
    /// The shout-outs text as it was when last saved to the log.
    @State private var savedShoutOuts = ""
    @State private var safetyOffset = 0
    @State private var reviewing = false
    @State private var confirmClose = false
    @State private var closeAfterSaving = false
    @State private var didSave = false
    @FocusState private var shoutOutsFocused: Bool

    private var script: HuddleScript {
        Huddle.build(tasks: tasks.map(\.snapshot), role: RoleStorage.decode(roleJSON), now: Date(),
                     calendar: .current, safetyOffset: safetyOffset, shoutOuts: shoutOuts, teams: todaysTeams)
    }

    /// Today's Planner days for your teams, in the Planner's order. Teams with nothing planned are left out.
    private var todaysTeams: [(name: String, plan: TeamDayPlan)] {
        let key = TeamDayPlan.dayKey(Date(), calendar: .current)
        return PlannerTeamsStore.teams().compactMap { team in
            let plan = TeamPlanStore.plan(day: key, team: team.team)
            return plan.isEmpty ? nil : (name: team.name, plan: plan)
        }
    }

    var body: some View {
        let script = script
        NavigationStack {
            List {
                Section {
                    Text(script.heading)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                ForEach(script.sections) { section in
                    Section {
                        sectionContent(section)
                    } header: {
                        Text(section.title)
                    }
                }
                shareSection(script)
            }
            .navigationTitle("Huddle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { close() } } }
            .interactiveDismissDisabled(hasUnsavedShoutOuts)
            .holdsOutsideRoutes("huddle", while: hasUnsavedShoutOuts)
            .confirmationDialog("Save today's shout-outs?", isPresented: $confirmClose, titleVisibility: .visible) {
                Button("Review and save") {
                    closeAfterSaving = true
                    reviewing = true
                }
                Button("Don't save", role: .destructive) { dismiss() }
            } message: {
                Text("Saved shout-outs go in your shout-out log, so you can see who's been recognized. Otherwise they aren't kept.")
            }
            .sheet(isPresented: $reviewing, onDismiss: {
                if closeAfterSaving && didSave { dismiss() }
                closeAfterSaving = false
            }) {
                ShoutOutReviewSheet(drafts: drafts) { added in
                    savedShoutOuts = shoutOuts
                    didSave = true
                    ShiftStartStore.mark(.huddle)
                    router.showToast(added == 0 ? "Already in your log" : "Saved \(added) shout-out\(added == 1 ? "" : "s")")
                }
            }
        }
    }

    @ViewBuilder
    private func sectionContent(_ section: HuddleScript.Section) -> some View {
        if section.title == "Shout-outs" {
            shoutOutsContent(prompt: section.lines.first ?? "")
        } else {
            let isTeam = section.title.hasSuffix(" today")
            ForEach(Array(section.lines.enumerated()), id: \.offset) { _, line in
                Text(line).font(isTeam ? .body : .title3)
            }
        }
        if section.title == "Safety" {
            Button { safetyOffset += 1 } label: {
                Label("Another safety message", systemImage: "arrow.triangle.2.circlepath")
            }
            .font(.subheadline)
        }
    }

    // MARK: Shout-outs

    @ViewBuilder
    private func shoutOutsContent(prompt: String) -> some View {
        TextField("Name and why, one per line", text: $shoutOuts, axis: .vertical)
            .lineLimit(2...6)
            .focused($shoutOutsFocused)
            .accessibilityIdentifier("huddleShoutOuts")
        if lines(shoutOuts).isEmpty {
            Text(prompt).foregroundStyle(.secondary)
        }
        let due = nudges
        if !due.isEmpty { nudgeChips(due) }
        if hasUnsavedShoutOuts {
            Button {
                closeAfterSaving = false
                reviewing = true
            } label: {
                Label("Save to shout-out log", systemImage: "hands.clap")
            }
            .accessibilityIdentifier("huddleSaveShoutOuts")
        } else if !lines(shoutOuts).isEmpty {
            Label("Saved to your shout-out log", systemImage: "checkmark.circle.fill")
                .font(.subheadline)
                .foregroundStyle(Theme.success)
        }
        NavigationLink { RecognitionView() } label: {
            Label("Shout-out log", systemImage: "list.star")
        }
        .accessibilityIdentifier("huddleShoutOutLog")
    }

    /// People working today who haven't had a shout-out in a while, once the log has some. Tap one to
    /// start a line for them. Anyone already in today's shout-outs is left off.
    private var nudges: [Recognition.Nudge] {
        let team = todaysTeams.flatMap { $0.plan.working.map(\.name) }
        let typed = shoutOuts.lowercased()
        return Recognition.notRecognizedLately(team: team, log: RecognitionStorage.decode(logJSON), now: Date(),
                                               calendar: .current, limit: 6)
            .filter { !typed.contains(firstName($0.name).lowercased()) }
    }

    private func nudgeChips(_ nudges: [Recognition.Nudge]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Due a shout-out")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(nudges) { nudge in
                        Button(nudge.name) { startLine(for: nudge.name) }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .accessibilityHint(Recognition.sinceText(nudge))
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("huddleShoutOutNudges")
    }

    private func startLine(for name: String) {
        var text = shoutOuts
        if !text.isEmpty && !text.hasSuffix("\n") { text += "\n" }
        shoutOuts = text + firstName(name) + " - "
        shoutOutsFocused = true
    }

    private func firstName(_ name: String) -> String {
        name.split(separator: " ").first.map(String.init) ?? name
    }

    private func lines(_ text: String) -> [String] {
        text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    /// Lines typed since the shout-outs were last saved.
    private var unsavedLines: [String] {
        let saved = Set(lines(savedShoutOuts))
        return lines(shoutOuts).filter { !saved.contains($0) }
    }

    private var hasUnsavedShoutOuts: Bool { !unsavedLines.isEmpty }

    /// Each unsaved line as who and why. Names on today's team or in Associates are recognized
    /// without a dash ("Tasha crushed the truck").
    private var drafts: [Recognition.Draft] {
        let known = RecognitionNames.suggestions(team: todaysTeams.flatMap { $0.plan.working.map(\.name) }, associates: associates)
        return Recognition.drafts(from: unsavedLines.joined(separator: "\n"), knownNames: known)
    }

    private func close() {
        if hasUnsavedShoutOuts { confirmClose = true } else { dismiss() }
    }

    // MARK: Share and save

    private func shareSection(_ script: HuddleScript) -> some View {
        Section {
            ShareLink(item: script.text, subject: Text("Huddle"), preview: SharePreview("Huddle")) {
                Label("Share with your team leads", systemImage: "square.and.arrow.up")
            }
            .simultaneousGesture(TapGesture().onEnded { ShiftStartStore.mark(.huddle) })
            .accessibilityIdentifier("huddleShareButton")
            Button {
                let note = Note(title: "Huddle · " + RelativeDateText.mediumDate(Date(), calendar: .current),
                                body: script.text, type: .operational)
                note.tagsRaw = "huddle"
                context.insert(note)
                TaskActions.save(context)
                ShiftStartStore.mark(.huddle)
                router.showToast("Huddle saved to Notes")
            } label: {
                Label("Save to Notes", systemImage: "square.and.arrow.down")
            }
        } footer: {
            Text("Today's top three come from your priorities; change them on Home. Who's on what comes from today's Planner, with call-offs as a count only. Shout-outs are kept in your shout-out log only when you save them there.")
        }
    }
}
