import SwiftUI

// MARK: - Opening a task without losing the sheet you're in

/// Pushes a task in the current sheet's own navigation. Set by `.pushesTasks()` inside a sheet.
struct OpenTaskAction {
    let push: (UUID) -> Void
}

private struct OpenTaskInPlaceKey: EnvironmentKey {
    static let defaultValue: OpenTaskAction? = nil
}

extension EnvironmentValues {
    /// Set inside sheets: opening a task pushes it there instead of replacing the sheet.
    var openTaskInPlace: OpenTaskAction? {
        get { self[OpenTaskInPlaceKey.self] }
        set { self[OpenTaskInPlaceKey.self] = newValue }
    }
}

extension AppRouter {
    /// Opens a task. Inside a sheet it's pushed in that sheet's navigation, so typed text and the sheet stay;
    /// elsewhere it opens as the task sheet.
    func openTask(_ id: UUID, inPlace: OpenTaskAction?) {
        if let inPlace {
            inPlace.push(id)
        } else {
            open(.task(id))
        }
    }
}

/// Put on the root view inside a sheet's NavigationStack. Tasks opened from inside the sheet are pushed here.
struct PushesTasks: ViewModifier {
    @State private var pushed: UUID?

    func body(content: Content) -> some View {
        content
            .environment(\.openTaskInPlace, OpenTaskAction { id in pushed = id })
            .navigationDestination(item: $pushed) { id in
                PushedTaskDetail(taskID: id)
                    .environment(\.openTaskInPlace, OpenTaskAction { next in pushed = next })
            }
    }
}

extension View {
    /// Tasks opened inside this sheet push in its own navigation instead of replacing the sheet.
    func pushesTasks() -> some View { modifier(PushesTasks()) }
}

/// A task pushed inside a sheet (no navigation stack of its own).
struct PushedTaskDetail: View {
    let taskID: UUID
    @Environment(\.modelContext) private var context

    var body: some View {
        if let task = TaskActions.task(with: taskID, in: context) {
            TaskDetailView(task: task)
        } else {
            ContentUnavailableView("Task not found", systemImage: "questionmark.circle",
                                   description: Text("It may have been deleted."))
        }
    }
}

// MARK: - Holding outside routes while a sheet has unsaved work

extension Route {
    /// What's waiting, for the banner in a sheet with unsaved work.
    var waitingTitle: String {
        switch self {
        case .tab(let tab): return tab.title
        case .capture: return "Quick Capture"
        case .task: return "A task"
        case .shift: return "End My Shift"
        case .planner: return "My day and week"
        case .weeklyReview: return "Weekly review"
        case .settings: return "Settings"
        case .overdue: return "Overdue tasks"
        case .storeTerms: return "Store terms"
        case .seasonPlanner: return "Season planner"
        case .role: return "Your role"
        case .routines: return "Recurring tasks"
        case .importNotes: return "Import notes"
        case .standards: return "Standards"
        case .floorWalk: return "Floor walk"
        case .huddle: return "Huddle"
        case .timeline: return "Shift timeline"
        case .setupFile: return "A setup file"
        }
    }
}

/// For a sheet that can hold typed work (Quick Capture, Import notes, Huddle). While it has unsaved work,
/// something opened from outside (a notification, widget or Siri) waits instead of replacing the sheet,
/// and opens when the sheet closes. A banner says what's waiting. Put it outside the sheet's NavigationStack.
struct HoldsOutsideRoutes: ViewModifier {
    let key: String
    let hasUnsavedWork: Bool
    @Environment(AppRouter.self) private var router

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) {
                if let route = router.heldRoute {
                    HeldRouteBanner(title: route.waitingTitle) { router.heldRoute = nil }
                }
            }
            .onAppear { update(hasUnsavedWork) }
            .onChange(of: hasUnsavedWork) { _, now in update(now) }
            .onDisappear { router.unsavedWork.remove(key) }
    }

    private func update(_ unsaved: Bool) {
        if unsaved {
            router.unsavedWork.insert(key)
        } else {
            router.unsavedWork.remove(key)
        }
    }
}

extension View {
    /// While `hasUnsavedWork`, outside routes wait for this sheet to close instead of replacing it.
    func holdsOutsideRoutes(_ key: String, while hasUnsavedWork: Bool) -> some View {
        modifier(HoldsOutsideRoutes(key: key, hasUnsavedWork: hasUnsavedWork))
    }
}

private struct HeldRouteBanner: View {
    let title: String
    let onCancel: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "clock.arrow.circlepath")
                .foregroundStyle(Theme.accent)
                .accessibilityHidden(true)
            Text("\(title) is waiting. It opens when you close this.")
                .font(.footnote)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Not now", action: onCancel)
                .font(.footnote.weight(.semibold))
                .frame(minHeight: 44)
                .accessibilityHint("Drops what was waiting. What you typed here stays.")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .background(.bar)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("heldRouteBanner")
    }
}
