import SwiftUI

struct WatchHomeView: View {
    private let store = WatchStore.shared
    @State private var note = ""
    @State private var confirming: WatchItem?
    @State private var sentNote = false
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
                            store.addNote(note)
                            note = ""
                            sentNote = true
                        }
                    if sentNote {
                        Text("Sent to Notes on your iPhone.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } footer: {
                    Text("Saved exactly as you say it.")
                }
            }
            .navigationTitle("Coach Spark")
            .task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(60))
                    now = Date()
                }
            }
            .alert("Mark done?", isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }),
                   presenting: confirming) { item in
                Button("Done") { store.complete(item) }
                Button("Cancel", role: .cancel) {}
            } message: { item in
                Text(item.title)
            }
        }
    }
}
