import SwiftData
import SwiftUI
import SecondBrainCore

/// A compact, one-hand-friendly task row with a large completion target.
struct TaskRowView: View {
    let task: TaskItem
    var showAssociate: Bool = true
    @Environment(\.modelContext) private var context

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            CompletionButton(task: task)
            VStack(alignment: .leading, spacing: 4) {
                // The title always starts at the same place; the item's type sits in the line below.
                Text(task.displayTitle)
                    .font(.body)
                    .strikethrough(task.isCompleted)
                    .foregroundStyle(task.isCompleted ? .secondary : .primary)
                    .lineLimit(2)
                metaLine
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 6) {
                if task.priority == .critical || task.priority == .high {
                    Image(systemName: "flag.fill")
                        .font(.caption2)
                        .foregroundStyle(Theme.color(for: task.priority))
                        .accessibilityLabel("\(task.priority.title) priority")
                }
            }
        }
        .padding(.vertical, 4)
        .padding(.leading, urgency != nil ? 12 : 0)
        .background(alignment: .leading) {
            // A stripe only when it matters: red for overdue or critical, amber for high priority.
            if let urgency {
                Capsule().fill(urgency).frame(width: 4).padding(.vertical, 2)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        // The row is read as one item, so the circle's action isn't reachable on its own with VoiceOver.
        // These put Complete and Next shift in the rotor's Actions wherever a task row shows.
        .accessibilityActions {
            Button(task.isCompleted ? "Mark not done" : "Mark complete") { toggleComplete() }
            // Safety items aren't pushed to another day without opening them.
            if task.isOpen && task.category != .safety {
                Button("Next shift") { moveToNextShift() }
            }
        }
    }

    private var urgency: Color? { TaskUrgency.color(for: task) }

    private func toggleComplete() {
        if task.isCompleted {
            TaskActions.reopen(task, in: context)
        } else {
            UndoableAction.complete(task, in: context)
        }
    }

    /// Your next shift (Tomorrow when that's your next shift), with Undo.
    private func moveToNextShift() {
        guard task.isOpen else { return }
        let choices = TaskActions.pushChoices(for: task)
        guard let choice = choices.first(where: { $0.kind == .nextShift }) ?? choices.first(where: { $0.kind == .tomorrow })
        else { return }
        UndoableAction.push(task, to: choice, in: context)
    }

    @ViewBuilder
    private var metaLine: some View {
        let items = metaItems
        if !items.isEmpty {
            // One line when it fits; otherwise each detail on its own line instead of truncating them all.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    ForEach(items, id: \.text) { metaLabel($0) }
                }
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(items, id: \.text) { metaLabel($0) }
                }
            }
        }
    }

    private func metaLabel(_ item: Meta) -> some View {
        HStack(spacing: 3) {
            Image(systemName: item.icon).imageScale(.small).accessibilityHidden(true)
            Text(item.text)
        }
        .font(.caption)
        .foregroundStyle(item.color)
        .lineLimit(1)
    }

    private struct Meta { let text: String; let icon: String; let color: Color }

    private var metaItems: [Meta] {
        var items: [Meta] = []
        let now = Date()
        if task.kind != .task {
            items.append(Meta(text: task.kind.shortTitle, icon: task.kind.systemImage,
                              color: task.kind == .issue ? Theme.warning : Theme.accent))
        }
        if let due = task.dueDate, task.isOpen {
            let overdue = task.isOverdue(now: now)
            items.append(Meta(text: RelativeDateText.dueText(due: due, hasTime: task.hasDueTime, now: now, calendar: .current),
                              icon: overdue ? "exclamationmark.circle" : "calendar",
                              color: overdue ? Theme.danger : .secondary))
        } else if let done = task.completedAt, task.isCompleted {
            items.append(Meta(text: "Done \(RelativeDateText.timeText(done, calendar: .current))", icon: "checkmark", color: .secondary))
        }
        if showAssociate, let name = task.associate?.name {
            items.append(Meta(text: name, icon: "person", color: .secondary))
        }
        if task.isAwaitingConfirmation {
            items.append(Meta(text: task.delegatedTo.isEmpty ? "Waiting" : "Waiting on \(task.delegatedTo)", icon: "hourglass", color: Theme.warning))
        }
        if task.isRecurring {
            items.append(Meta(text: "Repeats", icon: "repeat", color: .secondary))
        }
        if let reminder = task.reminderDate, task.isOpen, reminder > now, task.dueDate == nil {
            items.append(Meta(text: RelativeDateText.dueText(due: reminder, hasTime: true, now: now, calendar: .current), icon: "bell", color: .secondary))
        }
        return items
    }
}

struct CompletionButton: View {
    let task: TaskItem
    @Environment(\.modelContext) private var context

    var body: some View {
        Button {
            if task.isCompleted {
                TaskActions.reopen(task, in: context)
            } else {
                withAnimation(.snappy) { UndoableAction.complete(task, in: context) }
            }
        } label: {
            Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                .font(.title2)
                .foregroundStyle(task.isCompleted ? Theme.success : (TaskUrgency.color(for: task) ?? .secondary).opacity(task.isOpen ? 0.9 : 0.4))
                .frame(width: 44, height: 44, alignment: .topLeading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.success, trigger: task.isCompleted)
        .accessibilityLabel(task.isCompleted ? "Mark not done" : "Mark complete")
    }
}

/// How pressing an open task is, as a color: red when overdue or critical, amber when high priority.
enum TaskUrgency {
    static func color(for task: TaskItem, now: Date = Date()) -> Color? {
        guard task.isOpen, task.status != .inbox else { return nil }
        if task.priority == .critical || task.isOverdue(now: now) { return Theme.danger }
        if task.priority == .high { return Theme.warning }
        return nil
    }
}
