@_exported import SecondBrainCore
import SwiftData
import SwiftUI
import UIKit
import UserNotifications

@main
struct SecondBrainApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @State private var router = AppRouter.shared
    @State private var lock = AppLock.shared

    init() {
        AppMaintenance.configure()
        if PersistenceController.isUITesting {
            AppGroup.defaults.set(true, forKey: SettingsKey.hasCompletedOnboarding)
            AppGroup.defaults.set(false, forKey: SettingsKey.appLockEnabled)
            if ProcessInfo.processInfo.arguments.contains("-sampleSchedule") {
                // A realistic five-shift week for screenshots: 7–5, 10–8 and 12–10, off Thursday and Friday.
                let schedule = ShiftSchedule(shifts: [.opening, .mid, .opening, .closing, nil, nil, .opening])
                AppGroup.defaults.set(ScheduleStorage.encode(schedule), forKey: SettingsKey.shiftSchedule)
            } else {
                AppGroup.defaults.removeObject(forKey: SettingsKey.shiftSchedule)   // each test starts from the default week
            }
            let arguments = ProcessInfo.processInfo.arguments
            if arguments.contains("-gmRole") {
                AppGroup.defaults.set(RoleStorage.encode(UserRole(role: .coach, areas: [StoreAreas.generalMerchandise])), forKey: SettingsKey.userRole)
            } else if arguments.contains("-stockingRole") {
                AppGroup.defaults.set(RoleStorage.encode(UserRole(role: .coach, areas: ["Stocking"])), forKey: SettingsKey.userRole)
            } else if arguments.contains("-sampleRole") {
                AppGroup.defaults.set(RoleStorage.encode(UserRole(role: .coach, areas: ["Food"])), forKey: SettingsKey.userRole)
            } else {
                AppGroup.defaults.removeObject(forKey: SettingsKey.userRole)
            }
            AppGroup.defaults.removeObject(forKey: SettingsKey.plannerTeams)   // teams follow the test's role
            AppGroup.defaults.removeObject(forKey: SettingsKey.teamPlans)      // each test starts from the sample day
            AppGroup.defaults.removeObject(forKey: SettingsKey.crossTraining)  // Who can run what starts empty
            AppGroup.defaults.removeObject(forKey: SettingsKey.coverageGoals)  // no Planner coverage goals yet
            AppGroup.defaults.removeObject(forKey: SettingsKey.importDueToday) // "No date? Due today" starts off
            for key in [SettingsKey.jobKeyTasks, SettingsKey.routinesAdded] { AppGroup.defaults.removeObject(forKey: key) } // sample key tasks only; no starter pack or routines added yet
            for key in [SettingsKey.recognitionLog, SettingsKey.shiftStartDay] { AppGroup.defaults.removeObject(forKey: key) } // no shout-outs or ticked steps yet
            AppGroup.defaults.removeObject(forKey: SettingsKey.shiftStartSteps)   // the four built-in start-of-shift steps
            // The start-of-shift card depends on the clock, so Home looks the same at any hour unless a test asks for it.
            AppGroup.defaults.set(arguments.contains("-shiftStartCard"), forKey: SettingsKey.shiftStartCard)
            if ProcessInfo.processInfo.arguments.contains("-sampleData") {
                SampleData.load(into: PersistenceController.shared.mainContext)
            }
        }
        AppLock.shared.lockIfEnabled()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .tint(Theme.accent)   // at the root so sheets inherit it too
                .environment(router)
                .environment(lock)
                .onOpenURL { url in router.open(url: url) }
                .task {
                    // Test runs only: `-openURL secondbrain://…` opens a screen at launch (used for screenshots).
                    guard PersistenceController.isUITesting else { return }
                    let args = ProcessInfo.processInfo.arguments
                    if let i = args.firstIndex(of: "-openURL"), i + 1 < args.count, let url = URL(string: args[i + 1]) {
                        // Long enough for a slow simulator to finish drawing Home (and any held route to clear).
                        try? await Task.sleep(for: .seconds(4))
                        router.open(url: url)
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: RouteRequest.notification)) { _ in
                    if let url = RouteRequest.take() { router.open(url: url) }
                }
        }
        .modelContainer(PersistenceController.shared)
        .onChange(of: scenePhase) { _, phase in
            handle(phase)
        }
        .backgroundTask(.appRefresh(AppMaintenance.refreshTaskIdentifier)) {
            await AppMaintenance.runBackgroundRefresh()
        }
    }

    private func handle(_ phase: ScenePhase) {
        switch phase {
        case .active:
            if let url = RouteRequest.take() { router.open(url: url) }
            CalendarService.shared.refresh()
            Task { await AppMaintenance.runForegroundUpkeep() }
        case .background:
            BackupService.writeAutomaticBackup(from: PersistenceController.shared.mainContext)
            AppLock.shared.lockIfEnabled()
            AppMaintenance.scheduleBackgroundRefresh()
        default:
            break
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        // The delegate must be set before launch finishes so actions tapped while the app was
        // closed (Mark Complete, Snooze) are delivered.
        UNUserNotificationCenter.current().delegate = NotificationDelegate.shared
        NotificationService.shared.registerCategories()
        return true
    }
}
