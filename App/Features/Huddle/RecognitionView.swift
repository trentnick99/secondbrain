import SwiftData
import SwiftUI
import SecondBrainCore

/// Names to offer when recording a shout-out: today's team from the Planner first, then Associates.
enum RecognitionNames {
    /// Everyone working today on your Planner teams (call-offs left out).
    static func todaysTeam(now: Date = Date()) -> [String] {
        PlannerDay.plans(on: now).flatMap { $0.plan.working.map(\.name) }
    }

    static func suggestions(team: [String], associates: [Associate]) -> [String] {
        var seen = Set<String>()
        return (team + associates.filter { !$0.isArchived }.map(\.name))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert(AssociateMatch.key($0)).inserted }
    }
}

/// The shout-out log: who's been recognized, for what, and who on today's team is due one.
/// Shout-outs come from the huddle (after you confirm) or are added here. Positive recognition only.
struct RecognitionView: View {
    @AppStorage(SettingsKey.recognitionLog, store: AppGroup.defaults) private var logJSON = ""
    @AppStorage(SettingsKey.weekStartsOn, store: AppGroup.defaults) private var weekStartsOn = SettingsDefault.weekStartsOn
    @State private var adding: AddShoutOutRequest?
    @State private var toDelete: ShoutOut?

    private var log: [ShoutOut] { RecognitionStorage.decode(logJSON) }

    var body: some View {
        let log = log
        let now = Date()
        let nudges = Recognition.notRecognizedLately(team: RecognitionNames.todaysTeam(now: now), log: log,
                                                     now: now, calendar: .current)
        List {
            if log.isEmpty {
                emptySection
            } else {
                weekSection(log, now: now)
                if !nudges.isEmpty { nudgeSection(nudges) }
                recentSection(log)
                peopleSection(log, now: now)
            }
        }
        .navigationTitle("Shout-outs")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { adding = AddShoutOutRequest(name: "") } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Add a shout-out")
                    .accessibilityIdentifier("addShoutOut")
            }
        }
        .sheet(item: $adding) { request in
            AddShoutOutSheet(name: request.name)
        }
        .shoutOutDeleteDialog($toDelete)
    }

    private var emptySection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Label("No shout-outs yet", systemImage: "hands.clap.fill")
                    .font(.headline)
                    .foregroundStyle(Theme.warning)
                Text("Shout-outs you save from the huddle show up here, so you can see who's been recognized and who's due one.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
            Button { adding = AddShoutOutRequest(name: "") } label: {
                Label("Add a shout-out", systemImage: "plus.circle.fill")
            }
        } footer: {
            Text(Self.privacyFooter)
        }
    }

    private func weekSection(_ log: [ShoutOut], now: Date) -> some View {
        let start = DateMath(calendar: .current).startOfWeek(containing: now, firstWeekday: weekStartsOn)
        let week = Recognition.between(start, now.addingTimeInterval(1), in: log)
        return Section {
            Text(week.isEmpty ? "None yet this week" : Recognition.summary(week) + " this week")
                .font(.subheadline.weight(.semibold))
                .accessibilityIdentifier("shoutOutWeekSummary")
            if !week.isEmpty {
                ShareLink(item: Recognition.shareText(week, heading: "Shout-outs this week"),
                          subject: Text("Shout-outs"), preview: SharePreview("Shout-outs")) {
                    Label("Share this week's shout-outs", systemImage: "square.and.arrow.up")
                }
            }
        }
    }

    private func nudgeSection(_ nudges: [Recognition.Nudge]) -> some View {
        Section {
            ForEach(nudges) { nudge in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(nudge.name).font(.subheadline.weight(.semibold))
                        Text(Recognition.sinceText(nudge)).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button { adding = AddShoutOutRequest(name: nudge.name) } label: {
                        Image(systemName: "plus.circle").font(.title3)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Add a shout-out for \(nudge.name)")
                }
            }
        } header: {
            Text("Working today, due a shout-out")
        } footer: {
            Text("From today's Planner: people without a shout-out in the last \(Recognition.lateDays) days. Only a nudge; recognize real work.")
        }
    }

    private func recentSection(_ log: [ShoutOut]) -> some View {
        let recent = Recognition.recent(log, limit: 30)
        return Section("Recent") {
            ForEach(recent) { item in
                ShoutOutRow(item: item, showName: true)
                    .swipeActions(edge: .trailing) {
                        Button { toDelete = item } label: { Label("Delete", systemImage: "trash") }
                            .tint(Theme.danger)   // not role: .destructive, which removes the row before you confirm
                    }
            }
        }
    }

    private func peopleSection(_ log: [ShoutOut], now: Date) -> some View {
        Section {
            ForEach(Recognition.people(in: log)) { person in
                NavigationLink { PersonShoutOutsView(name: person.name) } label: {
                    HStack {
                        Text(person.name)
                        Spacer()
                        Text("\(person.count) · " + RelativeDateText.dayLabel(for: person.lastDate, now: now, calendar: .current))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        } header: {
            Text("By person")
        } footer: {
            Text(Self.privacyFooter)
        }
    }

    static let privacyFooter = "Positive recognition only. Keep coaching, attendance and personal details out of here. Kept on this iPhone and in your backups."
}

/// One shout-out: who (optional), why and the day.
struct ShoutOutRow: View {
    let item: ShoutOut
    var showName = true

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                if showName {
                    Text(item.name).font(.subheadline.weight(.semibold))
                }
                Spacer(minLength: 8)
                Text(RelativeDateText.dayLabel(for: item.date, now: Date(), calendar: .current))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if !item.why.isEmpty {
                Text(item.why).font(.subheadline).foregroundStyle(showName ? Color.secondary : Color.primary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// One person's shout-outs, newest first.
struct PersonShoutOutsView: View {
    let name: String
    @AppStorage(SettingsKey.recognitionLog, store: AppGroup.defaults) private var logJSON = ""
    @State private var adding: AddShoutOutRequest?
    @State private var toDelete: ShoutOut?

    var body: some View {
        let entries = Recognition.entries(for: name, in: RecognitionStorage.decode(logJSON))
        List {
            Section {
                if entries.isEmpty {
                    Text("No shout-outs for \(name) yet.").foregroundStyle(.secondary)
                }
                ForEach(entries) { item in
                    ShoutOutRow(item: item, showName: false)
                        .swipeActions(edge: .trailing) {
                            Button { toDelete = item } label: { Label("Delete", systemImage: "trash") }
                            .tint(Theme.danger)   // not role: .destructive, which removes the row before you confirm
                        }
                }
            } footer: {
                Text(RecognitionView.privacyFooter)
            }
        }
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { adding = AddShoutOutRequest(name: name) } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Add a shout-out for \(name)")
            }
        }
        .sheet(item: $adding) { request in AddShoutOutSheet(name: request.name) }
        .shoutOutDeleteDialog($toDelete)
    }
}

/// A person's shout-outs on their page in Associates: the latest three and a link to the rest.
/// Shows nothing until they've had one.
struct AssociateShoutOutsSection: View {
    let name: String
    @AppStorage(SettingsKey.recognitionLog, store: AppGroup.defaults) private var logJSON = ""

    var body: some View {
        let entries = Recognition.entries(for: name, in: RecognitionStorage.decode(logJSON))
        if !entries.isEmpty {
            Section("Shout-outs · \(entries.count)") {
                ForEach(entries.prefix(3)) { ShoutOutRow(item: $0, showName: false) }
                NavigationLink("See all shout-outs") { PersonShoutOutsView(name: name) }
                    .font(.subheadline)
            }
        }
    }
}

struct AddShoutOutRequest: Identifiable {
    let id = UUID()
    let name: String
}

private extension View {
    /// Asks before deleting a shout-out; nothing is removed without a tap on Delete.
    func shoutOutDeleteDialog(_ item: Binding<ShoutOut?>) -> some View {
        confirmationDialog("Delete this shout-out?",
                           isPresented: Binding(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } }),
                           titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let shout = item.wrappedValue { RecognitionStore.remove(id: shout.id) }
                item.wrappedValue = nil
            }
        } message: {
            Text("It's removed from your log. This can't be undone.")
        }
    }
}

/// Add one shout-out by hand: who, why and the day.
struct AddShoutOutSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppRouter.self) private var router
    @Query(sort: \Associate.name) private var associates: [Associate]
    @State private var name: String
    @State private var why = ""
    @State private var date = Date()

    init(name: String) {
        _name = State(initialValue: name)
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("shoutOutName")
                    if !suggestions.isEmpty { suggestionRow }
                } header: {
                    Text("Who")
                }
                Section {
                    TextField("What they did well", text: $why, axis: .vertical)
                        .lineLimit(1...4)
                        .accessibilityIdentifier("shoutOutWhy")
                    SensitiveContentNotice(text: why)
                    DatePicker("Day", selection: $date, in: ...Date(), displayedComponents: .date)
                } header: {
                    Text("Why")
                } footer: {
                    Text(RecognitionView.privacyFooter)
                }
            }
            .navigationTitle("Shout-out")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(trimmedName.isEmpty)
                        .accessibilityIdentifier("shoutOutAddSave")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    /// Today's team and Associates whose name starts with what's typed, up to eight.
    private var suggestions: [String] {
        let all = RecognitionNames.suggestions(team: RecognitionNames.todaysTeam(), associates: associates)
        let typed = trimmedName.lowercased()
        let matches = typed.isEmpty ? all : all.filter { candidate in
            candidate.lowercased().hasPrefix(typed) || candidate.lowercased().contains(" " + typed)
        }
        return Array(matches.filter { $0.lowercased() != typed }.prefix(8))
    }

    private var suggestionRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(suggestions, id: \.self) { candidate in
                    Button(candidate) { name = candidate }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            }
        }
    }

    private func save() {
        let added = RecognitionStore.add([ShoutOut(name: trimmedName, why: why, date: date)])
        router.showToast(added > 0 ? "Shout-out saved for \(trimmedName)" : "Already in your log")
        dismiss()
    }
}

/// Before huddle shout-outs go into the log: each line as who and why, to fix or untick first.
/// Lines that don't say who stay unticked until you add a name.
struct ShoutOutReviewSheet: View {
    struct Row: Identifiable {
        let id = UUID()
        var name: String
        var why: String
        var include: Bool
    }

    let onSaved: (Int) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var rows: [Row]

    init(drafts: [Recognition.Draft], onSaved: @escaping (Int) -> Void) {
        self.onSaved = onSaved
        _rows = State(initialValue: drafts.map { Row(name: $0.name, why: $0.why, include: !$0.name.isEmpty) })
    }

    private var ready: [Row] {
        rows.filter { $0.include && !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    var body: some View {
        NavigationStack {
            Form {
                ForEach($rows) { $row in
                    Section {
                        Toggle("Save this one", isOn: $row.include)
                            .disabled(row.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        TextField("Name", text: $row.name)
                            .textInputAutocapitalization(.words)
                            .autocorrectionDisabled()
                            .onChange(of: row.name) { old, new in
                                // Typing a name for a line that had none ticks it.
                                if old.trimmingCharacters(in: .whitespaces).isEmpty && !new.trimmingCharacters(in: .whitespaces).isEmpty {
                                    $row.include.wrappedValue = true
                                }
                            }
                        TextField("Why", text: $row.why, axis: .vertical)
                            .lineLimit(1...3)
                        SensitiveContentNotice(text: row.why)
                    }
                }
                Section {
                    Text(RecognitionView.privacyFooter)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Save shout-outs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(ready.isEmpty ? "Save" : "Save \(ready.count)") { save() }
                        .fontWeight(.semibold)
                        .disabled(ready.isEmpty)
                        .accessibilityIdentifier("shoutOutSaveButton")
                }
            }
        }
    }

    private func save() {
        let now = Date()
        let added = RecognitionStore.add(ready.map { ShoutOut(name: $0.name, why: $0.why, date: now) })
        onSaved(added)
        dismiss()
    }
}
