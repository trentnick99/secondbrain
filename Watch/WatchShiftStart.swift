import SwiftUI

/// The start-of-shift steps from the iPhone, and when to show them (an hour before the shift until
/// three hours in). A step you can tick yourself is ticked here and saved on the iPhone; steps the
/// iPhone ticked from what it knows (everyone has an assignment, the top 3 is set) just show.
/// Keys must match `ShiftStartStore.watchPayload` in the iPhone app.
struct WatchShiftStart: Hashable {
    struct Step: Identifiable, Hashable {
        let id: String
        let title: String
        var done: Bool
        /// You can tick or untick it yourself.
        let hand: Bool
    }

    /// The shift's day, sent back with a tick so a late tap never ticks the next shift.
    let day: String
    let opens: Date
    let closes: Date
    var steps: [Step]

    init?(_ raw: [String: Any]) {
        guard let day = raw["day"] as? String, let opens = raw["opens"] as? Double,
              let closes = raw["closes"] as? Double else { return nil }
        self.day = day
        self.opens = Date(timeIntervalSince1970: opens)
        self.closes = Date(timeIntervalSince1970: closes)
        steps = (raw["steps"] as? [[String: Any]] ?? []).compactMap { step in
            guard let id = step["id"] as? String, let title = step["title"] as? String else { return nil }
            return Step(id: id, title: title, done: step["done"] as? Bool ?? false, hand: step["hand"] as? Bool ?? false)
        }
        guard !steps.isEmpty else { return nil }
    }

    func isShowing(at date: Date) -> Bool { date >= opens && date < closes }

    var doneCount: Int { steps.filter(\.done).count }
}

/// "Start of shift · 2 of 5" on the watch's home, while the steps are showing. Tap a step to tick it.
struct WatchShiftStartSection: View {
    let store: WatchStore
    let now: Date

    var body: some View {
        if let start = store.shiftStart, start.isShowing(at: now) {
            Section {
                ForEach(start.steps) { step in
                    if step.hand {
                        Button { store.tickShiftStep(step.id) } label: { label(step) }
                            .accessibilityValue(step.done ? "Done" : "Not done")
                            .accessibilityHint(step.done ? "Unticks this step" : "Ticks this step")
                    } else {
                        label(step)
                            .accessibilityValue(step.done ? "Done" : "Not done")
                    }
                }
            } header: {
                Text("Start of shift · \(start.doneCount) of \(start.steps.count)")
            }
        }
    }

    private func label(_ step: WatchShiftStart.Step) -> some View {
        Label {
            Text(step.title).font(.footnote)
        } icon: {
            Image(systemName: step.done ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(step.done ? Color.green : Color.secondary)
        }
    }
}
