import AppIntents
import Foundation
import SecondBrainCore

/// Ticks or unticks one start-of-shift step. Used by the Start of shift widget's checkboxes (runs in
/// the widget process). The step's shift `day` comes along, so a tap after that shift is over does
/// nothing instead of ticking the next one.
struct ToggleShiftStepIntent: AppIntent {
    static var title: LocalizedStringResource = "Tick Start-of-Shift Step"
    static var description = IntentDescription("Ticks or unticks one of your Coach Spark start-of-shift steps.")
    static var isDiscoverable: Bool = false

    @Parameter(title: "Step Identifier")
    var stepID: String

    @Parameter(title: "Shift Day")
    var day: String

    @Parameter(title: "Done")
    var done: Bool

    init() {
        self.stepID = ""
        self.day = ""
        self.done = true
    }

    init(stepID: String, day: String, done: Bool) {
        self.stepID = stepID
        self.day = day
        self.done = done
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard !stepID.isEmpty else { return .result() }
        ShiftStartStore.set(stepID, done: done, day: day.isEmpty ? nil : day)
        return .result()
    }
}
