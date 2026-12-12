import SwiftData
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import UserNotifications
import SecondBrainCore

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(AppRouter.self) private var router

    @AppStorage(SettingsKey.shiftSchedule, store: AppGroup.defaults) private var scheduleJSON = ""
    @AppStorage(SettingsKey.weatherAlertsEnabled, store: AppGroup.defaults) private var weatherAlerts = false
    @AppStorage(SettingsKey.shiftLiveActivity, store: AppGroup.defaults) private var shiftLiveActivity = true
    @AppStorage(SettingsKey.reminderAtShiftStart, store: AppGroup.defaults) private var reminderAtShiftStart = SettingsDefault.reminderAtShiftStart
    @AppStorage(SettingsKey.weekStartsOn, store: AppGroup.defaults) private var weekStartsOn = SettingsDefault.weekStartsOn
    @AppStorage(SettingsKey.defaultReminderEnabled, store: AppGroup.defaults) private var defaultReminderEnabled = SettingsDefault.defaultReminderEnabled
    @AppStorage(SettingsKey.defaultReminderMinutes, store: AppGroup.defaults) private var defaultReminderMinutes = SettingsDefault.defaultReminderMinutes
    @AppStorage(SettingsKey.notifyReminders, store: AppGroup.defaults) private var notifyReminders = true
    @AppStorage(SettingsKey.notifyDeadlines, store: AppGroup.defaults) private var notifyDeadlines = true
    @AppStorage(SettingsKey.notifyOverdue, store: AppGroup.defaults) private var notifyOverdue = true
    @AppStorage(SettingsKey.notifyBriefing, store: AppGroup.defaults) private var notifyBriefing = true
    @AppStorage(SettingsKey.closeOutReminder, store: AppGroup.defaults) private var closeOutReminder = true
    @AppStorage(SettingsKey.checkInReminder, store: AppGroup.defaults) private var checkInReminder = false
    @AppStorage(SettingsKey.checkInReminderMinute, store: AppGroup.defaults) private var checkInMinute = 18 * 60
    @AppStorage(SettingsKey.overdueGraceMinutes, store: AppGroup.defaults) private var overdueGrace = SettingsDefault.overdueGraceMinutes
    @AppStorage(SettingsKey.hidePreviews, store: AppGroup.defaults) private var hidePreviews = false
    @AppStorage(SettingsKey.showBadge, store: AppGroup.defaults) private var showBadge = true
    @AppStorage(SettingsKey.appLockEnabled, store: AppGroup.defaults) private var appLockEnabled = false
    @AppStorage(SettingsKey.smartSuggestions, store: AppGroup.defaults) private var smartSuggestions = true
    @AppStorage(SettingsKey.importDueToday, store: AppGroup.defaults) private var importDueToday = false
    @AppStorage(SettingsKey.calendarEnabled, store: AppGroup.defaults) private var calendarEnabled = false
    @AppStorage(SettingsKey.iCloudSync, store: AppGroup.defaults) private var iCloudSync = false
    @AppStorage(SettingsKey.autoBackup, store: AppGroup.defaults) private var autoBackup = true
    @AppStorage(SettingsKey.appearance, store: AppGroup.defaults) private var appearance = SettingsDefault.appearance

    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined
    @State private var pendingCount = 0
    @State private var exportDocument: BackupDocument?
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var alertMessage: String?
    @State private var confirmDeleteAll = false
    @State private var confirmDeleteAllAgain = false
    @State private var showRecurring = false
    @State private var showShareSetup = false
    /// A screen opened from a search result (see `SettingsSearchView.swift`).
    @State private var searchScreen: SettingsScreen?
    @AppStorage(SettingsKey.userRole, store: AppGroup.defaults) private var roleJSON = ""
    @State private var calendarService = CalendarService.shared

    var body: some View {
        NavigationStack {
            dialogs(on: form)
        }
    }

    /// The form plus its navigation chrome. Split from `dialogs(on:)` to keep type-checking fast.
    private var form: some View {
        Form {
            shiftSection
            importSection
            notificationSection
            privacySection
            intelligenceSection
            calendarSection
            storeSection
            shareSection
            displaySection
            dataSection
            aboutSection
        }
        .settingsSearch(open: openFromSearch)
        .navigationDestination(item: $searchScreen) { SettingsScreenView(screen: $0) }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        .task { await refreshStatus() }
        .onChange(of: resyncKey) { _, _ in
            NotificationService.shared.requestResync()
            ShiftActivityController.requestRefresh()
            Task { await ShiftPlanNotifier.reschedule() }
        }
        .onChange(of: shiftLiveActivity) { _, isOn in
            if isOn { ShiftActivityController.refresh(in: context) } else { ShiftActivityController.endAll() }
        }
    }

    /// Any setting that changes which notifications are scheduled.
    private var resyncKey: [String] {
        [notifyReminders, notifyDeadlines, notifyOverdue, notifyBriefing, closeOutReminder, checkInReminder, hidePreviews, showBadge]
            .map { $0 ? "1" : "0" } + [String(overdueGrace), scheduleJSON, String(checkInMinute)]
    }

    /// The check-in time as a date for the picker; saved as minutes from midnight.
    private var checkInTime: Binding<Date> {
        Binding(get: {
            Calendar.current.startOfDay(for: Date()).addingTimeInterval(TimeInterval(checkInMinute * 60))
        }, set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            checkInMinute = max(1, (parts.hour ?? 18) * 60 + (parts.minute ?? 0))
        })
    }

    private var alertBinding: Binding<Bool> {
        Binding(get: { alertMessage != nil }, set: { if !$0 { alertMessage = nil } })
    }

    private func dialogs(on content: some View) -> some View {
        content
            .fileExporter(isPresented: $showExporter, document: exportDocument, contentType: .json,
                          defaultFilename: "CoachSpark-Backup-\(NotificationPlannerKey.today())") { result in
                if case .failure(let error) = result { alertMessage = "Export failed: \(error.localizedDescription)" }
            }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
                importBackup(result)
            }
            .alert("Coach Spark", isPresented: alertBinding) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(alertMessage ?? "")
            }
            .confirmationDialog("Delete all Coach Spark data?", isPresented: $confirmDeleteAll, titleVisibility: .visible) {
                Button("Delete Everything", role: .destructive) { confirmDeleteAllAgain = true }
            } message: {
                Text("Deletes every task and note (with their photos) and every associate, plus your Standards lists, Planner days, schedule, role, shift plan, floor walk, store location and every automatic backup on this iPhone. Notification and appearance settings stay. Export a backup first if you might want any of it later; photos aren't in backups.")
            }
            .confirmationDialog("This can't be undone.", isPresented: $confirmDeleteAllAgain, titleVisibility: .visible) {
                Button("Yes, delete all data", role: .destructive) {
                    BackupService.deleteEverything(in: context)
                    Task { await ShiftPlanNotifier.reschedule() }
                    alertMessage = "All data deleted, including automatic backups."
                }
            }
            .sheet(isPresented: $showRecurring) { RecurringListView() }
            .sheet(isPresented: $showShareSetup) { ShareSetupView() }
    }

    // MARK: Sections

    private var shiftSection: some View {
        Section {
            ScheduleEditor(scheduleJSON: $scheduleJSON, weekStartsOn: weekStartsOn)
            Picker("Week starts on", selection: $weekStartsOn) {
                ForEach(1...7, id: \.self) { day in Text(Calendar.current.weekdaySymbols[day - 1]).tag(day) }
            }
            .settingsAnchor(.weekStart)
            Toggle("Default reminder for dated items", isOn: $defaultReminderEnabled)
                .settingsAnchor(.defaultReminder)
            if defaultReminderEnabled {
                Toggle("At the start of that day's shift", isOn: $reminderAtShiftStart)
                DatePicker(reminderAtShiftStart ? "On days off" : "Default reminder time",
                           selection: minutesBinding($defaultReminderMinutes), displayedComponents: .hourAndMinute)
            }
        } header: {
            Text("Your schedule")
        } footer: {
            Text("Set each day to 7–5, 10–8, 12–10, a custom time, or Off. Coach Spark uses it for “end of shift”, “first thing” and “next shift”, sends the daily briefing at shift start on workdays only, and End My Shift carries unfinished work to your next shift. The week starts Saturday by default, matching a Saturday–Friday business week.")
        }
    }

    private var notificationSection: some View {
        Section {
            HStack {
                Label("Permission", systemImage: "bell.badge")
                Spacer()
                Text(statusText).foregroundStyle(.secondary)
            }
            .settingsAnchor(.notificationPermission)
            switch notificationStatus {
            case .notDetermined:
                Button("Allow Notifications") {
                    Task { _ = await NotificationService.shared.requestPermissionIfNeeded(); await refreshStatus() }
                }
            case .denied:
                Button("Open iOS Settings") {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                }
            default:
                EmptyView()
            }
            Toggle("Task reminders", isOn: $notifyReminders)
                .settingsAnchor(.taskReminders)
            Toggle("Deadline alerts", isOn: $notifyDeadlines)
                .settingsAnchor(.deadlineAlerts)
            Toggle("Still-open alerts", isOn: $notifyOverdue)
                .settingsAnchor(.stillOpenAlerts)
            if notifyOverdue {
                Picker("Alert after a missed deadline", selection: $overdueGrace) {
                    Text("30 minutes").tag(30)
                    Text("1 hour").tag(60)
                    Text("2 hours").tag(120)
                }
            }
            Toggle("Daily briefing at shift start", isOn: $notifyBriefing)
                .settingsAnchor(.dailyBriefing)
            Toggle("Close-out reminder before shift end", isOn: $closeOutReminder)
                .settingsAnchor(.closeOutReminder)
            Toggle("Mid-shift check-in reminder", isOn: $checkInReminder)
                .settingsAnchor(.checkInReminder)
            if checkInReminder {
                DatePicker("Check in at", selection: checkInTime, displayedComponents: .hourAndMinute)
            }
            Toggle("App icon badge", isOn: $showBadge)
                .settingsAnchor(.appBadge)
            if notificationStatus == .authorized || notificationStatus == .provisional {
                Button("Send a test notification") { Task { await NotificationService.shared.sendTest() } }
                LabeledContent("Scheduled now", value: "\(pendingCount)")
            }
        } header: {
            Text("Notifications")
        } footer: {
            Text("Reminders are scheduled on your iPhone ahead of time, so they arrive without an internet connection and even when the app is closed. iOS allows up to 64 pending alerts; task reminders share them with shift timeline nudges, soonest first, and are topped up each time you open the app.")
        }
    }

    private var privacySection: some View {
        Section {
            Toggle(isOn: Binding(get: { appLockEnabled }, set: { on in
                if on {
                    Task {
                        if await AppLock.shared.verifyForEnabling() { appLockEnabled = true }
                        else { alertMessage = "Set up Face ID or a passcode on your iPhone to use app lock." }
                    }
                } else {
                    appLockEnabled = false
                }
            })) {
                Label("Lock with \(AppLock.shared.biometryName)", systemImage: "faceid")
            }
            .settingsAnchor(.appLock)
            Toggle(isOn: $hidePreviews) {
                Label("Hide task details in notifications", systemImage: "eye.slash")
            }
            .settingsAnchor(.hidePreviews)
        } header: {
            Text("Privacy & security")
        } footer: {
            Text("Data is stored on this iPhone, protected by iOS data protection. App lock covers the app itself; widgets, the Watch, the Lock Screen shift card and automatic backups in the Files app aren't locked. Coach Spark is a personal tool — it doesn't connect to any employer systems and never asks for work credentials.")
        }
    }

    /// Settings about your store and role. Tools live in More tools on Home, not here.
    private var storeSection: some View {
        Section {
            NavigationLink { RoleSettingsView() } label: {
                LabeledContent {
                    Text(RoleStorage.decode(roleJSON).map(\.title) ?? "Not set")
                } label: {
                    Label("Your role", systemImage: "person.badge.key")
                }
            }
            .accessibilityIdentifier("roleSettingsRow")
            NavigationLink { WeatherSettingsView() } label: {
                LabeledContent {
                    Text(weatherAlerts ? "On" : "Off")
                } label: {
                    Label("Severe weather alerts", systemImage: "cloud.bolt.rain")
                }
            }
            .accessibilityIdentifier("weatherSettingsRow")
            Button { showRecurring = true } label: { Label("Recurring tasks", systemImage: "repeat") }
        } header: {
            Text("Your store")
        }
    }

    /// Hand your setup to another coach, or add theirs (see `ShareSetupView`).
    private var shareSection: some View {
        Section {
            Button { showShareSetup = true } label: {
                Label("Share your setup…", systemImage: "person.2.badge.gearshape")
            }
            .accessibilityIdentifier("shareSetupRow")
        } header: {
            Text("Share with another coach")
        } footer: {
            Text("Send your Planner teams, key tasks by job, day templates, repeating tasks and Standards lists as one file, or add a setup someone sent you. No names, notes or follow-ups go in it.")
        }
    }

    private var displaySection: some View {
        Section {
            Picker("Appearance", selection: $appearance) {
                ForEach(AppearanceMode.allCases) { Text($0.title).tag($0.rawValue) }
            }
            .settingsAnchor(.appearance)
            Toggle(isOn: $shiftLiveActivity) {
                Label("Shift on Lock Screen", systemImage: "lock.rectangle.on.rectangle")
            }
            .settingsAnchor(.shiftLiveActivity)
            ShiftStartCardToggle()   // two rows; their search anchors are inside it
        } header: {
            Text("Display")
        } footer: {
            Text("Standards, the Huddle, the Season planner, Store terms and other tools are in More tools on Home.")
        }
    }

    private var importSection: some View {
        Section {
            Toggle("No date? Due today", isOn: $importDueToday)
                .accessibilityIdentifier("settingsImportDueToday")
                .settingsAnchor(.importDueToday)
        } header: {
            Text("Capture & import")
        } footer: {
            Text("Anything you capture or import without a date of its own is due by the end of today, so it shows on Today. That covers Capture's Save button, Siri, Import notes and tasks found in a note. Items with a date, or that repeat, keep theirs, and notes and ideas stay notes. The Inbox button still saves exactly what you typed, with no date, to sort later.")
        }
    }

    private var intelligenceSection: some View {
        Section {
            Toggle("Smart suggestions", isOn: $smartSuggestions)
                .settingsAnchor(.smartSuggestions)
        } header: {
            Text("Suggestions")
        } footer: {
            Text("Capture interpretation, due dates and priorities, follow-up detection and reviews run on your iPhone with built-in rules — no AI, account, subscription or internet needed. Suggestions never change anything until you confirm.")
        }
    }

    private var calendarSection: some View {
        Section {
            Toggle("Show Apple Calendar events", isOn: Binding(get: { calendarEnabled }, set: { on in
                if on {
                    Task {
                        var granted = calendarService.hasFullAccess
                        if !granted { granted = await calendarService.requestAccess() }
                        if granted {
                            calendarEnabled = true
                        } else {
                            calendarEnabled = false
                            alertMessage = "Calendar access wasn't granted. You can allow it in iOS Settings › Coach Spark."
                        }
                    }
                } else {
                    calendarEnabled = false
                }
            }))
            .settingsAnchor(.calendar)
            LabeledContent("Status", value: calendarService.statusText)
            if calendarService.status == .denied {
                Button("Open iOS Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            }
        } header: {
            Text("Calendar")
        } footer: {
            Text("Optional. Shows events in your planner and flags overlaps. Tasks are only added to Calendar when you tap “Add to Apple Calendar” on a task.")
        }
    }

    private var dataSection: some View {
        Section {
            Button { exportBackup() } label: { Label("Export backup…", systemImage: "square.and.arrow.up") }
                .settingsAnchor(.exportBackup)
            Button { showImporter = true } label: { Label("Restore from backup…", systemImage: "square.and.arrow.down") }
                .settingsAnchor(.restoreBackup)
            Toggle("Daily automatic backup", isOn: $autoBackup)
                .settingsAnchor(.autoBackup)
            if autoBackup {
                let backups = BackupService.automaticBackups()
                LabeledContent("Saved backups", value: "\(backups.count)")
            }
            #if ICLOUD_SYNC
            Toggle("iCloud sync", isOn: $iCloudSync)
            #endif
            Button { loadSample() } label: { Label("Add fictional sample data", systemImage: "wand.and.stars") }
                .settingsAnchor(.sampleData)
            Button(role: .destructive) { confirmDeleteAll = true } label: { Label("Delete all data…", systemImage: "trash") }
                .settingsAnchor(.deleteAll)
        } header: {
            Text("Data")
        } footer: {
            Text("Backups are JSON files you can save to Files, iCloud Drive or email. Automatic backups appear in the Files app under On My iPhone › Coach Spark › Backups. Backups include your Standards lists, schedule, role and settings. Restoring merges: newer records win, and nothing already on this iPhone is deleted or overwritten. Your data stays on this iPhone.")
        }
    }

    private var aboutSection: some View {
        Section {
            LabeledContent("Version", value: (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.0")
                .settingsAnchor(.version)
            LabeledContent("Widgets data sharing", value: AppGroup.isAvailable ? "On" : "Unavailable in this build")
                .settingsAnchor(.widgetsSharing)
            Button("Replay welcome") { AppGroup.defaults.set(false, forKey: SettingsKey.hasCompletedOnboarding) }
                .settingsAnchor(.replayWelcome)
        } header: {
            Text("About")
        } footer: {
            Text("Coach Spark is an independent personal productivity app. It is not affiliated with, endorsed by, or connected to any employer or retailer. Sample data is fictional.")
        }
    }

    // MARK: Helpers

    private var statusText: String {
        switch notificationStatus {
        case .authorized: return "Allowed"
        case .denied: return "Off"
        case .provisional: return "Quiet"
        case .ephemeral: return "Temporary"
        case .notDetermined: return "Not asked yet"
        @unknown default: return "Unknown"
        }
    }

    private func refreshStatus() async {
        notificationStatus = await NotificationService.shared.authorizationStatus()
        pendingCount = await NotificationService.shared.pendingCount()
    }

    private func minutesBinding(_ minutes: Binding<Int>) -> Binding<Date> {
        Binding(
            get: { DateMath(calendar: .current).date(on: Date(), minutes: minutes.wrappedValue) },
            set: { minutes.wrappedValue = DateMath(calendar: .current).minutesSinceMidnight($0) })
    }

    private func exportBackup() {
        do {
            exportDocument = BackupDocument(data: try BackupService.makeBackup(from: context))
            showExporter = true
        } catch {
            alertMessage = "Couldn't create the backup: \(error.localizedDescription)"
        }
    }

    private func importBackup(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                let summary = try BackupService.restore(data, into: context)
                RecurrenceService.materialize(in: context)
                alertMessage = summary.text
            } catch {
                alertMessage = BackupService.restoreFailureMessage(error)
            }
        case .failure(let error):
            alertMessage = error.localizedDescription
        }
    }

    private func loadSample() {
        SampleData.load(into: context)
        alertMessage = "Fictional sample data added. Delete individual items any time."
    }

    /// A search result for a screen: sheets open as they do from their rows, the rest push.
    private func openFromSearch(_ screen: SettingsScreen) {
        switch screen {
        case .recurringTasks: showRecurring = true
        case .shareSetup: showShareSetup = true
        case .role, .starterPack, .suggestedRoutines, .weatherAlerts: searchScreen = screen
        }
    }
}
