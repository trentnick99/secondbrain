import SwiftUI

struct WatchHomeView: View {
    private let store = WatchStore.shared
    @State private var note = ""
    @State private var quickTask = ""
    @State private var confirming: WatchItem?
    /// What was just sent, shown under the fields.
    @State private var sent: String?
    @State private var now = Date()

    var body: some View {
        NavigationStack {
            List {
                if !store.shiftLabel.isEmpty || store.total > 0 {
                    Section {
                        VStack(alignment: .leading, spacing: 4) {
                            if let end = store.shiftEnd, end > Date() {
                                Text(timerInterval: Date()...end, countsDown: true)
                                    .font(.title3.monospacedDigit().weight(.semibold))
                            }
                            Text([store.shiftLabel, store.total > 0 ? "\(store.done) of \(store.total) done" : ""]
                                .filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                WatchShiftStartSection(store: store, now: now)   // start-of-shift steps, near the shift's start

                // The Planner's block going on now (or next), from the iPhone. `now` ticks each minute.
                let planner = store.planner(at: now)
                ForEach(planner.blocks) { block in
                    Section {
                        Text(planner.isNext ? "Starts \(block.start.formatted(date: .omitted, time: .shortened))"
                                            : "Until \(block.end.formatted(date: .omitted, time: .shortened))")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        ForEach(Array(block.lines.enumerated()), id: \.offset) { _, line in
                            Text(line).font(.footnote)
                        }
                    } header: {
                        Text("\(block.team) · \(block.title)")
                    }
                }

                if !store.checkIn.isEmpty {
                    NavigationLink {
                        WatchCheckInView(store: store)
                    } label: {
                        Label("Check in", systemImage: "checklist")
                    }
                }

                Section("Top three") {
                    if store.items.isEmpty {
                        Text(store.updated == nil ? "Open Coach Spark on your iPhone to sync." : "Nothing open. Nice work.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(store.items) { item in
                        Button { confirming = item } label: {
                            Label(item.title, systemImage: item.safety ? "shield.lefthalf.filled" : "circle")
                                .font(.footnote)
                        }
                    }
                }

                Section {
                    TextField("Quick note", text: $note)
                        .onSubmit {
                            guard !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                            store.addNote(note)
                            note = ""
                            sent = "Sent to Notes on your iPhone."
                        }
                    TextField("Quick task", text: $quickTask)
                        .onSubmit {
                            guard !quickTask.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                            store.addToInbox(quickTask)
                            quickTask = ""
                            sent = "Sent to your Inbox on your iPhone."
                        }
                    if let sent {
                        Text(sent)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } footer: {
                    Text("Saved exactly as you say it. A quick task goes to your Inbox with no date, to sort on your iPhone.")
                }
            }
            .navigationTitle("Coach Spark")
            .task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(60))
                    now = Date()
                }
            }
            .alert("Done or next shift?", isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }),
                   presenting: confirming) { item in
                Button("Mark done") { store.complete(item) }
                // Safety items aren't pushed to another day from the wrist.
                if !item.safety { Button("Next shift") { store.moveToNextShift(item) } }
                Button("Cancel", role: .cancel) {}
            } message: { item in
                Text(item.title)
            }
        }
    }
}

/// Mid-shift check-in on the watch: tap a piece once for done, again for behind, again to clear.
/// Each tap is sent to the iPhone, which saves it to the Planner.
struct WatchCheckInView: View {
    let store: WatchStore

    var body: some View {
        List {
            ForEach(store.checkIn) { team in
                Section(team.name) {
                    ForEach(team.people) { person in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(person.name).font(.headline)
                            ForEach(person.pieces, id: \.text) { piece in
                                Button {
                                    store.cycle(team: team.id, person: person.id, piece: piece.text)
                                } label: {
                                    Label(piece.text, systemImage: icon(piece.status))
                                        .foregroundStyle(color(piece.status))
                                }
                                .buttonStyle(.plain)
                                .accessibilityValue(piece.status == "done" ? "Done" : piece.status == "behind" ? "Behind" : "Not marked")
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Check in")
    }

    private func icon(_ status: String) -> String {
        switch status {
        case "done": return "checkmark.circle.fill"
        case "behind": return "exclamationmark.triangle.fill"
        default: return "circle"
        }
    }

    private func color(_ status: String) -> Color {
        switch status {
        case "done": return .green
        case "behind": return .orange
        default: return .primary
        }
    }
}
