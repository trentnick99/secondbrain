import SwiftData
import SwiftUI
import SecondBrainCore

/// Weekly review: completion, overdue work, repeatedly postponed tasks, stale inbox, long waits,
/// and items that may no longer be needed. Every change is an explicit choice.
struct WeeklyReviewView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppRouter.self) private var router
    @Query(sort: \TaskItem.createdAt) private var tasks: [TaskItem]
    @Query(sort: \ShiftLog.day, order: .reverse) private var shiftLogs: [ShiftLog]
    @AppStorage(SettingsKey.weekStartsOn, store: AppGroup.defaults) private var weekStartsOn = SettingsDefault.weekStartsOn
    @State private var confirmArchive: TaskItem?
    @AppStorage(SettingsKey.userRole, store: AppGroup.defaults) private var roleJSON = ""
    @AppStorage(SettingsKey.recognitionLog, store: AppGroup.defaults) private var logJSON = ""

    var body: some View {
        let now = Date()
        let review = WeeklyReview.build(tasks: tasks.map(\.snapshot), now: now, calendar: .current, weekStartsOn: weekStartsOn)
        let lookup = Dictionary(tasks.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let items: ([TaskSnapshot]) -> [TaskItem] = { snaps in snaps.compactMap { lookup[$0.id] } }
        let weekLogs = shiftLogs.filter { $0.day >= review.weekStart && $0.day < review.weekEnd }
        let shoutOutLog = RecognitionStorage.decode(logJSON)
        let weekShoutOuts = Recognition.between(review.weekStart, review.weekEnd, in: shoutOutLog)

        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("\(RelativeDateText.mediumDate(review.weekStart, calendar: .current)) – \(RelativeDateText.mediumDate(review.weekEnd.addingTimeInterval(-1), calendar: .current))")
                            .font(.subheadline).foregroundStyle(.secondary)
                        HStack(spacing: 10) {
                            StatPill(value: review.completed.count, label: "Completed", tint: Theme.success)
                            StatPill(value: review.overdue.count, label: "Overdue", tint: Theme.danger)
                            StatPill(value: review.followUpsResolved.count, label: "Resolved", tint: Theme.accent)
                            StatPill(value: weekLogs.count, label: "Shifts", tint: .secondary)
                        }
                        if let rate = review.completionRate {
                            ProgressView(value: rate) {
                                Text("Completion rate \(Int((rate * 100).rounded()))%").font(.caption)
                            }
                            .tint(Theme.accent)
                        }
                        ShareLink(item: WeeklyRecap.text(review: review, role: RoleStorage.decode(roleJSON), calendar: .current,
                                                         shoutOuts: weekShoutOuts.count),
                                  subject: Text("Week recap"), preview: SharePreview("Week recap")) {
                            Label("Share recap with your store manager", systemImage: "square.and.arrow.up")
                                .font(.subheadline.weight(.semibold))
                        }
                        .accessibilityIdentifier("shareRecapButton")
                    }
                    .listRowBackground(Color.clear)
                    Text(BriefingBuilder.weeklySummary(review)).font(.subheadline)
                }

                shoutOutSection(weekShoutOuts, log: shoutOutLog, review: review, now: now)

                reviewSection("Overdue", items(review.overdue), footer: "Reschedule realistically, complete, or delegate.")
                postponedSection(items(review.repeatedlyPostponed))
                reviewSection("Inbox items waiting 3+ days", items(review.staleInbox), footer: "Sort these from the Tasks › Inbox filter.")
                reviewSection("Waiting 5+ days", items(review.longWaiting), footer: "Check in with whoever you're waiting on.")
                reviewSection("Open associate follow-ups", items(review.followUpsOutstanding), footer: nil)
                eliminationSection(items(review.eliminationCandidates))

                if !weekLogs.compactMap({ $0.reflection.isEmpty ? nil : $0 }).isEmpty {
                    Section("Shift notes") {
                        ForEach(weekLogs.filter { !$0.reflection.isEmpty }) { log in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(RelativeDateText.mediumDate(log.day, calendar: .current)).font(.caption).foregroundStyle(.secondary)
                                Text(log.reflection).font(.subheadline)
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Weekly Review")
            .pushesTasks()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .confirmationDialog("Archive this task?", isPresented: Binding(get: { confirmArchive != nil }, set: { if !$0 { confirmArchive = nil } }),
                                titleVisibility: .visible) {
                Button("Archive") {
                    if let t = confirmArchive { TaskActions.archive(t, in: context) }
                    confirmArchive = nil
                }
            } message: {
                Text("It stays in your history and can be restored from Tasks › Archived.")
            }
        }
    }

    @ViewBuilder
    private func reviewSection(_ title: String, _ list: [TaskItem], footer: String?) -> some View {
        if !list.isEmpty {
            Section {
                ForEach(list.prefix(10)) { task in
                    NavigationLink { TaskDetailView(task: task) } label: { TaskRowView(task: task) }
                        .taskInteractions(task)
                }
            } header: {
                Text("\(title) · \(list.count)")
            } footer: {
                if let footer { Text(footer) }
            }
        }
    }

    @ViewBuilder
    private func postponedSection(_ list: [TaskItem]) -> some View {
        if !list.isEmpty {
            Section {
                ForEach(list) { task in
                    VStack(alignment: .leading, spacing: 6) {
                        TaskRowView(task: task)
                        Text("Postponed \(task.rescheduleCount) times").font(.caption).foregroundStyle(Theme.warning)
                        HStack(spacing: 8) {
                            Button("Do today") { doToday(task) }
                            Button("Archive") { confirmArchive = task }
                        }
                        .buttonStyle(.bordered)
                        .font(.caption)
                    }
                }
            } header: {
                Text("Repeatedly postponed · \(list.count)")
            } footer: {
                Text("Decide: do it, hand it off, or let it go.")
            }
        }
    }

    /// Moves a task to today and into today's top 3. One that's already in the top 3 stays there
    /// (it used to be taken out), and a full top 3 is said out loud instead of failing quietly.
    private func doToday(_ task: TaskItem) {
        TaskActions.reschedule(task, to: Date(), in: context)
        let inTopThree = task.focusDate.map { Calendar.current.isDateInToday($0) } ?? false
        if !inTopThree && !TaskActions.toggleFocus(task, in: context) {
            router.showToast("Moved to today. Your top 3 is already full")
        }
    }

    /// This week's shout-outs, and anyone who worked this week (from the Planner) who hasn't had one
    /// in two weeks. Only when the log has some.
    @ViewBuilder
    private func shoutOutSection(_ week: [ShoutOut], log: [ShoutOut], review: WeeklyReview, now: Date) -> some View {
        let due = Recognition.notRecognizedLately(team: workedThisWeek(review, now: now), log: log, now: now, calendar: .current)
        Section {
            if week.isEmpty {
                Text("None saved this week. Save shout-outs from the huddle to see who's been recognized.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                Text(Recognition.summary(week)).font(.subheadline.weight(.semibold))
                ForEach(week.prefix(3)) { ShoutOutRow(item: $0) }
            }
            if !due.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Worked this week, due a shout-out").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Text(due.map(\.name).joined(separator: ", ")).font(.subheadline)
                }
            }
            NavigationLink { RecognitionView() } label: {
                Label("Shout-out log", systemImage: "hands.clap")
            }
            .accessibilityIdentifier("reviewShoutOutLog")
        } header: {
            Text("Shout-outs")
        }
    }

    /// Everyone who worked on your Planner teams this week, up to today (call-offs left out).
    private func workedThisWeek(_ review: WeeklyReview, now: Date) -> [String] {
        let cal = Calendar.current
        var names: [String] = []
        var day = review.weekStart
        while day < review.weekEnd && day <= now {
            names += PlannerDay.plans(on: day).flatMap { $0.plan.working.map(\.name) }
            guard let next = cal.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return names
    }

    @ViewBuilder
    private func eliminationSection(_ list: [TaskItem]) -> some View {
        if !list.isEmpty {
            Section {
                ForEach(list.prefix(10)) { task in
                    HStack {
                        TaskRowView(task: task)
                        Button("Archive") { confirmArchive = task }.buttonStyle(.bordered).font(.caption)
                    }
                }
            } header: {
                Text("May no longer be needed · \(list.count)")
            } footer: {
                Text("Low-priority items and stale undated tasks. Nothing is archived or deleted without your OK. Safety items are never listed here.")
            }
        }
    }
}
