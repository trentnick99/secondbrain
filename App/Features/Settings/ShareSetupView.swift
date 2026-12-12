import SwiftData
import SwiftUI
import UniformTypeIdentifiers
import SecondBrainCore

/// Settings › Share your setup: send your Planner teams, key tasks by job, day templates, repeating
/// tasks and Standards lists to another coach or team lead as one file, or add theirs. No names,
/// notes, follow-ups or day plans are ever in the file.
struct ShareSetupView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var package = SetupPackage()
    @State private var entries: [SetupPackage.Entry] = []
    /// Entry id → the name it mentions; these start unticked.
    @State private var mentions: [String: String] = [:]
    @State private var selected: Set<String> = []
    @State private var fileURL: URL?
    @State private var showImporter = false
    @State private var incoming: SetupPackage?
    @State private var message: String?

    var body: some View {
        NavigationStack {
            form
                .navigationTitle("Share your setup")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
                .onAppear { if entries.isEmpty { load() } }
                .onChange(of: selected) { _, _ in writeFile() }
                // .coachsetup files, and plain .json setups saved by earlier versions.
                .fileImporter(isPresented: $showImporter, allowedContentTypes: [.coachSetup, .json]) { read($0) }
                .navigationDestination(item: $incoming) { setup in
                    SetupImportView(package: setup) { summary in
                        incoming = nil
                        message = summary
                    }
                }
                .alert("Coach Spark", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text(message ?? "")
                }
        }
    }

    private var form: some View {
        Form {
            Section {
                Text("Hand your setup to another coach or team lead, or keep it for a new phone. They choose what to add, and nothing of theirs is replaced.")
                    .font(.subheadline)
            }
            ForEach(SetupPackage.Part.allCases, id: \.self) { part in
                partSection(part)
            }
            shareSection
            addSection
        }
    }

    @ViewBuilder
    private func partSection(_ part: SetupPackage.Part) -> some View {
        let items = entries.filter { $0.part == part }
        if !items.isEmpty {
            Section {
                ForEach(items) { entry in
                    SetupEntryRow(title: entry.title, detail: entry.detail, isOn: selected.contains(entry.id),
                                  warning: mentions[entry.id].map { "Mentions \($0), so it's unticked" }) {
                        if selected.contains(entry.id) { selected.remove(entry.id) } else { selected.insert(entry.id) }
                    }
                    .accessibilityIdentifier("shareSetupItem-\(entry.title)")
                }
            } header: {
                Label(part.title, systemImage: part.systemImage)
            }
        }
    }

    private var shareSection: some View {
        Section {
            if let fileURL, !selected.isEmpty {
                ShareLink(item: fileURL) {
                    Label("Share \(selected.count) item\(selected.count == 1 ? "" : "s")…", systemImage: "square.and.arrow.up")
                }
                .accessibilityIdentifier("shareSetupButton")
            } else {
                Label("Tick something to share", systemImage: "square.and.arrow.up")
                    .foregroundStyle(.secondary)
            }
        } footer: {
            Text("Saved as “\(SetupFile.displayName)” to send by AirDrop, Messages, email or Files. They can open it straight into Coach Spark (in Messages or Mail: open it, tap Share, then Coach Spark). Never included: associates or anyone's name on your plans, notes, follow-ups, call-offs, who's working, who had which assignment, task details or history. Day templates keep each job's assignment (like “Unloader TA: Unload, Zone”) without names. Anything that mentions someone on your team starts unticked; check it before you tick it.")
        }
    }

    private var addSection: some View {
        Section {
            Button { showImporter = true } label: {
                Label("Add a setup from a file…", systemImage: "square.and.arrow.down")
            }
            .accessibilityIdentifier("importSetupButton")
        } header: {
            Text("Add a setup")
        } footer: {
            Text("Pick a setup file another coach sent you. You can also open one straight from AirDrop or Files, or from Messages or Mail with Share › Coach Spark. You'll see what's in it and choose what to add before anything changes.")
        }
    }

    // MARK: Actions

    private func load() {
        package = SetupSharing.makePackage(in: context)
        entries = package.entries()
        mentions = package.mentions(of: SetupSharing.peopleNames(in: context))
        selected = Set(entries.map(\.id)).subtracting(mentions.keys)
        writeFile()
    }

    private func writeFile() {
        let chosen = package.keeping(selected)
        fileURL = chosen.isEmpty ? nil : try? SetupSharing.writeFile(chosen)
    }

    private func read(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            // The same reading as a file tapped in Messages or Files (IncomingSetup.swift).
            switch IncomingSetupFile.read(url, tidyInbox: false) {
            case .setup(let setup): incoming = setup
            case .problem(let problem): message = problem.pickedMessage
            }
        case .failure(let error):
            message = error.localizedDescription
        }
    }
}

/// A line with a checkbox, a detail and an optional note, used to pick what to share or add.
struct SetupEntryRow: View {
    let title: String
    let detail: String
    let isOn: Bool
    var isEnabled = true
    var warning: String?
    var note: String?
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isOn ? Theme.accent : Color.secondary)
                    .font(.title3)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundStyle(isEnabled ? Color.primary : Color.secondary)
                    if !detail.isEmpty {
                        Text(detail).font(.caption).foregroundStyle(.secondary)
                    }
                    if let warning {
                        Label(warning, systemImage: "person.crop.circle.badge.exclamationmark")
                            .font(.caption)
                            .foregroundStyle(Theme.warning)
                    }
                    if let note {
                        Text(note).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Another coach's setup: what's in it, what's already on this iPhone, and what to add.
struct SetupImportView: View {
    let package: SetupPackage
    let onAdded: (String) -> Void

    @Environment(\.modelContext) private var context
    @State private var rows: [SetupMerge.Row] = []
    @State private var selected: Set<String> = []
    @State private var confirming = false
    @State private var loaded = false

    var body: some View {
        Form {
            Section {
                Text(madeText).font(.subheadline)
                if package.isNewer {
                    Text("It was made with a newer version of Coach Spark, so a few parts may be left out.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } footer: {
                Text("Nothing on your iPhone is replaced or deleted. A job you already have only gets the key tasks it's missing, repeating tasks start today, and lists go in Standards. Adding a team makes your team list your own, the same as Edit teams.")
            }
            ForEach(SetupPackage.Part.allCases, id: \.self) { part in
                partSection(part)
            }
        }
        .navigationTitle("Add a setup")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Add (\(selected.count))") { confirming = true }
                    .disabled(selected.isEmpty)
                    .accessibilityIdentifier("addSetupButton")
            }
        }
        .confirmationDialog(confirmTitle, isPresented: $confirming, titleVisibility: .visible) {
            Button("Add to my setup") { add() }
        } message: {
            Text("You can change or delete any of it afterwards.")
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            rows = SetupMerge.preview(package, current: SetupSharing.current(in: context))
            selected = Set(rows.filter(\.canAdd).map(\.id))
        }
    }

    @ViewBuilder
    private func partSection(_ part: SetupPackage.Part) -> some View {
        let items = rows.filter { $0.entry.part == part }
        if !items.isEmpty {
            Section {
                ForEach(items) { row in
                    SetupEntryRow(title: row.entry.title, detail: row.entry.detail, isOn: selected.contains(row.id),
                                  isEnabled: row.canAdd, note: row.note) {
                        if selected.contains(row.id) { selected.remove(row.id) } else { selected.insert(row.id) }
                    }
                    .accessibilityIdentifier("addSetupItem-\(row.entry.title)")
                }
            } header: {
                Label(part.title, systemImage: part.systemImage)
            }
        }
    }

    private var madeText: String {
        var text = "Made \(package.createdAt.formatted(date: .abbreviated, time: .omitted))"
        if !package.areas.isEmpty { text += " for " + package.areas.joined(separator: " + ") }
        let new = rows.filter(\.canAdd).count
        text += ". \(new) of \(rows.count) \(rows.count == 1 ? "thing is" : "things are") new to this iPhone."
        return text
    }

    private var confirmTitle: String {
        "Add \(selected.count) thing\(selected.count == 1 ? "" : "s") to your setup?"
    }

    private func add() {
        let result = SetupSharing.add(package, selected: selected, in: context)
        PlannerSync.plansChanged()
        onAdded(result.summary)
    }
}
