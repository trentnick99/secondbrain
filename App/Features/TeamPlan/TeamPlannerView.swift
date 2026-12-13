import PhotosUI
import SwiftData
import SwiftUI
import UIKit
import SecondBrainCore

/// Planner tab: who's working each day on your teams (Stock 1 and CAP 2 for a stocking coach), what
/// they're on, and the day in time blocks with who's on which area. People can come from a screenshot of the daily schedule, read on
/// this iPhone; the picture itself isn't kept.
struct TeamPlannerView: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @AppStorage("teamPlannerTeam", store: AppGroup.defaults) private var teamRaw = PlanTeam.cap2.rawValue
    @State private var day = Calendar.current.startOfDay(for: Date())
    @State private var plan = TeamDayPlan(day: "", team: .cap2)
    @State private var personDraft: PersonDraft?
    @State private var blockDraft: BlockDraft?
    @State private var importItems: [PhotosPickerItem] = []
    @State private var reading = false
    @State private var review: ImportReview?
    @State private var confirmClear = false
    @State private var showingJobs = false
    @State private var confirmAssociates = false
    @State private var teams: [PlannerTeam] = PlannerTeamsStore.teams()
    @State private var editingTeams = false
    @State private var closingOut = false
    @State private var copyingDay = false
    @State private var showingWeek = false
    @State private var showingAllTeams = false
    @State private var confirmUsual = false
    @State private var checkingIn = false
    @State private var planningDay = false
    @State private var showingTimeline = false
    @State private var showingTemplates = false
    @State private var namingTemplate = false
    @State private var templateName = ""
    @State private var keyTasks: [JobKeyTasks] = JobKeyTasksStore.all()
    @State private var skills: CrossTraining = CrossTrainingStore.load()
    @State private var showingSkills = false
    @State private var givingToSeveral = false
    @State private var coverDraft: CoverDraft?
    /// A call-off or early leave marked in a sheet: its cover sheet opens once that sheet has closed.
    @State private var pendingCover: CoverDraft?
    @State private var removing: RosterEntry?
    @State private var goals: CoverageGoals = CoverageGoalsStore.load()
    @State private var showingGoals = false
    @State private var leftEarlyDraft: LeftEarlyDraft?

    /// The team being planned: the one picked last time, or the first of your teams.
    private var teamInfo: PlannerTeam {
        teams.first { $0.id == teamRaw } ?? teams.first ?? PlannerTeam.defaults(for: nil)[0]
    }
    private var team: PlanTeam { teamInfo.team }
    private var calendar: Calendar { .current }
    private var dayKey: String { TeamDayPlan.dayKey(day, calendar: calendar) }
    /// The day arrows keep a 44 pt tap area and grow with the text size.
    @ScaledMetric(relativeTo: .headline) private var dayArrowSize: CGFloat = 44
    private var dayTitle: String { day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) }

    var body: some View {
        NavigationStack {
            plannerStage5
        }
    }

    // The body is split into stages so the compiler can type-check each part in time.
    private var plannerStage1: some View {
        List {
            Section {
                dayBar
                teamPicker
            } footer: {
                if !teamInfo.note.isEmpty { Text(teamInfo.note) }
            }
            headsUpSection
            peopleSection
            carrySection
            blocksSection
            closeOutSection
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .safeAreaInset(edge: .bottom, spacing: 0) { dayActionBar }
        .navigationTitle("Planner")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if !plan.isEmpty {
                    Menu {
                        ShareLink(item: plan.shareText(dateTitle: dayTitle, teamName: teamInfo.name)) {
                            Label("Share as text", systemImage: "text.alignleft")
                        }
                        ShareLink(item: PlanPrintout(plan: plan, teamName: teamInfo.name, dateTitle: longDayTitle),
                                  preview: SharePreview("\(teamInfo.name) · \(dayTitle)", image: Image(systemName: "doc.richtext"))) {
                            Label("Share or print as PDF", systemImage: "printer")
                        }
                    } label: {
                        Label("Share plan", systemImage: "square.and.arrow.up")
                    }
                    .accessibilityIdentifier("teamShare")
                }
                Menu {
                    if plan.working.count > 1 {
                        Button { givingToSeveral = true } label: {
                            Label("Give a task to several…", systemImage: "person.2")
                        }
                    }
                    Menu {
                        Button { showingTemplates = true } label: {
                            Label("Apply a template…", systemImage: "square.on.square")
                        }
                        if !plan.blocks.isEmpty || !plan.assigned.isEmpty {
                            Button {
                                templateName = ""
                                namingTemplate = true
                            } label: {
                                Label("Save as a template…", systemImage: "square.and.arrow.down")
                            }
                        }
                    } label: {
                        Label("Templates", systemImage: "square.stack")
                    }
                    if !usualAssignments.isEmpty {
                        Button { confirmUsual = true } label: {
                            Label("Fill in usual assignments", systemImage: "wand.and.stars")
                        }
                    }
                    Button { copyingDay = true } label: {
                        Label("Copy from another day…", systemImage: "doc.on.doc")
                    }
                    Button { showingWeek = true } label: {
                        Label("Week view", systemImage: "calendar")
                    }
                    if teams.count > 1 {
                        Button { showingAllTeams = true } label: {
                            Label("All teams today", systemImage: "square.grid.2x2")
                        }
                    }
                    Divider()
                    Button { editingTeams = true } label: {
                        Label("Edit teams", systemImage: "person.3.sequence")
                    }
                    Button { showingJobs = true } label: {
                        Label("Key tasks by job", systemImage: "list.bullet.rectangle")
                    }
                    Button { showingSkills = true } label: {
                        Label("Who can run what", systemImage: "person.crop.rectangle.stack")
                    }
                    Button { showingGoals = true } label: {
                        Label("Coverage goals", systemImage: "person.2.badge.gearshape")
                    }
                    if !plan.people.isEmpty {
                        Button { confirmAssociates = true } label: {
                            Label("Add to Associates", systemImage: "person.crop.circle.badge.plus")
                        }
                    }
                    if !plan.isEmpty {
                        Button("Clear \(teamInfo.name) for this day", role: .destructive) { confirmClear = true }
                    }
                } label: {
                    Label("More", systemImage: "ellipsis.circle")
                }
                .accessibilityIdentifier("teamMore")
            }
        }
        .onAppear {
            teams = PlannerTeamsStore.teams()
            keyTasks = JobKeyTasksStore.all()
            skills = CrossTrainingStore.load()
            goals = CoverageGoalsStore.load()
            load()
            handle(router.plannerAction)
        }
    }

    private var plannerStage2: some View {
        plannerStage1
        .sheet(isPresented: $showingSkills, onDismiss: { skills = CrossTrainingStore.load() }) {
            CrossTrainingView(teamName: teamInfo.name, plan: plan,
                              history: TeamPlanStore.all().filter { $0.team == team }, keyTasks: keyTasks)
        }
        .sheet(isPresented: $givingToSeveral) {
            GiveToSeveralSheet(people: plan.stillHere(at: nowMinute), suggestions: severalSuggestions) { task, ids in
                let count = plan.give(piece: task, to: ids)
                save()
                router.showToast("Gave \(task) to \(count) \(count == 1 ? "person" : "people")")
            }
        }
        .sheet(item: $coverDraft) { draft in
            CoverCallOffSheet(name: draft.name, suggestions: draft.suggestions,
                              people: plan.coverCandidates(for: draft.personID),
                              leftAt: draft.leftAt, goalNote: draft.goalNote) { picks in
                // handOver remembers what was handed over by someone who left early, so only those
                // pieces leave their close-out (someone else's own "Pull" never takes theirs).
                for pick in picks { plan.handOver(pick.piece, from: draft.personID, to: pick.personID) }
                save()
                router.showToast("Covered \(picks.count) \(picks.count == 1 ? "piece" : "pieces") of \(draft.name)'s work")
            }
        }
        .sheet(isPresented: $showingGoals, onDismiss: { goals = CoverageGoalsStore.load() }) {
            CoverageGoalsView(teamID: teamInfo.id, teamName: teamInfo.name, jobs: goalJobChoices)
        }
        .sheet(item: $leftEarlyDraft, onDismiss: openPendingCover) { draft in
            LeftEarlySheet(person: draft.person, day: day, suggested: draft.person.suggestedLeaveTime(now: nowMinute)) { minute in
                markLeftEarly(draft.person.id, at: minute)
            }
        }
        .confirmationDialog("Remove \(removing?.name ?? "them") from \(dayTitle)?", isPresented: removingBinding,
                            titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                if let removing { plan.remove(personID: removing.id) }
                save()
            }
            .accessibilityIdentifier("teamRemoveConfirm")
        } message: {
            Text("Their assignment and areas for this day go too. To keep them on the day as out, mark a call-off instead.")
        }
        .sheet(isPresented: $copyingDay) {
            CopyDaySheet(plan: plan, teamName: teamInfo.name, history: TeamPlanStore.all().filter { $0.team == team }) { source, people, assignments, blocks in
                let result = plan.copy(from: source, people: people, assignments: assignments, blocks: blocks)
                save()
                var parts: [String] = []
                if result.people > 0 { parts.append("\(result.people) people") }
                if result.assignments > 0 { parts.append("\(result.assignments) assignments") }
                if result.blocks > 0 { parts.append("\(result.blocks) time blocks") }
                router.showToast(parts.isEmpty ? "Nothing new to copy" : "Copied " + parts.joined(separator: ", "))
            }
        }
        .sheet(isPresented: $checkingIn) {
            CheckInSheet(plan: plan) { marks in
                plan.checkIn(marks, at: Date())
                save()
                let behind = plan.behindNow.count
                router.showToast(behind == 0 ? "Checked in · nothing behind" : "Checked in · \(behind) behind")
            }
        }
    }

    private var plannerStage3: some View {
        plannerStage2
        .sheet(isPresented: $planningDay) {
            PlanDaySheet(proposals: plan.proposals(keyTasks: keyTasks, history: TeamPlanStore.all(), skills: skills),
                         alreadySet: plan.assigned.count) { chosen in
                for index in plan.people.indices {
                    if let text = chosen[plan.people[index].id], plan.people[index].assignmentText == nil {
                        plan.people[index].assignment = text
                    }
                }
                save()
                router.showToast("Gave \(chosen.count) assignment\(chosen.count == 1 ? "" : "s")")
            }
        }
        .sheet(isPresented: $showingTimeline) {
            CoverageTimelineView(plan: plan, title: "\(teamInfo.name) · \(dayTitle)")
        }
        .sheet(isPresented: $showingTemplates) {
            TemplatesSheet(plan: plan, teamName: teamInfo.name) { template, replaceBlocks in
                let result = template.apply(to: &plan, history: TeamPlanStore.all(), replaceBlocks: replaceBlocks)
                save()
                var parts: [String] = []
                if result.blocks > 0 { parts.append("\(result.blocks) time blocks") }
                if result.assignments > 0 { parts.append("\(result.assignments) assignments") }
                router.showToast(parts.isEmpty ? "\(template.name): nothing new to add" : "\(template.name): " + parts.joined(separator: ", "))
            }
        }
        .alert("Save as a template", isPresented: $namingTemplate) {
            TextField("Name, like Truck day", text: $templateName)
            Button("Save") { saveTemplate() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Keeps this day's time blocks and the assignments by job, to use on another day.")
        }
        .onChange(of: router.plannerAction) { _, action in handle(action) }
        .sheet(isPresented: $showingWeek) {
            WeekView(teams: teams, start: calendar.startOfDay(for: Date())) { date, teamID in
                if let teamID { teamRaw = teamID }
                day = date
            }
        }
        .sheet(isPresented: $showingAllTeams) {
            AllTeamsView(teams: teams, day: day, keyTasks: keyTasks, skills: skills) { teamID in teamRaw = teamID }
        }
    }

    private var plannerStage4: some View {
        plannerStage3
        .confirmationDialog("Give \(usualAssignments.count) \(usualAssignments.count == 1 ? "person" : "people") the assignment they had last time?",
                            isPresented: $confirmUsual, titleVisibility: .visible) {
            Button("Fill in \(usualAssignments.count)") {
                let usual = usualAssignments
                for index in plan.people.indices {
                    if let text = usual[plan.people[index].id] { plan.people[index].assignment = text }
                }
                save()
                router.showToast("Filled in \(usual.count) assignment\(usual.count == 1 ? "" : "s")")
            }
        } message: {
            Text("Only people working without an assignment get one. You can change any of them after.")
        }
        .sheet(isPresented: $closingOut) {
            CloseOutSheet(plan: plan, nextDayTitle: nextDayTitle) { finished, carryToPlan, addTasks in
                closeOut(finished: finished, carryToPlan: carryToPlan, addTasks: addTasks)
            }
        }
        .sheet(isPresented: $editingTeams, onDismiss: {
            teams = PlannerTeamsStore.teams()
            load()
        }) {
            PlannerTeamsView()
        }
        .onChange(of: teamRaw) { load() }
        .onChange(of: day) { load() }
        .onChange(of: importItems) { _, items in readScreenshots(items) }
        .sheet(item: $personDraft, onDismiss: {
            skills = CrossTrainingStore.load()
            openPendingCover()
        }) { draft in
            let history = TeamPlanStore.all().filter { $0.team == team }
            TeamPersonEditor(person: draft.entry, isNew: draft.isNew, day: day,
                             suggestions: TeamDayPlan.assignmentSuggestions(from: history),
                             usual: TeamDayPlan.usualPieces(for: draft.entry.name, in: history, before: dayKey),
                             lastTime: TeamDayPlan.lastAssignment(for: draft.entry.name, in: history, before: dayKey)
                                .map { (text: $0.text, day: shortTitle($0.day)) },
                             allJobs: CrossTraining.jobChoices(keyTasks: keyTasks, plans: history, skills: skills),
                             leftEarlyOK: canMarkLeftEarly, nowMinute: nowMinute) { saved in
                savePerson(saved)
            } onDelete: {
                plan.remove(personID: draft.entry.id)
                save()
            }
        }
    }

    private var plannerStage5: some View {
        plannerStage4
        .sheet(item: $blockDraft) { draft in
            TeamBlockEditor(block: draft.block, plan: plan, isNew: draft.isNew, day: day) { saved in
                if let index = plan.blocks.firstIndex(where: { $0.id == saved.id }) {
                    plan.blocks[index] = saved
                } else {
                    plan.blocks.append(saved)
                }
                save()
            } onDelete: {
                plan.blocks.removeAll { $0.id == draft.block.id }
                save()
            }
        }
        .sheet(isPresented: $showingJobs, onDismiss: { keyTasks = JobKeyTasksStore.all() }) { JobKeyTasksView() }
        .sheet(item: $review) { review in
            ScheduleImportSheet(days: review.days, readLines: review.readLines, teamName: teamInfo.name) { batches, alsoAssociates in
                addImported(batches, alsoAssociates: alsoAssociates)
            }
        }
        .confirmationDialog("Add \(teamInfo.name)'s people to Associates?", isPresented: $confirmAssociates, titleVisibility: .visible) {
            Button("Add \(plan.people.count) \(plan.people.count == 1 ? "person" : "people")") {
                router.showToast(PlannerAssociates.summary(PlannerAssociates.add(plan.people, area: teamInfo.area, in: context)))
            }
            .accessibilityIdentifier("teamAddToAssociatesConfirm")
        } message: {
            Text("New names go on your Associates list with their job as the role and their area. Someone already there isn't added twice, and a role or area you've set isn't changed. Only names, jobs and areas are added.")
        }
        .confirmationDialog("Clear \(teamInfo.name) for \(dayTitle)?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Clear people and blocks", role: .destructive) {
                plan.people = []
                plan.blocks = []
                save()
            }
        } message: {
            Text("Only this day and team. It can't be undone.")
        }
    }


    // MARK: Sections

    private var dayBar: some View {
        HStack(spacing: 4) {
            Button { move(-1) } label: {
                Image(systemName: "chevron.left")
                    .frame(minWidth: dayArrowSize, minHeight: dayArrowSize)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Previous day")
            Spacer(minLength: 0)
            VStack(spacing: 2) {
                Text((calendar.isDateInToday(day) ? "Today · " : "") + day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                    .font(.headline.weight(.heavy))
                    .foregroundStyle(Theme.textPrimary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if !calendar.isDateInToday(day) {
                    Button("Back to today") { day = calendar.startOfDay(for: Date()) }
                        .font(.caption.weight(.semibold))
                        .frame(minHeight: 32)
                }
            }
            Spacer(minLength: 0)
            Button { move(1) } label: {
                Image(systemName: "chevron.right")
                    .frame(minWidth: dayArrowSize, minHeight: dayArrowSize)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Next day")
        }
        .font(.headline.weight(.bold))
        .buttonStyle(.borderless)
        .background(Theme.fill, in: Capsule())
    }

    private var peopleSection: some View {
        Section {
            ForEach(plan.orderedPeople) { person in
                Button { personDraft = PersonDraft(entry: person, isNew: false) } label: {
                    TeamPersonRow(person: person, closedOut: plan.isClosedOut, passed: plan.handedOff(person))
                }
                .buttonStyle(.plain)
                .swipeActions(edge: .leading) {
                    // A full swipe does the first one: Back on the floor for someone who left early,
                    // otherwise the call-off (or Back on). Someone who left early came in, so no Call-off
                    // there (it would drop what they didn't finish), and nothing changes once closed out.
                    if person.leftEarlyAt != nil {
                        if !plan.isClosedOut { backOnTheFloorSwipe(person) }
                    } else {
                        callOffSwipe(person)
                        leftEarlySwipe(person)
                    }
                }
                .swipeActions(edge: .trailing) {
                    // Not role: .destructive, which would take the row away before you confirm.
                    Button {
                        removing = person
                    } label: {
                        Label("Remove", systemImage: "trash")
                    }
                    .tint(Theme.danger)
                }
            }
            PhotosPicker(selection: $importItems, maxSelectionCount: 10, selectionBehavior: .ordered, matching: .images) {
                Label(reading ? "Reading the schedule…" : "Import from screenshots", systemImage: "text.viewfinder")
            }
            .disabled(reading)
            .accessibilityIdentifier("teamImportScreenshot")
            Button { personDraft = PersonDraft(entry: newPerson(), isNew: true) } label: {
                Label("Add a person", systemImage: "person.badge.plus")
            }
            .accessibilityIdentifier("teamAddPerson")
        } header: {
            peopleHeaderView
        } footer: {
            Text("Tap someone to give them an assignment for the day. Swipe right to mark a call-off, or that someone left early; you'll be offered who can pick up their work.\n\nImport screenshots of \(teamInfo.name)'s daily schedule, up to 10 at once: each goes to the day in its heading (a scrolled-down one goes with the one before it). It's read on this iPhone and the pictures aren't kept. Only use a screenshot you're allowed to keep on your phone.")
        }
    }

    private func callOffSwipe(_ person: RosterEntry) -> some View {
        Button { toggleCallOff(person.id) } label: {
            if person.calledOff {
                Label("Back on", systemImage: "person.fill.checkmark")
            } else {
                Label("Call-off", systemImage: "person.fill.xmark")
            }
        }
        .tint(person.calledOff ? Theme.success : Theme.warning)
    }

    /// Left early, on the day going on: asks what time, then offers what they didn't finish.
    @ViewBuilder
    private func leftEarlySwipe(_ person: RosterEntry) -> some View {
        if !person.calledOff && canMarkLeftEarly {
            Button { leftEarlyDraft = LeftEarlyDraft(person: person) } label: {
                Label("Left early", systemImage: "figure.walk.departure")
            }
            .tint(Theme.blue)
        }
    }

    /// Undo for Left early.
    private func backOnTheFloorSwipe(_ person: RosterEntry) -> some View {
        Button { backOnTheFloor(person.id) } label: {
            Label("Back on the floor", systemImage: "arrow.uturn.backward")
        }
        .tint(Theme.success)
    }

    private var blocksSection: some View {
        Section {
            if plan.blocks.isEmpty {
                Text("Plan the shift in time blocks, like a huddle, freight by aisle, lunches and zoning, with who's on what.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(plan.orderedBlocks) { block in
                Button { blockDraft = BlockDraft(block: block, isNew: false) } label: {
                    TeamBlockRow(block: block, plan: plan)
                }
                .buttonStyle(.plain)
            }
            .onDelete { offsets in
                let ids = Set(offsets.map { plan.orderedBlocks[$0].id })
                plan.blocks.removeAll { ids.contains($0.id) }
                save()
            }
            Button { blockDraft = BlockDraft(block: newBlock(), isNew: true) } label: {
                Label("Add a time block", systemImage: "plus.rectangle.on.rectangle")
            }
            .accessibilityIdentifier("teamAddBlock")
            if plan.blocks.isEmpty, let previous = TeamPlanStore.lastPlanWithBlocks(before: dayKey, team: team) {
                Button {
                    plan = plan.withBlocks(from: previous)
                    save()
                } label: {
                    Label("Copy blocks from \(shortTitle(previous.day))", systemImage: "doc.on.doc")
                }
                .accessibilityIdentifier("teamCopyBlocks")
            }
        } header: {
            Text("Plan")
        } footer: {
            if !plan.blocks.isEmpty { Text("Tap a block to set who's on what. Swipe left to delete.") }
        }
    }

    // MARK: Actions

    /// Work left unfinished on an earlier day, waiting to be handed out.
    @ViewBuilder
    private var carrySection: some View {
        if !plan.carryOver.isEmpty {
            Section {
                ForEach(plan.carryOver) { item in
                    Menu {
                        if !plan.stillHere(at: nowMinute).isEmpty {
                            Section("Give to") {
                                ForEach(plan.stillHere(at: nowMinute)) { person in
                                    Button(person.name) {
                                        plan.give(item.id, to: person.id)
                                        save()
                                        router.showToast("\(item.text) added to \(person.name)'s assignment")
                                    }
                                }
                            }
                        }
                        Button("It's handled, take it off", role: .destructive) {
                            plan.dismiss(item.id)
                            save()
                        }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.text).font(.body.weight(.semibold)).foregroundStyle(Color.primary)
                                Text("\(item.person) · \(shortTitle(item.fromDay))").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "arrow.turn.down.right").foregroundStyle(Theme.accent)
                        }
                        .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("teamCarry-\(item.text)")
                }
            } header: {
                Text("Left from earlier (\(plan.carryOver.count))")
            } footer: {
                Text(plan.working.isEmpty
                     ? "Add who's working, then tap one to give it to someone."
                     : "Tap one to give it to someone (it's added to their assignment), or take it off when it's handled.")
            }
        }
    }

    /// The things you do every shift, on the screen instead of in the More menu.
    private var showsPlanDay: Bool { plan.working.contains(where: { $0.assignmentText == nil && $0.leftEarlyAt == nil }) }
    private var showsCheckIn: Bool { !plan.assigned.isEmpty && !plan.isClosedOut }
    private var showsTimeline: Bool { !plan.working.isEmpty }

    /// Check in is the main action mid-shift; when it isn't offered, the first of the others takes its place.
    private var dayActionItems: [ActionBarItem] {
        var items: [ActionBarItem] = []
        if showsCheckIn {
            items.append(ActionBarItem("Check in", systemImage: "person.badge.clock", accessibilityIdentifier: "teamCheckIn",
                                       accessibilityHint: "Mark what each person has done or is behind on") { checkingIn = true })
        }
        if showsPlanDay {
            items.append(ActionBarItem("Plan the day", systemImage: "calendar.badge.checkmark",
                                       accessibilityIdentifier: "teamPlanDay") { planningDay = true })
        }
        if showsTimeline {
            items.append(ActionBarItem("Timeline", systemImage: "chart.bar.xaxis", accessibilityIdentifier: "teamTimeline",
                                       accessibilityHint: "Shows the coverage timeline") { showingTimeline = true })
        }
        return items
    }

    /// The thumb-zone bar: one accent button and up to two squares (labels never break mid-word).
    @ViewBuilder
    private var dayActionBar: some View {
        let items = dayActionItems
        if let first = items.first {
            ActionBar(primary: first, secondary: Array(items.dropFirst()), wideSecondary: true)
        }
    }

    /// End of the shift: what got done, and what carries over.
    @ViewBuilder
    private var closeOutSection: some View {
        if !plan.assigned.isEmpty {
            Section {
                Button { closingOut = true } label: {
                    Label(plan.isClosedOut ? "Change the close-out" : "Close out the day", systemImage: "checklist.checked")
                }
                .accessibilityIdentifier("teamCloseOut")
            } footer: {
                if plan.isClosedOut {
                    let left = plan.unfinished.count
                    Text(left == 0 ? "Closed out. Everything got done." : "Closed out. \(left) not finished.")
                } else if let checkedIn = plan.checkedInAt {
                    Text(checkInFooter(checkedIn))
                } else {
                    Text("At the end of the shift, tap what each person finished. What's left can carry to \(nextDayTitle).")
                }
            }
        }
    }

    /// Opens what Siri, a Shortcut or a notification asked for, once the Planner is showing.
    private func handle(_ action: PlannerAction?) {
        guard let action else { return }
        router.plannerAction = nil
        let today = calendar.startOfDay(for: Date())
        if !calendar.isDate(day, inSameDayAs: today) { day = today }
        // Go to the first team today that has something to check in on or close out.
        if action != .planDay,
           let first = PlannerDay.needingCloseOut(on: today, calendar: calendar).first, first.team.id != teamInfo.id {
            teamRaw = first.team.id
        }
        load()
        switch action {
        case .checkIn: checkingIn = !plan.assigned.isEmpty
        case .closeOut: closingOut = !plan.assigned.isEmpty
        case .planDay: planningDay = true
        }
    }

    private func saveTemplate() {
        let name = templateName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        var templates = DayTemplatesStore.all()
        let template = DayTemplate.from(plan, name: name)
        if let index = templates.firstIndex(where: { $0.name.lowercased() == name.lowercased() && $0.team == template.team }) {
            templates[index] = DayTemplate(id: templates[index].id, name: name, team: template.team, blocks: template.blocks, jobs: template.jobs)
        } else {
            templates.append(template)
        }
        DayTemplatesStore.save(templates)
        router.showToast("Saved “\(name)” · \(template.summary)")
    }

    private var longDayTitle: String { day.formatted(.dateTime.weekday(.wide).month(.wide).day()) }

    /// People working without an assignment, and the one each had last time.
    private var usualAssignments: [UUID: String] {
        plan.usualAssignments(from: TeamPlanStore.all())
    }

    /// Things to look at before the shift gets going. Someone who left early stops counting once
    /// their time has passed.
    @ViewBuilder
    private var headsUpSection: some View {
        let warnings = plan.coverageWarnings(keyTasks: keyTasks, skills: skills, goals: teamGoals, at: nowMinute, calendar: calendar)
        if !warnings.isEmpty {
            Section {
                HeadsUpBanner(rows: warnings.map(headsUpRow))
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("teamHeadsUp")
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            } footer: {
                if warnings.contains(where: { $0.kind == .uncovered }) {
                    Text("Every-day key tasks are starred under More › Key tasks by job.")
                } else if warnings.contains(where: { Self.isFromBoard($0.kind) }) {
                    Text("From More › Who can run what. Tap one to change it.")
                } else if warnings.contains(where: { $0.kind == .belowGoal }) {
                    Text("From More › Coverage goals. Goals only warn; tap one to change it.")
                }
            }
        }
    }

    /// Board warnings open Who can run what, goal warnings open Coverage goals (with a GOAL tag).
    private func headsUpRow(_ warning: CoverageWarning) -> HeadsUpBanner.Row {
        if Self.isFromBoard(warning.kind) {
            return HeadsUpBanner.Row(warning.text) { showingSkills = true }
        } else if warning.kind == .belowGoal {
            return HeadsUpBanner.Row(warning.text, isGoal: true) { showingGoals = true }
        }
        return HeadsUpBanner.Row(warning.text)
    }

    private static func isFromBoard(_ kind: CoverageWarning.Kind) -> Bool {
        kind == .noOneCanRun || kind == .canCover || kind == .notMarked
    }

    /// "Last check-in 5:40 PM: 4 of 11 done · 2 behind. At the end of the shift, …"
    private func checkInFooter(_ checkedIn: Date) -> String {
        var text = "Last check-in " + checkedIn.formatted(date: .omitted, time: .shortened)
        if let progress = plan.progress.text { text += ": " + progress }
        return text + ". At the end of the shift, tap what each person finished. What's left can carry to \(nextDayTitle)."
    }

    /// "Working (5) · 1 called off · 1 left early · 4 of 11 done · 2 behind".
    private var peopleHeader: String {
        var text = "Working (\(plan.working.count))"
        if !plan.calledOffPeople.isEmpty { text += " · \(plan.calledOffPeople.count) called off" }
        let left = plan.goneEarly(by: nowMinute).count
        if left > 0 { text += " · \(left) left early" }
        if !plan.isClosedOut, let progress = plan.progress.text { text += " · " + progress }
        return text
    }

    /// The Working header: counts and progress, with one bar segment per piece (green done, red behind, grey open).
    private var peopleHeaderView: some View {
        let progress = plan.progress
        return VStack(alignment: .leading, spacing: 8) {
            Text(peopleHeader)
                .font(.headline)
                .foregroundStyle(Theme.textPrimary)
                .textCase(nil)
                .fixedSize(horizontal: false, vertical: true)
            if !plan.isClosedOut && progress.total > 0 {
                SegmentedProgressBar(done: progress.done, behind: progress.behind,
                                     open: max(0, progress.total - progress.done - progress.behind))
                    .accessibilityHidden(true)
            }
        }
        .padding(.bottom, 4)
    }

    private var removingBinding: Binding<Bool> {
        Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })
    }

    /// Pieces to offer when giving a task to several: key tasks for today's jobs, then the ones used most.
    private var severalSuggestions: [String] {
        var result: [String] = []
        func add(_ piece: String) {
            if !result.contains(where: { $0.lowercased() == piece.lowercased() }) { result.append(piece) }
        }
        for person in plan.working {
            JobKeyTasks.list(for: person.job, in: keyTasks)?.tasks.forEach(add)
        }
        TeamDayPlan.assignmentSuggestions(from: TeamPlanStore.all().filter { $0.team == team }).forEach(add)
        return Array(result.prefix(12))
    }

    /// Who could pick up a called-off person's pieces (or what someone who left early didn't finish),
    /// if there's any no one working has yet. Says at the top when losing them misses a coverage goal.
    private func makeCoverDraft(for personID: UUID) -> CoverDraft? {
        guard let person = plan.person(personID), person.calledOff || person.leftEarlyAt != nil,
              person.assignmentText != nil else { return nil }
        let suggestions = plan.coverSuggestions(for: personID, skills: skills, history: TeamPlanStore.all())
        guard !suggestions.isEmpty else { return nil }
        return CoverDraft(personID: personID, name: person.name, suggestions: suggestions,
                          leftAt: person.leftEarlyAt, goalNote: goalNote(for: personID))
    }

    /// "Stocking 2 TL: 0 of 1 working", when losing this person leaves their job below its goal.
    private func goalNote(for personID: UUID) -> String? {
        plan.goalShortfall(afterLosing: personID, goals: teamGoals, calendar: calendar)?.text
    }

    /// This team's coverage goals.
    private var teamGoals: [CoverageGoal] { goals.goals(for: teamInfo.id) }

    /// Jobs to offer for a goal: your key-task jobs, then the jobs on this team's plans.
    private var goalJobChoices: [String] {
        let history = TeamPlanStore.all().filter { $0.team == team && $0.day != plan.day }
        return CrossTraining.jobChoices(keyTasks: keyTasks, plans: history + [plan], skills: CrossTraining())
    }

    /// Now, in this plan's minutes (past midnight keeps counting; a later day is far past every shift).
    private var nowMinute: Int? { plan.minute(at: Date(), calendar: calendar) }

    /// Left early is for the day going on: today, or last night's plan while its shifts are still going.
    private var canMarkLeftEarly: Bool {
        guard !plan.isClosedOut else { return false }
        if calendar.isDateInToday(day) { return true }
        guard calendar.isDateInYesterday(day), let now = nowMinute else { return false }
        return plan.working.contains { $0.end > now }
    }

    /// Saves who left early and when, then offers their unfinished work once the sheet has closed.
    private func markLeftEarly(_ personID: UUID, at minute: Int) {
        guard plan.setLeftEarly(personID, at: minute), let person = plan.person(personID) else { return }
        save()
        pendingCover = makeCoverDraft(for: personID)
        var message = "\(person.name) left at \(PlanTime.text(person.leftEarlyAt ?? minute))"
        if pendingCover == nil, let note = goalNote(for: personID) { message += " · \(note)" }
        router.showToast(message)
    }

    /// Undo for Left early. Anything you gave out from their work stays given.
    private func backOnTheFloor(_ personID: UUID) {
        guard plan.setLeftEarly(personID, at: nil), let person = plan.person(personID) else { return }
        save()
        router.showToast("\(person.name) is back on the floor")
    }

    private func openPendingCover() {
        if let pending = pendingCover {
            pendingCover = nil
            coverDraft = pending
        }
    }

    /// Saves the person editor. A new call-off or early leave offers their work to the others once the
    /// editor has closed (or says so when there's nothing to cover but a goal is missed).
    private func savePerson(_ saved: RosterEntry) {
        let wasOff = plan.person(saved.id)?.calledOff ?? false
        let leftBefore = plan.person(saved.id)?.leftEarlyAt
        if let index = plan.people.firstIndex(where: { $0.id == saved.id }) {
            plan.people[index] = saved
        } else {
            plan.people.append(saved)
        }
        save()
        var what: String?
        if saved.calledOff && !wasOff {
            what = "called off"
        } else if let left = saved.leftEarlyAt, left != leftBefore {
            what = "left early"
        }
        guard let what else { return }
        pendingCover = makeCoverDraft(for: saved.id)
        if pendingCover == nil, let note = goalNote(for: saved.id) {
            router.showToast("\(saved.name) \(what) · \(note)")
        }
    }

    private var nextDay: Date { calendar.date(byAdding: .day, value: 1, to: day) ?? day }
    private var nextDayTitle: String { nextDay.formatted(.dateTime.weekday(.wide)) }

    /// Saves what got done. New unfinished work carries to the next day's plan and, if asked, to
    /// your tasks; work now marked done is taken back from the next day if it's still waiting.
    private func closeOut(finished: [UUID: [String]], carryToPlan: Bool, addTasks: Bool) {
        let before = plan.isClosedOut ? plan.unfinished : []
        plan.closeOut(finished: finished, at: Date())
        save()
        let after = plan.unfinished
        let newly = TeamDayPlan.newlyUnfinished(after, comparedTo: before)
        let nowDone = TeamDayPlan.newlyUnfinished(before, comparedTo: after)
        let nextKey = TeamDayPlan.dayKey(nextDay, calendar: calendar)
        if carryToPlan || !nowDone.isEmpty {
            var next = TeamPlanStore.plan(day: nextKey, team: team)
            next.uncarry(nowDone)
            if carryToPlan { next.carry(newly) }
            TeamPlanStore.save(next)
            PlannerSync.plansChanged()
        }
        if addTasks {
            let fromDay = day.formatted(.dateTime.weekday(.abbreviated))
            for item in newly {
                let task = TaskActions.createTask(title: "Finish \(item.text) · \(teamInfo.name) (from \(fromDay), \(item.person))",
                                                  due: nextDay, in: context)
                if !teamInfo.area.isEmpty, task.department.isEmpty {
                    task.department = teamInfo.area
                    TaskActions.save(context)
                }
            }
        }
        var message = after.isEmpty ? "Closed out · everything got done" : "Closed out · \(after.count) not finished"
        if !newly.isEmpty {
            var places: [String] = []
            if carryToPlan { places.append("\(nextDayTitle)'s plan") }
            if addTasks { places.append("your tasks") }
            if !places.isEmpty { message += ", added to " + places.joined(separator: " and ") }
        }
        router.showToast(message)
    }

    /// Two or three teams: a segmented control. More (say a GM coach's departments): a row of chips.
    @ViewBuilder
    private var teamPicker: some View {
        if teams.count <= 3 {
            Picker("Team", selection: teamBinding) {
                ForEach(teams) { Text($0.name).tag($0.id) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("teamPicker")
        } else {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(teams) { item in
                            Chip(title: item.name, isSelected: item.id == teamInfo.id) { teamRaw = item.id }
                                .id(item.id)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .onAppear { proxy.scrollTo(teamInfo.id, anchor: .center) }
            }
            .accessibilityIdentifier("teamPicker")
        }
    }

    private var teamBinding: Binding<String> {
        Binding(get: { teamInfo.id }, set: { teamRaw = $0 })
    }

    private func load() {
        plan = TeamPlanStore.plan(day: dayKey, team: team)
    }

    private func save() {
        defer { PlannerSync.plansChanged() }
        TeamPlanStore.save(plan)
    }

    private func move(_ days: Int) {
        day = calendar.date(byAdding: .day, value: days, to: day) ?? day
    }

    private func shortTitle(_ key: String) -> String {
        guard let date = TeamDayPlan.date(fromKey: key, calendar: calendar) else { return key }
        return date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    /// A call-off wins over leaving early: marking one clears the time they left.
    private func toggleCallOff(_ id: UUID) {
        guard let person = plan.person(id) else { return }
        plan.setCalledOff(id, !person.calledOff)
        save()
        guard !person.calledOff else {
            router.showToast("\(person.name) is back on")
            return
        }
        coverDraft = makeCoverDraft(for: id)
        let note = coverDraft == nil ? goalNote(for: id) : nil
        router.showToast("\(person.name) called off" + (note.map { " · \($0)" } ?? ""))
    }

    private func newPerson() -> RosterEntry {
        let start = plan.people.map(\.start).min() ?? teamInfo.hours.defaultStart
        return RosterEntry(name: "", start: start, end: start + 9 * 60)
    }

    private func newBlock() -> TeamBlock {
        let start = plan.nextBlockStart()
        return TeamBlock(start: start, end: start + 60, title: "")
    }

    /// Reads each screenshot in the order picked and files it by day (see `ScheduleScreenshot.days`).
    private func readScreenshots(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        reading = true
        Task {
            defer {
                reading = false
                importItems = []
            }
            let jobs = JobKeyTasksStore.all().map(\.job)
            var shots: [(date: Date?, shifts: [ImportedShift])] = []
            var readLines: [String] = []
            var unreadable = 0
            for item in items {
                guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
                    unreadable += 1
                    continue
                }
                let lines = await TextRecognizer.lines(in: image)
                readLines += lines
                shots.append((date: ScheduleScreenshot.scheduleDate(in: lines, now: Date(), calendar: calendar),
                              shifts: ScheduleScreenshot.parse(lines: lines, team: team, jobs: jobs, hours: teamInfo.hours)))
            }
            let days = ScheduleScreenshot.days(from: shots, fallback: day, calendar: calendar)
            if unreadable > 0 {
                router.showToast("Couldn't open \(unreadable) picture\(unreadable == 1 ? "" : "s")")
            }
            guard !days.isEmpty else { return }
            review = ImportReview(days: days, readLines: readLines)
        }
    }

    /// Adds checked people to each day's plan for this team, then shows the day if you weren't on it.
    private func addImported(_ batches: [(day: Date, entries: [RosterEntry])], alsoAssociates: Bool) {
        var added = 0, updated = 0
        var touched: [Date] = []
        for batch in batches where !batch.entries.isEmpty {
            let key = TeamDayPlan.dayKey(batch.day, calendar: calendar)
            var target = key == dayKey ? plan : TeamPlanStore.plan(day: key, team: team)
            let result = target.merge(batch.entries)
            added += result.added
            updated += result.updated
            if key == dayKey {
                plan = target
                save()
            } else {
                TeamPlanStore.save(target)
            }
            touched.append(calendar.startOfDay(for: batch.day))
        }
        var parts: [String] = []
        if added > 0 { parts.append("Added \(added)") }
        if updated > 0 { parts.append("updated \(updated)") }
        var message = parts.isEmpty ? "No one added" : parts.joined(separator: ", ") + " to \(teamInfo.name)"
        if touched.count > 1 {
            message += " across \(touched.count) days"
        } else if let only = touched.first, !calendar.isDate(only, inSameDayAs: day) {
            message += " on " + only.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        }
        if alsoAssociates {
            let everyone = batches.flatMap(\.entries)
            message += " · " + PlannerAssociates.summary(PlannerAssociates.add(everyone, area: teamInfo.area, in: context))
        }
        router.showToast(message)
        PlannerSync.plansChanged()
        if let first = touched.sorted().first, !touched.contains(where: { calendar.isDate($0, inSameDayAs: day) }) {
            day = first
        }
    }
}

private struct PersonDraft: Identifiable {
    let entry: RosterEntry
    let isNew: Bool
    var id: UUID { entry.id }
}

private struct BlockDraft: Identifiable {
    let block: TeamBlock
    let isNew: Bool
    var id: UUID { block.id }
}

/// A call-off (or someone who left early) whose work could be picked up by others.
private struct CoverDraft: Identifiable {
    let personID: UUID
    let name: String
    let suggestions: [CoverSuggestion]
    /// When they left early; nil for a call-off.
    var leftAt: Int? = nil
    /// "Stocking 2 TL: 0 of 1 working", when losing them misses a coverage goal.
    var goalNote: String? = nil
    let id = UUID()
}

/// Someone to mark as left early: the sheet asks what time.
private struct LeftEarlyDraft: Identifiable {
    let person: RosterEntry
    var id: UUID { person.id }
}

private struct ImportReview: Identifiable {
    let days: [ScreenshotDay]
    /// Every piece of text read from the screenshots, in order, for "What was read". Only in memory.
    var readLines: [String] = []
    let id = UUID()
}

// MARK: Rows

struct TeamPersonRow: View {
    let person: RosterEntry
    var closedOut = false
    /// For someone who left early: pieces someone else took over (not shown as unfinished here).
    var passed: [String] = []

    /// What didn't get finished, less anything someone else took over.
    private var notFinished: [String] {
        let handed = passed.map { $0.lowercased() }
        return person.unfinishedParts.filter { !handed.contains($0.lowercased()) }
    }

    private var pieces: [String] { RosterEntry.parts(of: person.assignment) }
    private var showsRing: Bool { !closedOut && !person.calledOff && !pieces.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(person.name.isEmpty ? "No name" : person.name)
                        .font(.title3.weight(.heavy))
                        .strikethrough(person.calledOff)
                        .foregroundStyle(person.name.isEmpty || person.calledOff ? Theme.textSecondary : Theme.textPrimary)
                    tags
                }
                Spacer(minLength: 8)
                if showsRing {
                    ProgressRing(done: person.finishedParts.count, total: pieces.count, size: 48, lineWidth: 5)
                }
            }
            if !person.calledOff {
                assignmentChips
                if !closedOut, let progress = person.progressText {
                    Label(progress, systemImage: person.behindParts.isEmpty ? "checkmark.circle" : "exclamationmark.triangle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(person.behindParts.isEmpty ? Theme.success : Theme.danger)
                }
                if closedOut && person.assignmentText != nil { closedOutLabel }
            }
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("teamPerson-\(person.name)")
    }

    /// Job code, shift time, lunch, and "Left 7:30 PM" or "Called off" as small tags.
    private var tags: some View {
        FlowLayout(spacing: 6) {
            if let job = person.jobText { tag(job, systemImage: nil) }
            tag(person.shiftText, systemImage: "clock")
            if !person.calledOff, let lunch = person.lunchText { tag(lunch, systemImage: "fork.knife") }
            if let left = person.leftText { tag(left, systemImage: "figure.walk.departure") }
            if person.calledOff { tag("Called off", systemImage: "person.fill.xmark") }
        }
    }

    private func tag(_ text: String, systemImage: String?) -> some View {
        HStack(spacing: 4) {
            if let systemImage { Image(systemName: systemImage).accessibilityHidden(true) }
            Text(text).monospacedDigit().lineLimit(1)
        }
        .font(.footnote.weight(.bold))
        .foregroundStyle(Theme.textSecondary)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.separator, lineWidth: 1.5))
    }

    /// One chip per piece of the assignment (done / open / behind), or a dashed "Assign work" (tap the card to assign).
    @ViewBuilder
    private var assignmentChips: some View {
        if pieces.isEmpty {
            AssignmentChip("Assign work", state: .unassigned)
        } else {
            FlowLayout(spacing: 8) {
                ForEach(Array(pieces.enumerated()), id: \.offset) { item in
                    AssignmentChip(item.element, state: chipState(item.element))
                }
            }
        }
    }

    private func chipState(_ piece: String) -> AssignmentChip.Status {
        switch person.status(of: piece) {
        case .done: return .done
        case .behind: return .behind
        case .open: return .open
        }
    }

    /// After the close-out: all done, what's not finished, or (someone who left early) the rest was taken over.
    @ViewBuilder
    private var closedOutLabel: some View {
        let left = notFinished
        if left.isEmpty && !passed.isEmpty {
            Label("The rest was taken over", systemImage: "arrow.triangle.swap")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
        } else if left.isEmpty {
            Label("All done", systemImage: "checkmark.circle.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.success)
        } else {
            Label("Not finished: " + left.joined(separator: ", "), systemImage: "arrow.turn.down.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.warning)
        }
    }
}

struct TeamBlockRow: View {
    let block: TeamBlock
    let plan: TeamDayPlan

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: block.kind.systemImage).foregroundStyle(Theme.accent).frame(width: 22)
                Text(block.timeText).font(.subheadline.weight(.semibold)).monospacedDigit()
                Text(block.displayTitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            if block.kind.takesAreas {
                ForEach(plan.onShift(during: block)) { person in
                    if let area = plan.area(for: person.id, in: block) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(person.name).font(.subheadline)
                            Spacer(minLength: 8)
                            Text(area).font(.subheadline.weight(.semibold)).multilineTextAlignment(.trailing)
                        }
                    } else if let assignment = plan.dayAssignment(for: person.id, in: block) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(person.name).font(.subheadline)
                            Spacer(minLength: 8)
                            Text(assignment).font(.subheadline).foregroundStyle(Theme.blue).multilineTextAlignment(.trailing)
                        }
                    }
                }
                let open = plan.unassigned(in: block)
                if !open.isEmpty {
                    Label("Not assigned: " + open.map(\.name).joined(separator: ", "), systemImage: "exclamationmark.circle")
                        .font(.footnote)
                        .foregroundStyle(Theme.warning)
                }
            } else {
                let names = plan.people(in: block).map(\.name)
                Text(names.isEmpty ? "No one working then" : names.joined(separator: ", "))
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}

// MARK: Time pickers

/// Turns plan minutes into dates for time pickers and back.
enum PlanClock {
    static func date(_ minutes: Int, on day: Date, calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .minute, value: minutes, to: calendar.startOfDay(for: day)) ?? day
    }

    static func clockMinutes(_ date: Date, calendar: Calendar = .current) -> Int {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    /// The first time at or after `start` (within a day) that shows this clock time.
    static func after(_ start: Int, clock: Int) -> Int {
        var value = clock + (start / 1440) * 1440
        while value <= start { value += 1440 }
        return value
    }
}

// MARK: Editors

struct TeamPersonEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var person: RosterEntry
    @State private var hasLunch: Bool
    @State private var jobLists: [JobKeyTasks] = JobKeyTasksStore.all()
    @State private var showingJobs = false
    @State private var jobsStartWith: String?
    @State private var confirmRemove = false
    /// Who can run what for this person, saved with the person (Cancel leaves the board as it was).
    @State private var canRun: [String]
    /// Only the jobs you tapped, so saving never wipes marks they already have on the board.
    @State private var canRunChanges: [String: CanRunChange] = [:]
    struct CanRunChange { let job: String; let on: Bool }
    let isNew: Bool
    let day: Date
    let suggestions: [String]
    /// What this person has had most often lately, and their whole assignment last time.
    let usual: [String]
    let lastTime: (text: String, day: String)?
    /// Jobs to offer under Can run.
    let allJobs: [String]
    /// Left early can be marked (the day going on), and now in the plan's minutes for its picker.
    let leftEarlyOK: Bool
    let nowMinute: Int?
    let onSave: (RosterEntry) -> Void
    let onDelete: () -> Void
    private let originalName: String

    init(person: RosterEntry, isNew: Bool, day: Date, suggestions: [String] = TeamDayPlan.commonAssignments,
         usual: [String] = [], lastTime: (text: String, day: String)? = nil, allJobs: [String] = [],
         leftEarlyOK: Bool = false, nowMinute: Int? = nil,
         onSave: @escaping (RosterEntry) -> Void, onDelete: @escaping () -> Void) {
        _person = State(initialValue: person)
        _hasLunch = State(initialValue: person.lunchStart != nil)
        _canRun = State(initialValue: CrossTrainingStore.load().jobs(for: person.name))
        self.isNew = isNew
        self.day = day
        self.suggestions = suggestions
        self.usual = usual
        self.lastTime = lastTime
        self.allJobs = allJobs
        self.leftEarlyOK = leftEarlyOK
        self.nowMinute = nowMinute
        self.onSave = onSave
        self.onDelete = onDelete
        originalName = person.name
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $person.name)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("teamPersonName")
                }
                Section {
                    jobMenu
                    notMarkedNote
                    TextField("Like Throw truck / Breakdown / Pull", text: $person.assignment, axis: .vertical)
                        .lineLimit(1...3)
                        .accessibilityIdentifier("teamPersonAssignment")
                    if let lastTime, person.assignmentText != lastTime.text {
                        Button {
                            person.assignment = lastTime.text
                        } label: {
                            Label("Same as \(lastTime.day): \(lastTime.text)", systemImage: "arrow.uturn.backward")
                                .font(.subheadline)
                        }
                        .accessibilityIdentifier("teamSameAsLastTime")
                    }
                    if !usual.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Usually").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            FlowLayout(spacing: 8) {
                                ForEach(usual, id: \.self) { piece in
                                    Chip(title: piece, isSelected: RosterEntry.contains(piece, in: person.assignment)) {
                                        person.assignment = RosterEntry.toggling(piece, in: person.assignment)
                                    }
                                    .accessibilityIdentifier("teamUsualChip-\(piece)")
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text(keyTasks == nil ? "Most used" : "Key tasks for \(person.jobText ?? "")")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        FlowLayout(spacing: 8) {
                            ForEach(chips, id: \.self) { piece in
                                Chip(title: piece, isSelected: RosterEntry.contains(piece, in: person.assignment)) {
                                    person.assignment = RosterEntry.toggling(piece, in: person.assignment)
                                }
                                .accessibilityIdentifier("teamAssignmentChip-\(piece)")
                            }
                        }
                    }
                    .padding(.vertical, 4)
                    if let job = person.jobText {
                        Button {
                            jobsStartWith = keyTasks == nil ? job : nil
                            showingJobs = true
                        } label: {
                            Label(keyTasks == nil ? "Add key tasks for \(job)" : "Edit key tasks for \(job)",
                                  systemImage: keyTasks == nil ? "plus.circle" : "pencil")
                        }
                        .accessibilityIdentifier("teamEditKeyTasks")
                    }
                } header: {
                    Text("Assignment for the day")
                } footer: {
                    Text(person.jobText == nil
                         ? "Pick a job to see its key tasks. Tap to add or take off. Work blocks show the assignment for anyone without an area of their own."
                         : "Tap to add or take off. Work blocks show the assignment for anyone without an area of their own.")
                }
                Section {
                    Toggle("Called off", isOn: $person.calledOff)
                        .tint(Theme.warning)
                        .accessibilityIdentifier("teamPersonCalledOff")
                } footer: {
                    Text("Takes them out of this day's blocks. Their areas come back if you turn it off. No reason is kept.")
                }
                leftEarlySection
            leftEarlyReadOnly
                canRunSection
                Section {
                    DatePicker("Starts", selection: startBinding, displayedComponents: .hourAndMinute)
                    DatePicker("Ends", selection: endBinding, displayedComponents: .hourAndMinute)
                } header: {
                    Text("Shift")
                } footer: {
                    Text(person.shiftText)
                }
                Section {
                    Toggle("Lunch", isOn: $hasLunch.animation())
                    if hasLunch {
                        DatePicker("Lunch starts", selection: lunchStartBinding, displayedComponents: .hourAndMinute)
                        DatePicker("Lunch ends", selection: lunchEndBinding, displayedComponents: .hourAndMinute)
                    }
                }
                if !isNew {
                    Section {
                        Button("Remove from this day", role: .destructive) { confirmRemove = true }
                    }
                }
            }
            .onChange(of: person.name) { _, newName in
                // Show the marks already on the board for the name you typed, until you tap one yourself.
                if canRunChanges.isEmpty { canRun = CrossTrainingStore.load().jobs(for: newName) }
            }
            .onChange(of: person.calledOff) { _, on in
                // A call-off wins over leaving early.
                if on { person.leftAt = nil }
            }
            .confirmationDialog("Remove \(originalName) from this day?", isPresented: $confirmRemove, titleVisibility: .visible) {
                Button("Remove", role: .destructive) {
                    onDelete()
                    dismiss()
                }
            } message: {
                Text("Their assignment and areas for this day go too. To keep them on the day as out, turn on Called off instead.")
            }
            .sheet(isPresented: $showingJobs, onDismiss: { jobLists = JobKeyTasksStore.all() }) {
                JobKeyTasksView(startWith: jobsStartWith)
            }
            .navigationTitle(isNew ? "Add a person" : "Edit person")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        var saved = person
                        saved.name = saved.name.trimmingCharacters(in: .whitespacesAndNewlines)
                        saved.assignment = saved.assignmentText ?? ""
                        saved.job = saved.jobText ?? ""
                        // A call-off wins, and a time at or after the end of the shift isn't early.
                        if saved.calledOff || (saved.leftAt ?? Int.min) >= saved.end { saved.leftAt = nil }
                        if !hasLunch {
                            saved.lunchStart = nil
                            saved.lunchEnd = nil
                        } else if saved.lunchStart == nil {
                            saved.lunchStart = defaultLunchStart
                            saved.lunchEnd = defaultLunchStart + 60
                        }
                        saveCanRun(for: saved.name)
                        onSave(saved)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(person.name.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("teamPersonSave")
                }
            }
        }
    }

    private var defaultLunchStart: Int { person.start + (person.end - person.start) / 2 - 30 }

    // MARK: Left early

    /// On the day going on (or to take it back): when they left, for who's still here. Never a reason.
    @ViewBuilder
    private var leftEarlySection: some View {
        if !person.calledOff && leftEarlyOK {
            Section {
                Toggle("Left early", isOn: leftEarlyBinding.animation())
                    .tint(Theme.blue)
                    .accessibilityIdentifier("teamPersonLeftEarly")
                if person.leftAt != nil {
                    DatePicker("Left at", selection: leftAtBinding, displayedComponents: .hourAndMinute)
                        .accessibilityIdentifier("teamPersonLeftAt")
                }
            } footer: {
                Text("Just the time, for who's still here. No reason is kept. After it they don't count as on the floor, and you'll be offered who can pick up what they didn't finish.")
            }
        }
    }

    /// On a closed-out day (or a day you can't change any more) the time just shows.
    @ViewBuilder
    private var leftEarlyReadOnly: some View {
        if !person.calledOff && !leftEarlyOK, let text = person.leftText {
            Section {
                Label(text, systemImage: "figure.walk.departure")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var leftEarlyBinding: Binding<Bool> {
        Binding(get: { person.leftAt != nil }, set: { on in
            person.leftAt = on ? person.suggestedLeaveTime(now: nowMinute) : nil
        })
    }

    /// A clock time placed in their shift (past midnight for an overnight shift), kept before it ends.
    private var leftAtBinding: Binding<Date> {
        Binding(get: { PlanClock.date(person.leftAt ?? person.suggestedLeaveTime(now: nowMinute), on: day) }, set: { date in
            let minute = PlanClock.after(person.start - 1, clock: PlanClock.clockMinutes(date))
            person.leftAt = min(minute, max(person.start, person.end - 5))
        })
    }

    // MARK: Who can run what

    /// Jobs to tap under Can run: yours, this person's, and any already marked for them.
    private var canRunChoices: [String] {
        var result: [String] = []
        for job in allJobs + jobChoices + canRun where !result.contains(where: { JobKeyTasks.normalized($0) == JobKeyTasks.normalized(job) }) {
            if !JobKeyTasks.normalized(job).isEmpty { result.append(job) }
        }
        return result
    }

    private func isMarked(_ job: String) -> Bool {
        canRun.contains { JobKeyTasks.normalized($0) == JobKeyTasks.normalized(job) }
    }

    private func toggleCanRun(_ job: String) {
        let on = !isMarked(job)
        if on {
            canRun.append(job)
        } else {
            canRun.removeAll { JobKeyTasks.normalized($0) == JobKeyTasks.normalized(job) }
        }
        canRunChanges[JobKeyTasks.normalized(job)] = CanRunChange(job: job, on: on)
    }

    /// Gentle: only once something is marked for them, and their job for the day isn't.
    @ViewBuilder
    private var notMarkedNote: some View {
        if !canRun.isEmpty, let job = person.jobText, !isMarked(job) {
            Button { toggleCanRun(job) } label: {
                Label("Not marked as able to run \(job). Tap if they can.", systemImage: "person.crop.circle.badge.questionmark")
                    .font(.footnote)
                    .foregroundStyle(Theme.warning)
            }
            .accessibilityIdentifier("teamMarkCanRun")
        }
    }

    @ViewBuilder
    private var canRunSection: some View {
        let jobs = canRunChoices
        if !jobs.isEmpty {
            Section {
                FlowLayout(spacing: 8) {
                    ForEach(jobs, id: \.self) { job in
                        let on = isMarked(job)
                        Chip(title: job, systemImage: on ? "checkmark" : nil, isSelected: on) { toggleCanRun(job) }
                            // Not just the job's name, so it isn't mistaken for the Job menu's choice.
                            .accessibilityLabel("Can run \(job)")
                            .accessibilityIdentifier("teamCanRun-\(job)")
                            .accessibilityValue(on ? "Marked" : "Not marked")
                    }
                }
                .padding(.vertical, 4)
            } header: {
                Text("Can run")
            } footer: {
                Text("Jobs they can run, for Who can run what. Job skills only. Plan the day and covering a call-off use it.")
            }
        }
    }

    /// Saves Can run with the person: their marks carried to a corrected name (if that name has none yet),
    /// then only the jobs you tapped, so marks already on the board are never wiped.
    private func saveCanRun(for name: String) {
        var board = CrossTrainingStore.load()
        var changed = false
        let renamed = AssociateMatch.key(name) != AssociateMatch.key(originalName)
        if renamed, !originalName.isEmpty, !board.hasEntry(for: name) {
            let carried = board.jobs(for: originalName)
            if !carried.isEmpty {
                board.setJobs(carried, for: name)
                changed = true
            }
        }
        for change in canRunChanges.values {
            board.set(name, job: change.job, canRun: change.on)
            changed = true
        }
        if changed { CrossTrainingStore.save(board) }
    }

    /// Key tasks for this person's job, when you've added some.
    private var keyTasks: JobKeyTasks? {
        guard let list = JobKeyTasks.list(for: person.job, in: jobLists), !list.tasks.isEmpty else { return nil }
        return list
    }

    /// What to tap: the job's key tasks, otherwise the pieces used most.
    private var chips: [String] { keyTasks?.tasks ?? suggestions }

    /// Your jobs, plus this person's job if it isn't one of them (say, read from a screenshot).
    private var jobChoices: [String] {
        var jobs = jobLists.map(\.job)
        if let job = person.jobText, JobKeyTasks.list(for: job, in: jobLists) == nil { jobs.append(job) }
        return jobs
    }

    private var jobMenu: some View {
        Menu {
            Button("No job") { person.job = "" }
            ForEach(jobChoices, id: \.self) { job in
                Button { person.job = job } label: {
                    if JobKeyTasks.normalized(job) == JobKeyTasks.normalized(person.job) {
                        Label(job, systemImage: "checkmark")
                    } else {
                        Text(job)
                    }
                }
            }
            Divider()
            Button {
                jobsStartWith = nil
                showingJobs = true
            } label: {
                Label("Key tasks by job…", systemImage: "list.bullet.rectangle")
            }
        } label: {
            HStack {
                Text("Job").foregroundStyle(Color.primary)
                Spacer()
                Text(person.jobText ?? "None").foregroundStyle(.secondary)
                Image(systemName: "chevron.up.chevron.down").font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityIdentifier("teamPersonJob")
    }

    private var startBinding: Binding<Date> {
        Binding(get: { PlanClock.date(person.start, on: day) }, set: { date in
            let length = person.end - person.start
            person.start = PlanClock.clockMinutes(date)
            person.end = person.start + max(30, length)
        })
    }

    private var endBinding: Binding<Date> {
        Binding(get: { PlanClock.date(person.end, on: day) }, set: { date in
            person.end = PlanClock.after(person.start, clock: PlanClock.clockMinutes(date))
        })
    }

    private var lunchStartBinding: Binding<Date> {
        Binding(get: { PlanClock.date(person.lunchStart ?? defaultLunchStart, on: day) }, set: { date in
            let start = PlanClock.after(person.start - 1, clock: PlanClock.clockMinutes(date))
            let length = (person.lunchEnd ?? start + 60) - (person.lunchStart ?? start)
            person.lunchStart = start
            person.lunchEnd = start + max(15, length)
        })
    }

    private var lunchEndBinding: Binding<Date> {
        Binding(get: { PlanClock.date(person.lunchEnd ?? defaultLunchStart + 60, on: day) }, set: { date in
            let start = person.lunchStart ?? defaultLunchStart
            person.lunchStart = start
            person.lunchEnd = PlanClock.after(start, clock: PlanClock.clockMinutes(date))
        })
    }
}

struct TeamBlockEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var block: TeamBlock
    let plan: TeamDayPlan
    let isNew: Bool
    let day: Date
    let onSave: (TeamBlock) -> Void
    let onDelete: () -> Void

    init(block: TeamBlock, plan: TeamDayPlan, isNew: Bool, day: Date,
         onSave: @escaping (TeamBlock) -> Void, onDelete: @escaping () -> Void) {
        _block = State(initialValue: block)
        self.plan = plan
        self.isNew = isNew
        self.day = day
        self.onSave = onSave
        self.onDelete = onDelete
    }

    /// Everyone working during the block as it's set now (lunch and break blocks are taken into account).
    private var people: [RosterEntry] {
        var others = plan
        others.blocks.removeAll { $0.id == block.id }
        return others.onShift(during: block)
    }

    /// The block just before this one with areas, to copy from.
    private var previous: TeamBlock? {
        plan.orderedBlocks.last { $0.id != block.id && $0.kind.takesAreas && $0.start < block.start && !$0.assignments.isEmpty }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Kind", selection: $block.kind) {
                        ForEach(TeamBlockKind.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    TextField(placeholder, text: $block.title)
                        .accessibilityIdentifier("teamBlockTitle")
                    DatePicker("Starts", selection: startBinding, displayedComponents: .hourAndMinute)
                    DatePicker("Ends", selection: endBinding, displayedComponents: .hourAndMinute)
                } footer: {
                    Text(block.timeText)
                }

                if people.isEmpty {
                    Section {
                        Text("No one on this team is working then. Add people, or check the times.")
                            .foregroundStyle(.secondary)
                    }
                } else if block.kind.takesAreas {
                    Section {
                        ForEach(people) { person in
                            HStack {
                                Text(person.name)
                                TextField(block.kind == .work ? (person.assignmentText ?? "Area") : "Area", text: areaBinding(person.id))
                                    .multilineTextAlignment(.trailing)
                                    .accessibilityIdentifier("teamArea-\(person.name)")
                            }
                        }
                        if let previous {
                            Button("Same areas as \(previous.displayTitle) (\(previous.timeText))") {
                                for person in people {
                                    if let area = previous.assignments.first(where: { $0.personID == person.id })?.area {
                                        areaBinding(person.id).wrappedValue = area
                                    }
                                }
                            }
                        }
                    } header: {
                        Text("Who's on what")
                    } footer: {
                        Text(block.kind == .work
                             ? "Like \"Aisles 1–6\", \"Dairy\" or \"Backroom\". Leave someone blank to use their assignment for the day."
                             : "Like \"Aisles 1–6\", \"Dairy\" or \"Backroom\". Leave someone blank if they're off the floor then.")
                    }
                } else {
                    Section {
                        ForEach(people) { person in
                            Toggle(person.name, isOn: pickedBinding(person.id))
                        }
                    } header: {
                        Text(block.kind == .lunch ? "Who's at lunch" : "Who's on break")
                    } footer: {
                        Text("Pick no one to show everyone working then. People you pick aren't counted as missing an area in work blocks at the same time.")
                    }
                }

                if !isNew {
                    Section {
                        Button("Delete block", role: .destructive) {
                            onDelete()
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(isNew ? "Add a block" : "Edit block")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(cleaned())
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("teamBlockSave")
                }
            }
        }
    }

    private var placeholder: String {
        switch block.kind {
        case .work: return "What's the work? (Freight, Zone, Price changes)"
        case .huddle: return "Huddle"
        case .breaks: return "Breaks"
        case .lunch: return "Lunches"
        }
    }

    private func cleaned() -> TeamBlock {
        var saved = block
        saved.title = saved.title.trimmingCharacters(in: .whitespacesAndNewlines)
        // People called off or gone early keep their areas, so they come back if that's undone.
        let away = Set(plan.people.filter { $0.calledOff || $0.leftEarlyAt != nil }.map(\.id))
        let working = Set(people.map(\.id)).union(away)
        saved.assignments = saved.assignments.compactMap { a in
            guard working.contains(a.personID) else { return nil }
            let area = a.area.trimmingCharacters(in: .whitespacesAndNewlines)
            if saved.kind.takesAreas { return area.isEmpty ? nil : TeamAssignment(personID: a.personID, area: area) }
            return TeamAssignment(personID: a.personID, area: "")
        }
        return saved
    }

    private var startBinding: Binding<Date> {
        Binding(get: { PlanClock.date(block.start, on: day) }, set: { date in
            let length = block.end - block.start
            block.start = plan.placing(clockMinutes: PlanClock.clockMinutes(date))
            block.end = block.start + max(5, length)
        })
    }

    private var endBinding: Binding<Date> {
        Binding(get: { PlanClock.date(block.end, on: day) }, set: { date in
            block.end = PlanClock.after(block.start, clock: PlanClock.clockMinutes(date))
        })
    }

    private func areaBinding(_ id: UUID) -> Binding<String> {
        Binding(get: { block.assignments.first { $0.personID == id }?.area ?? "" }, set: { value in
            if let index = block.assignments.firstIndex(where: { $0.personID == id }) {
                block.assignments[index].area = value
            } else {
                block.assignments.append(TeamAssignment(personID: id, area: value))
            }
        })
    }

    private func pickedBinding(_ id: UUID) -> Binding<Bool> {
        Binding(get: { block.assignments.contains { $0.personID == id } }, set: { on in
            block.assignments.removeAll { $0.personID == id }
            if on { block.assignments.append(TeamAssignment(personID: id, area: "")) }
        })
    }
}

// MARK: Screenshot import

/// Checks what was read from a schedule screenshot before anyone is added. Nothing is added until
/// the coach taps Add, and a guessed time or a missing name is called out.
struct ScheduleImportSheet: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("teamImportAddsAssociates", store: AppGroup.defaults) private var alsoAssociates = false
    @State private var groups: [DayGroup]
    let teamName: String
    let readLines: [String]
    let onAdd: ([(day: Date, entries: [RosterEntry])], Bool) -> Void
    private let day = Calendar.current.startOfDay(for: Date())   // only for the time pickers

    struct Row: Identifiable {
        let id = UUID()
        var include: Bool
        var shift: ImportedShift
    }

    /// One day's screenshots: the day (changeable), whether it was read off the screenshot, and the people.
    struct DayGroup: Identifiable {
        let id = UUID()
        var day: Date
        let dateRead: Bool
        var rows: [Row]
    }

    init(days: [ScreenshotDay], readLines: [String] = [], teamName: String, onAdd: @escaping ([(day: Date, entries: [RosterEntry])], Bool) -> Void) {
        _groups = State(initialValue: days.map { imported in
            DayGroup(day: imported.day, dateRead: imported.dateRead,
                  rows: imported.shifts.map { Row(include: !$0.name.isEmpty, shift: $0) })
        })
        self.teamName = teamName
        self.readLines = readLines
        self.onAdd = onAdd
    }

    private func chosen(_ group: DayGroup) -> [RosterEntry] {
        group.rows.filter { $0.include && !$0.shift.name.trimmingCharacters(in: .whitespaces).isEmpty }
            .map { row in
                var entry = row.shift.entry
                entry.name = entry.name.trimmingCharacters(in: .whitespacesAndNewlines)
                return entry
            }
    }

    private var chosenCount: Int { groups.reduce(0) { $0 + chosen($1).count } }
    /// Shifts read with a time but no name (the text reader couldn't make it out); they start unticked.
    private var namelessCount: Int {
        groups.reduce(0) { total, group in
            total + group.rows.filter { $0.shift.name.trimmingCharacters(in: .whitespaces).isEmpty }.count
        }
    }
    private var rowCount: Int { groups.reduce(0) { $0 + $1.rows.count } }

    var body: some View {
        NavigationStack {
            Form {
                if rowCount == 0 {
                    Section {
                        Text("No names with shift times were found. Try a screenshot where each name has its shift time on the line under it, or add people by hand.")
                    }
                } else {
                    Section {
                        Toggle("Also add to Associates", isOn: $alsoAssociates)
                            .accessibilityIdentifier("teamImportAssociates")
                    } footer: {
                        Text("New names go on your Associates list with their job as the role. Someone already there isn't added twice, and a role you've set isn't changed. Only names and jobs are added.")
                    }
                    if namelessCount > 0 {
                        Section {
                            Label(namelessCount == 1
                                  ? "One shift has a time but no name that could be read. Type the name in to add it."
                                  : "\(namelessCount) shifts have a time but no name that could be read. Type the names in to add them.",
                                  systemImage: "exclamationmark.triangle.fill")
                                .foregroundStyle(Theme.warning)
                                .accessibilityIdentifier("teamImportNameless")
                        }
                    }
                    ForEach($groups) { $group in
                    Section {
                        DatePicker("Day", selection: $group.day, displayedComponents: .date)
                            .accessibilityIdentifier("teamImportDay")
                        ForEach($group.rows) { $row in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Button { row.include.toggle() } label: {
                                        Image(systemName: row.include ? "checkmark.circle.fill" : "circle")
                                            .font(.title3)
                                            .foregroundStyle(row.include ? Theme.accent : Color.secondary)
                                    }
                                    .buttonStyle(.borderless)
                                    .accessibilityLabel(row.include ? "Will be added" : "Won't be added")
                                    TextField(row.shift.name.isEmpty ? "Name (couldn't be read)" : "Name", text: $row.shift.name)
                                        .textInputAutocapitalization(.words)
                                        .autocorrectionDisabled()
                                        .onChange(of: row.shift.name) { old, new in
                                            // Typing a name into a row that had none adds it.
                                            if old.trimmingCharacters(in: .whitespaces).isEmpty,
                                               !new.trimmingCharacters(in: .whitespaces).isEmpty {
                                                row.include = true
                                            }
                                        }
                                }
                                HStack {
                                    DatePicker("Starts", selection: startBinding($row.shift), displayedComponents: .hourAndMinute)
                                        .labelsHidden()
                                    Text("–")
                                    DatePicker("Ends", selection: endBinding($row.shift), displayedComponents: .hourAndMinute)
                                        .labelsHidden()
                                    Spacer(minLength: 0)
                                }
                                HStack(spacing: 6) {
                                    Image(systemName: "briefcase").font(.caption).foregroundStyle(.secondary)
                                        .accessibilityHidden(true)
                                    TextField("Job", text: jobBinding($row.shift))
                                        .font(.subheadline)
                                        .textInputAutocapitalization(.words)
                                        .autocorrectionDisabled()
                                }
                                if let lunch = row.shift.entry.lunchText {
                                    Text(lunch).font(.caption).foregroundStyle(.secondary)
                                }
                                if let note = row.shift.note {
                                    Label(note, systemImage: "exclamationmark.triangle")
                                        .font(.footnote)
                                        .foregroundStyle(Theme.warning)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    } header: {
                        Text(group.day.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()) + " · \(group.rows.count) found")
                    } footer: {
                        Text(group.dateRead
                             ? "The day was read from the screenshot's heading. Change it above if it's wrong."
                             : "No date heading on the screenshot, so it's on the day you were planning (or the screenshot before it). Change it above if it's wrong.")
                    }
                    }
                    Section {
                    } footer: {
                        Text("Check each name, job and time. Nothing is added to \(teamName) until you tap Add. Someone already on that day gets these times.")
                    }
                }
                if !readLines.isEmpty {
                    // Someone missing? This shows exactly what the text reader saw, in the order it was read.
                    Section {
                        DisclosureGroup("What was read (\(readLines.count) pieces)") {
                            ForEach(Array(readLines.enumerated()), id: \.offset) { item in
                                Text(verbatim: item.element)
                                    .font(.footnote.monospaced())
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }
                        .accessibilityIdentifier("teamImportReadText")
                    } footer: {
                        Text("If someone is missing, this shows what the text reader saw. It isn't saved.")
                    }
                }
            }
            .navigationTitle("Check the schedule")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add \(chosenCount)") {
                        onAdd(groups.map { (day: $0.day, entries: chosen($0)) }, alsoAssociates)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(chosenCount == 0)
                    .accessibilityIdentifier("teamImportAdd")
                }
            }
        }
    }

    private func jobBinding(_ shift: Binding<ImportedShift>) -> Binding<String> {
        Binding(get: { shift.wrappedValue.job ?? "" }, set: { text in
            shift.wrappedValue.job = text.trimmingCharacters(in: .whitespaces).isEmpty ? nil : text
        })
    }

    private func startBinding(_ shift: Binding<ImportedShift>) -> Binding<Date> {
        Binding(get: { PlanClock.date(shift.wrappedValue.start, on: day) }, set: { date in
            let length = shift.wrappedValue.end - shift.wrappedValue.start
            shift.wrappedValue.start = PlanClock.clockMinutes(date)
            shift.wrappedValue.end = shift.wrappedValue.start + max(30, length)
        })
    }

    private func endBinding(_ shift: Binding<ImportedShift>) -> Binding<Date> {
        Binding(get: { PlanClock.date(shift.wrappedValue.end, on: day) }, set: { date in
            shift.wrappedValue.end = PlanClock.after(shift.wrappedValue.start, clock: PlanClock.clockMinutes(date))
        })
    }
}
