import SwiftData
import UIKit
import SwiftUI
import SecondBrainCore

/// The Undo offered for a few seconds after a quick action (complete, archive, move), so a mistap on
/// the floor costs one tap to fix. Only the latest action can be undone, and nothing is kept once
/// the toast goes away.
@MainActor
@Observable
final class UndoCenter {
    static let shared = UndoCenter()

    struct Offer: Identifiable {
        let id = UUID()
        let message: String
        let states: [TaskUndoState]
    }

    private(set) var offer: Offer?
    private var timer: Task<Void, Never>?
    /// How long Undo stays on screen: longer with VoiceOver on, so there's time to hear it and reach the
    /// button, and longer in UI tests so a slow simulator can still reach it.
    static var seconds: UInt64 {
        if PersistenceController.isUITesting { return 15 }
        return UIAccessibility.isVoiceOverRunning ? 15 : 5
    }

    /// Shows "message · Undo". `states` is how the tasks looked before the action.
    func show(_ message: String, states: [TaskUndoState]) {
        guard !states.isEmpty else { return }
        timer?.cancel()
        AppRouter.shared.toast = nil   // one message at a time: the newest wins
        let next = Offer(message: message, states: states)
        let id = next.id
        withAnimation(.snappy) { offer = next }
        // VoiceOver users hear what happened and that Undo is there.
        if UIAccessibility.isVoiceOverRunning {
            AccessibilityNotification.Announcement("\(message). Undo available.").post()
        }
        timer = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UndoCenter.seconds * 1_000_000_000)
            guard !Task.isCancelled else { return }
            self?.clear(id)
        }
    }

    /// Takes the last action back. Returns how many tasks were put back.
    @discardableResult
    func undo(in context: ModelContext) -> Int {
        guard let current = offer else { return 0 }
        timer?.cancel()
        withAnimation(.easeOut) { offer = nil }
        return TaskUndo.restore(current.states, in: context)
    }

    func dismiss() {
        timer?.cancel()
        guard offer != nil else { return }
        withAnimation(.easeOut) { offer = nil }
    }

    private func clear(_ id: UUID) {
        guard offer?.id == id else { return }
        withAnimation(.easeOut) { offer = nil }
    }
}

/// Runs an action on one task and offers Undo for it.
@MainActor
enum UndoableAction {
    /// Completes the task and shows "Done: …  Undo".
    static func complete(_ task: TaskItem, in context: ModelContext) {
        let before = TaskUndo.capture([task])
        let title = task.displayTitle
        if TaskActions.complete(task, in: context) {
            UndoCenter.shared.show("Done: \(title)", states: before)
        }
    }

    /// Archives the task and shows "Archived  Undo".
    static func archive(_ task: TaskItem, in context: ModelContext) {
        let before = TaskUndo.capture([task])
        TaskActions.archive(task, in: context)
        UndoCenter.shared.show("Archived", states: before)
    }

    /// Moves the task to a quick choice and shows where it went, with Undo.
    static func push(_ task: TaskItem, to choice: QuickDate, in context: ModelContext) {
        let before = TaskUndo.capture([task])
        TaskActions.push(task, to: choice, in: context)
        let message = choice.kind == .laterToday ? "Moved to \(choice.detail)" : "Moved to \(choice.title.lowercased()) · \(choice.detail)"
        UndoCenter.shared.show(message, states: before)
    }

    /// Moves the tasks to a day (each keeps its time of day) and offers Undo.
    static func move(_ tasks: [TaskItem], to day: Date, in context: ModelContext) {
        let before = TaskUndo.capture(tasks)
        guard TaskActions.move(tasks, to: day, in: context) > 0 else { return }
        UndoCenter.shared.show("Moved to \(RelativeDateText.mediumDate(day, calendar: .current))", states: before)
    }

    /// Makes the task due today and offers Undo.
    static func dueToday(_ task: TaskItem, in context: ModelContext) {
        let before = TaskUndo.capture([task])
        TaskActions.reschedule(task, to: Date(), in: context)
        UndoCenter.shared.show("Due today", states: before)
    }
}

/// Shows the Undo toast. On the root view, and on full-screen sheets that list tasks, so it's
/// visible where the action happened.
struct UndoToastHost: ViewModifier {
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context

    private var center: UndoCenter { UndoCenter.shared }

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if router.toast == nil, let offer = center.offer {
                    UndoToastView(message: offer.message) { undo() }
                        .id(offer.id)
                }
            }
            .onChange(of: router.toast) { _, message in
                // A newer message replaces the Undo instead of stacking on it.
                if message != nil { center.dismiss() }
            }
    }

    private func undo() {
        let count = center.undo(in: context)
        if count == 0 { router.showToast("Couldn't undo that") }
    }
}

struct UndoToastView: View {
    let message: String
    let undo: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Theme.success)
                .accessibilityHidden(true)
            Text(message)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .truncationMode(.middle)
            Button(action: undo) {
                Text("Undo")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.accent)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("undoToastButton")
            .accessibilityHint("Takes back the last change")
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .padding(.vertical, 2)
        .background(.thinMaterial, in: Capsule())
        .padding(.horizontal, 24)
        .padding(.bottom, 96)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .accessibilityElement(children: .contain)
    }
}

extension View {
    /// Shows the Undo toast over this view.
    func undoToastHost() -> some View { modifier(UndoToastHost()) }
}
