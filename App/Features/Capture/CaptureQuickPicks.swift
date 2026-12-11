import SwiftUI
import SecondBrainCore

/// "Already on your list": shown in Quick Capture when an open task looks like what you're typing.
/// Saving is never blocked; it only points at the one you have.
struct SimilarTaskNotice: View {
    let match: TaskSnapshot
    var onOpen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Already on your list", systemImage: "square.on.square")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.warning)
            Text("“\(match.title)”\(whenText)")
                .font(.subheadline)
                .lineLimit(2)
            HStack {
                Button("Open it", action: onOpen)
                    .font(.subheadline.weight(.semibold))
                    .accessibilityIdentifier("captureSimilarOpen")
                Spacer()
                Text("Save adds another")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.warning.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("captureSimilarNotice")
        .transition(.opacity)
    }

    /// " · Today 3:00 PM", " · Overdue · Mon", " · in your Inbox", " · waiting on Jordan", " · no date".
    private var whenText: String {
        if match.status == .inbox { return " · in your Inbox" }
        if match.isAwaitingConfirmation, let who = match.delegatedTo { return " · waiting on \(who)" }
        guard let due = match.dueDate else { return " · no date" }
        return " · " + RelativeDateText.dueText(due: due, hasTime: match.hasDueTime, now: Date(), calendar: .current)
    }
}

/// One-tap due dates under the preview: Today, Tomorrow, Next shift (when it isn't tomorrow) and
/// No date. A date you pick here stays as you set it while you keep typing, the same as in Adjust.
struct CaptureDateChips: View {
    @Binding var draft: CaptureDraft
    /// The draft as Save will store it (with "No date? Due today" applied), so the chip that's lit
    /// is the date you'll get.
    let shown: CaptureDraft

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Image(systemName: "calendar")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                ForEach(choices) { choice in
                    Chip(title: title(for: choice), isSelected: isChosen(choice)) { pick(choice) }
                        .accessibilityIdentifier("captureDate-\(choice.kind.rawValue)")
                        .accessibilityHint("Due \(choice.detail)")
                }
                Chip(title: "No date", isSelected: shown.dueDate == nil) { clear() }
                    .accessibilityIdentifier("captureDate-none")
            }
            .padding(.trailing, 24)
        }
        .trailingFade()
    }

    private var choices: [QuickDate] {
        QuickDates.captureChoices(now: Date(), calendar: .current, schedule: AppSettings.shiftSchedule)
    }

    /// "Today", "Tomorrow" (or "Tomorrow · off"), "Next shift · Mon".
    private func title(for choice: QuickDate) -> String {
        switch choice.kind {
        case .tomorrow: return choice.detail.hasSuffix("day off") ? "Tomorrow · off" : "Tomorrow"
        case .nextShift: return "Next shift · " + RelativeDateText.weekdayShort(choice.date, calendar: .current)
        default: return choice.title
        }
    }

    private func isChosen(_ choice: QuickDate) -> Bool {
        shown.dueDate.map { Calendar.current.isDate($0, inSameDayAs: choice.date) } ?? false
    }

    /// Moves the due day and keeps any time you said ("at 3"). A reminder moves with it.
    private func pick(_ choice: QuickDate) {
        let wasDefault = draft.reminderDate == nil || draft.reminderIsDefault
        let result = Rescheduler.move(dueDate: draft.dueDate, hasDueTime: draft.hasDueTime, reminderDate: draft.reminderDate,
                                      to: choice.date, now: Date(),
                                      defaultReminderMinutes: AppSettings.effectiveDefaultReminderMinutes, calendar: .current)
        draft.dueDate = result.dueDate
        draft.hasDueTime = result.hasDueTime
        draft.locked.insert(.due)
        if result.reminderDate != draft.reminderDate {
            draft.reminderDate = result.reminderDate
            draft.reminderIsDefault = wasDefault && result.reminderDate != nil
            draft.locked.insert(.reminder)
        }
        draft.ambiguities.removeAll { $0.field == .date }
    }

    /// No date: it stays undated, even with "No date? Due today" on. A default reminder goes with
    /// the date; one you set stays.
    private func clear() {
        draft.dueDate = nil
        draft.hasDueTime = false
        draft.locked.insert(.due)
        if draft.reminderIsDefault, draft.reminderDate != nil {
            draft.reminderDate = nil
            draft.reminderIsDefault = false
            draft.locked.insert(.reminder)
        }
        draft.ambiguities.removeAll { $0.field == .date }
    }
}
