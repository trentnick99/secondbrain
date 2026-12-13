import Foundation

/// A row in Settings that a search result scrolls to. Each one is placed on its row in the app with
/// `.settingsAnchor(...)` (App/Features/Settings/SettingsView.swift, and the start-of-shift rows in
/// ShiftStartCardToggle); `SettingsSearchTests` checks every case is placed exactly once, so the
/// index can't point at a row that's gone.
public enum SettingsAnchor: String, CaseIterable, Hashable, Sendable {
    case weekStart, defaultReminder
    case importDueToday
    case notificationPermission, taskReminders, deadlineAlerts, stillOpenAlerts, dailyBriefing, closeOutReminder,
         checkInReminder, appBadge
    case appLock, hidePreviews
    case smartSuggestions
    case calendar
    case appearance, shiftLiveActivity, shiftStartCard, shiftSteps
    case exportBackup, restoreBackup, autoBackup, sampleData, deleteAll
    case version, widgetsSharing, replayWelcome
}

/// A screen that opens from Settings, so a search result can go straight there.
public enum SettingsScreen: String, CaseIterable, Hashable, Sendable {
    case role, starterPack, suggestedRoutines, weatherAlerts, recurringTasks, shareSetup
}

/// One thing you can find by searching Settings: its name as the row shows it, the section it's in,
/// other words people might type, and where it goes.
public struct SettingsSearchEntry: Identifiable, Hashable, Sendable {
    public enum Place: Hashable, Sendable {
        /// A row in Settings: the list scrolls to it.
        case row(SettingsAnchor)
        /// A screen that opens from Settings.
        case screen(SettingsScreen)
        /// Not a setting: where to find it instead.
        case elsewhere(String)
    }

    public let title: String
    public let section: String
    public let keywords: [String]
    public let place: Place

    public init(_ title: String, in section: String, keywords: [String] = [], place: Place) {
        self.title = title
        self.section = section
        self.keywords = keywords
        self.place = place
    }

    public var id: String { section + " › " + title }
}

/// Search in Settings: every row and screen with a few extra words each ("dark" finds Appearance,
/// "reminder" the reminder rows), in the order Settings shows them. Keep it next to the rows: when a
/// row is added to Settings, add it here and put `.settingsAnchor` on it.
public enum SettingsSearch {
    public static let notInSettings = "Not in Settings"

    public static let entries: [SettingsSearchEntry] = [
        // Your schedule
        SettingsSearchEntry("Shift times for each day", in: "Your schedule",
                            keywords: ["schedule", "shifts", "shift times", "hours", "days off", "workdays", "7–5", "10–8",
                                       "12–10", "custom shift", "opening", "closing"],
                            place: .row(.weekStart)),
        SettingsSearchEntry("Week starts on", in: "Your schedule",
                            keywords: ["saturday", "sunday", "monday", "first day", "business week"],
                            place: .row(.weekStart)),
        SettingsSearchEntry("Default reminder for dated items", in: "Your schedule",
                            keywords: ["remind", "alert", "default time", "due date"],
                            place: .row(.defaultReminder)),
        SettingsSearchEntry("Remind at the start of that day's shift", in: "Your schedule",
                            keywords: ["reminder", "shift start", "days off", "reminder time"],
                            place: .row(.defaultReminder)),
        // Capture & import
        SettingsSearchEntry("No date? Due today", in: "Capture & import",
                            keywords: ["capture", "import", "inbox", "siri", "default date"],
                            place: .row(.importDueToday)),
        // Notifications
        SettingsSearchEntry("Notification permission", in: "Notifications",
                            keywords: ["allow", "alerts", "sounds", "turn on", "ios settings"],
                            place: .row(.notificationPermission)),
        SettingsSearchEntry("Send a test notification", in: "Notifications",
                            keywords: ["try", "scheduled", "pending"],
                            place: .row(.notificationPermission)),
        SettingsSearchEntry("Task reminders", in: "Notifications",
                            keywords: ["remind", "alerts"],
                            place: .row(.taskReminders)),
        SettingsSearchEntry("Deadline alerts", in: "Notifications",
                            keywords: ["due", "due time"],
                            place: .row(.deadlineAlerts)),
        SettingsSearchEntry("Still-open alerts", in: "Notifications",
                            keywords: ["overdue", "late", "missed deadline", "unfinished", "alert after"],
                            place: .row(.stillOpenAlerts)),
        SettingsSearchEntry("Daily briefing at shift start", in: "Notifications",
                            keywords: ["morning", "summary"],
                            place: .row(.dailyBriefing)),
        SettingsSearchEntry("Close-out reminder before shift end", in: "Notifications",
                            keywords: ["closeout", "end of shift", "wrap up", "planner"],
                            place: .row(.closeOutReminder)),
        SettingsSearchEntry("Mid-shift check-in reminder", in: "Notifications",
                            keywords: ["checkin", "team", "planner"],
                            place: .row(.checkInReminder)),
        SettingsSearchEntry("App icon badge", in: "Notifications",
                            keywords: ["red number", "count", "home screen"],
                            place: .row(.appBadge)),
        // Privacy & security
        SettingsSearchEntry("Lock with Face ID or passcode", in: "Privacy & security",
                            keywords: ["app lock", "touch id", "privacy", "security", "biometric"],
                            place: .row(.appLock)),
        SettingsSearchEntry("Hide task details in notifications", in: "Privacy & security",
                            keywords: ["privacy", "previews", "lock screen"],
                            place: .row(.hidePreviews)),
        // Suggestions
        SettingsSearchEntry("Smart suggestions", in: "Suggestions",
                            keywords: ["ai", "rules", "priority", "due dates", "follow-up detection"],
                            place: .row(.smartSuggestions)),
        // Calendar
        SettingsSearchEntry("Show Apple Calendar events", in: "Calendar",
                            keywords: ["meetings", "conflicts", "overlaps"],
                            place: .row(.calendar)),
        // Your store
        SettingsSearchEntry("Your role", in: "Your store",
                            keywords: ["area", "coach", "team lead", "store manager", "department", "stocking", "food",
                                       "fresh", "front end", "general merchandise", "digital", "teams"],
                            place: .screen(.role)),
        SettingsSearchEntry("Starter pack: key tasks and routines", in: "Your store › Your role",
                            keywords: ["jobs", "new coach", "ready-made", "getting started"],
                            place: .screen(.starterPack)),
        SettingsSearchEntry("Suggested routines", in: "Your store › Your role",
                            keywords: ["repeating", "ideas"],
                            place: .screen(.suggestedRoutines)),
        SettingsSearchEntry("Severe weather alerts", in: "Your store",
                            keywords: ["storm", "tornado", "location"],
                            place: .screen(.weatherAlerts)),
        SettingsSearchEntry("Recurring tasks", in: "Your store",
                            keywords: ["repeating", "repeat", "routines", "every day", "weekly"],
                            place: .screen(.recurringTasks)),
        // Share with another coach
        SettingsSearchEntry("Share your setup", in: "Share with another coach",
                            keywords: ["send", "team lead", "airdrop", "messages", "new phone", "copy"],
                            place: .screen(.shareSetup)),
        SettingsSearchEntry("Add a setup from a file", in: "Share with another coach",
                            keywords: ["import setup", "setup file", "open", "received", "coachsetup"],
                            place: .screen(.shareSetup)),
        // Display
        SettingsSearchEntry("Appearance", in: "Display",
                            keywords: ["dark mode", "light mode", "theme", "night", "system", "colors",
                                       "graphite", "concrete", "match iphone"],
                            place: .row(.appearance)),
        SettingsSearchEntry("Shift on Lock Screen", in: "Display",
                            keywords: ["live activity", "dynamic island", "time left", "countdown"],
                            place: .row(.shiftLiveActivity)),
        SettingsSearchEntry("Start-of-shift card on Home", in: "Display",
                            keywords: ["beginning of shift", "morning"],
                            place: .row(.shiftStartCard)),
        SettingsSearchEntry("Start-of-shift steps", in: "Display",
                            keywords: ["checklist", "beginning of shift", "morning", "routine", "your own steps"],
                            place: .row(.shiftSteps)),
        // Data
        SettingsSearchEntry("Export backup", in: "Data",
                            keywords: ["save", "copy", "files", "icloud", "email"],
                            place: .row(.exportBackup)),
        SettingsSearchEntry("Restore from backup", in: "Data",
                            keywords: ["import", "bring back", "new phone", "recover"],
                            place: .row(.restoreBackup)),
        SettingsSearchEntry("Daily automatic backup", in: "Data",
                            keywords: ["auto", "saved backups", "files app"],
                            place: .row(.autoBackup)),
        SettingsSearchEntry("Add fictional sample data", in: "Data",
                            keywords: ["demo", "example", "try", "fake", "test data"],
                            place: .row(.sampleData)),
        SettingsSearchEntry("Delete all data", in: "Data",
                            keywords: ["erase", "reset", "wipe", "clear", "start over", "remove everything"],
                            place: .row(.deleteAll)),
        // About
        SettingsSearchEntry("Version", in: "About",
                            keywords: ["build", "update"],
                            place: .row(.version)),
        SettingsSearchEntry("Widgets data sharing", in: "About",
                            keywords: ["app group"],
                            place: .row(.widgetsSharing)),
        SettingsSearchEntry("Replay welcome", in: "About",
                            keywords: ["onboarding", "intro", "tour", "tutorial"],
                            place: .row(.replayWelcome)),
        // Not settings, but people look for them here
        SettingsSearchEntry("Apple Watch", in: notInSettings,
                            keywords: ["wrist"],
                            place: .elsewhere("The Watch app has nothing to set up. Install it from the Watch app on your iPhone. It shows your shift, top three, start-of-shift steps and the Planner's blocks and check-in, with Quick note and Quick task.")),
        SettingsSearchEntry("Widgets", in: notInSettings,
                            keywords: ["home screen", "lock screen", "control center", "action button"],
                            place: .elsewhere("Touch and hold your Home Screen or Lock Screen, tap Edit, then add a Coach Spark widget. Quick Capture can also go in Control Center or on the Action button.")),
        SettingsSearchEntry("Siri & Shortcuts", in: notInSettings,
                            keywords: ["voice", "hey siri", "automation"],
                            place: .elsewhere("Nothing to turn on. Say “Add a task to Coach Spark”, or find Coach Spark's actions in the Shortcuts app.")),
        SettingsSearchEntry("Off duty (Focus)", in: notInSettings,
                            keywords: ["do not disturb", "sleep", "day off", "focus filter"],
                            place: .elsewhere("In iOS Settings › Focus, pick a Focus, then Focus Filters › Add Filter › Coach Spark › Off duty.")),
        SettingsSearchEntry("Standards, Huddle and other tools", in: notInSettings,
                            keywords: ["season planner", "store terms", "floor walk", "more tools"],
                            place: .elsewhere("Standards, the Huddle, the Season planner, Store terms and other tools are in More tools on Home.")),
        SettingsSearchEntry("Planner teams, key tasks and templates", in: notInSettings,
                            keywords: ["edit teams", "jobs", "key tasks by job", "day templates", "coverage goals", "goals",
                                       "minimum", "who can run what", "cross training", "cross-training"],
                            place: .elsewhere("In the Planner tab, tap More for Edit teams, Key tasks by job, Templates, Who can run what and Coverage goals.")),
    ]

    /// Entries matching what was typed, best first. Every word typed has to match the start of a
    /// word in the title, the extra words or the section ("rem" finds reminders; "reminders" finds
    /// "reminder"). Capitals, accents, dashes and apostrophes don't matter. Empty text finds nothing.
    public static func results(for query: String, in entries: [SettingsSearchEntry] = entries) -> [SettingsSearchEntry] {
        let typed = words(query)
        guard !typed.isEmpty else { return [] }
        let phrase = typed.joined(separator: " ")
        var scored: [(entry: SettingsSearchEntry, score: Int, index: Int)] = []
        for (index, entry) in entries.enumerated() {
            let title = words(entry.title)
            let extra = entry.keywords.flatMap(words)
            let section = words(entry.section)
            let compact = (title + extra).joined()
            var score = 0
            var matchedAll = true
            for word in typed {
                if matches(word, title) {
                    score += 3
                } else if matches(word, extra) {
                    score += 2
                } else if matches(word, section) {
                    score += 1
                } else if word.count >= 4 && compact.contains(word) {
                    score += 1   // "checkin" for "check-in"
                } else {
                    matchedAll = false
                    break
                }
            }
            guard matchedAll else { continue }
            let wholeTitle = title.joined(separator: " ")
            if wholeTitle.hasPrefix(phrase) { score += 2 }
            if wholeTitle == phrase { score += 3 }
            if case .elsewhere = entry.place { score -= 1 }   // a real setting first
            scored.append((entry, score, index))
        }
        return scored
            .sorted { $0.score != $1.score ? $0.score > $1.score : $0.index < $1.index }
            .map(\.entry)
    }

    /// Lowercased words without accents, apostrophes or punctuation: "Close-out" is "close out" and
    /// "day's" is "days".
    static func words(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .lowercased()
            .replacingOccurrences(of: "\u{2019}", with: "")
            .replacingOccurrences(of: "'", with: "")
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map(String.init)
    }

    /// A word typed matches the start of one of these words; a plural also matches its singular.
    private static func matches(_ typed: String, _ words: [String]) -> Bool {
        if words.contains(where: { $0.hasPrefix(typed) }) { return true }
        if typed.count > 3, typed.hasSuffix("s") {
            let singular = String(typed.dropLast())
            return words.contains { $0.hasPrefix(singular) }
        }
        return false
    }
}
