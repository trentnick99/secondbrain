import Foundation
import Observation
import SwiftUI
import SecondBrainCore

enum AppTab: String, Hashable, CaseIterable {
    case home, tasks, planner, associates, notes

    var title: String {
        switch self {
        case .home: return "Home"
        case .tasks: return "Tasks"
        case .planner: return "Planner"
        case .associates: return "Associates"
        case .notes: return "Notes"
        }
    }

    var systemImage: String {
        switch self {
        case .home: return "house.fill"
        case .tasks: return "checklist"
        case .planner: return "list.bullet.clipboard.fill"
        case .associates: return "person.2.fill"
        case .notes: return "note.text"
        }
    }
}

enum Route: Equatable {
    case tab(AppTab)
    case capture(CaptureKind?)
    case task(UUID)
    case shift
    case planner
    case weeklyReview
    case settings
    case overdue
    case storeTerms(String?)
    case seasonPlanner
    case role
    case routines
    case importNotes(String?, mode: ImportMode = .paste)
    case standards(String?)
    case floorWalk
    case huddle
    case timeline
    /// A setup file opened from Messages, AirDrop, Mail or Files (`incomingSetup`).
    case setupFile
}

/// The one sheet on screen. Exactly one can be open, so a new route replaces whatever was showing
/// instead of two sheets fighting over the screen.
enum ActiveSheet: Identifiable, Equatable {
    case capture, task(UUID), endShift, planner, weeklyReview, settings, storeTerms, seasonPlanner, role, routines,
         importNotes, standards, floorWalk, huddle, timeline, setupFile

    var id: String {
        if case .task(let id) = self { return "task-" + id.uuidString }
        return String(describing: self)
    }
}

/// App-wide navigation state: selected tab, the open sheet, and a transient confirmation toast.
@MainActor
@Observable
final class AppRouter {
    static let shared = AppRouter()

    var selectedTab: AppTab = .home
    var sheet: ActiveSheet?
    var captureKind: CaptureKind?
    /// Text to pre-fill in Quick Capture (from a `secondbrain://capture?text=` link). Never saved automatically.
    var captureText: String?
    var importText: String?
    var importMode: ImportMode = .paste
    var standardsQuery: String?
    var storeTermsQuery: String?
    var taskFilterRequest: TaskFilter?
    /// Something to open in the Planner once it's showing (from Siri or a notification).
    var plannerAction: PlannerAction?
    /// A repeating task whose "Stop repeating?" question is waiting on screen (asked from Home's long-press menu).
    var stopRepeatingTask: UUID?
    var toast: String?
    private var toastTask: Task<Void, Never>?
    /// Sheets with unsaved typed work right now (Quick Capture, Import notes, Huddle). While any is open,
    /// a route from outside waits instead of replacing the sheet.
    var unsavedWork: Set<String> = []
    /// A route that came in while a sheet had unsaved work. It opens when that sheet closes.
    var heldRoute: Route?
    /// A setup file that was opened, read and waiting to be shown (see IncomingSetup.swift).
    var incomingSetup: IncomingSetup?

    func open(_ route: Route) {
        if sheet != nil && !unsavedWork.isEmpty {
            heldRoute = route
            return
        }
        switch route {
        case .tab(let tab):
            sheet = nil
            selectedTab = tab
        case .capture(let kind):
            captureKind = kind
            captureText = nil
            sheet = .capture
        case .task(let id):
            sheet = .task(id)
        case .shift:
            sheet = .endShift
        case .planner:
            sheet = .planner
        case .weeklyReview:
            sheet = .weeklyReview
        case .settings:
            sheet = .settings
        case .overdue:
            sheet = nil
            selectedTab = .tasks
            taskFilterRequest = .overdue
        case .storeTerms(let query):
            storeTermsQuery = query
            sheet = .storeTerms
        case .seasonPlanner:
            sheet = .seasonPlanner
        case .role:
            sheet = .role
        case .routines:
            sheet = .routines
        case .importNotes(let text, let mode):
            importText = text
            importMode = mode
            sheet = .importNotes
        case .standards(let query):
            standardsQuery = query
            sheet = .standards
        case .floorWalk:
            sheet = .floorWalk
        case .huddle:
            sheet = .huddle
        case .timeline:
            sheet = .timeline
        case .setupFile:
            sheet = .setupFile
        }
    }

    /// Called when the open sheet goes away: opens anything that was waiting for it.
    func sheetDidDismiss() {
        guard sheet == nil else { return }
        unsavedWork.removeAll()
        if let route = heldRoute {
            heldRoute = nil
            open(route)
        }
    }

    func open(url: URL) {
        // A setup file tapped in Messages, AirDrop, Mail or Files (IncomingSetup.swift).
        if SetupFile.opening(url, deepLinkScheme: DeepLink.scheme) == .file {
            openSetupFile(url)
            return
        }
        guard url.scheme == DeepLink.scheme else { return }
        let host = url.host ?? ""
        let parts = url.pathComponents.filter { $0 != "/" }
        switch host {
        case "capture":
            open(.capture(nil))
            captureText = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first { $0.name == "text" }?.value
        case "review": open(.weeklyReview)
        case "settings": open(.settings)
        case "home": open(.tab(.home))
        case "tasks": open(.tab(.tasks))
        case "matrix": open(.tab(.tasks))   // links from older widgets
        case "associates": open(.tab(.associates))
        case "notes": open(.tab(.notes))
        case "team":
            open(.tab(.planner))
            plannerAction = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first { $0.name == "do" }?.value.flatMap(PlannerAction.init(rawValue:))
        case "shift": open(.shift)
        case "planner": open(.planner)
        case "overdue": open(.overdue)
        case "season": open(.seasonPlanner)
        case "role": open(.role)
        case "routines": open(.routines)
        case "import":
            open(.importNotes(URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first { $0.name == "text" }?.value))
        case "walknotes":
            open(.importNotes(nil, mode: .speak))
        case "walk":
            open(.floorWalk)
        case "huddle":
            open(.huddle)
        case "timeline":
            open(.timeline)
        case "standards", "ask":
            open(.standards(URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first { $0.name == "q" }?.value))
        case "terms":
            let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first { $0.name == "q" }?.value
            open(.storeTerms(query))
        case "task":
            if let first = parts.first, let id = UUID(uuidString: first) { open(.task(id)) }
        default: open(.tab(.home))
        }
    }

    func dismissSheet() { sheet = nil }

    func showToast(_ message: String) {
        toastTask?.cancel()
        withAnimation(.snappy) { toast = message }
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut) { self?.toast = nil }
        }
    }
}

/// What the Planner can open by itself: from Siri, Shortcuts or a notification.
enum PlannerAction: String {
    case checkIn = "checkin"
    case closeOut = "closeout"
    case planDay = "plan"
}
