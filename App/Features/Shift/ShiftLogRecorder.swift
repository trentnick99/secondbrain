import Foundation
import SwiftData
import SecondBrainCore

/// Records a finished shift. There's one log per day: finishing again later the same day updates it
/// (so the weekly review doesn't count a second shift), and "Notes for tomorrow" become a note in
/// Notes only when they're new or changed.
enum ShiftLogRecorder {
    /// Today's shift log, if a shift was already finished today.
    static func todaysLog(in context: ModelContext, now: Date = Date(), calendar: Calendar = .current) -> ShiftLog? {
        let logs = (try? context.fetch(FetchDescriptor<ShiftLog>())) ?? []
        return logs.filter { calendar.isDate($0.day, inSameDayAs: now) }.max { $0.endedAt < $1.endedAt }
    }

    @discardableResult
    static func record(completed: Int, carried: Int, openCommitments: Int, notes: String,
                       in context: ModelContext, now: Date = Date(), calendar: Calendar = .current) -> ShiftLog {
        let existing = todaysLog(in: context, now: now, calendar: calendar)
        let earlierNotes = existing?.reflection.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let log = existing ?? ShiftLog(day: calendar.startOfDay(for: now))
        if existing == nil { context.insert(log) }
        log.endedAt = now
        log.completedCount = completed
        log.carriedForwardCount = (existing?.carriedForwardCount ?? 0) + carried
        log.openCommitments = openCommitments
        log.reflection = notes

        let trimmed = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty && trimmed != earlierNotes {
            let note = Note(title: "Shift notes · \(RelativeDateText.mediumDate(now, calendar: calendar))", body: notes, type: .general)
            note.tags = ["shift"]
            context.insert(note)
        }
        return log
    }
}
