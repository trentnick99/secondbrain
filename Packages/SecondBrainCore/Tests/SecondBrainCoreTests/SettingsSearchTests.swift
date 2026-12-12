import XCTest
@testable import SecondBrainCore

/// Search in Settings: the words people type find the right rows, and the index stays in step with
/// the rows in SettingsView.
final class SettingsSearchTests: XCTestCase {
    private func titles(_ query: String) -> [String] { SettingsSearch.results(for: query).map(\.title) }

    func testCommonWordsFindTheRightSetting() {
        XCTAssertEqual(titles("dark").first, "Appearance")
        XCTAssertEqual(titles("Dark mode").first, "Appearance")
        XCTAssertEqual(titles("shift times").first, "Shift times for each day")
        XCTAssertEqual(titles("due today").first, "No date? Due today")
        XCTAssertEqual(titles("starter pack").first, "Starter pack: key tasks and routines")
        XCTAssertEqual(titles("share setup").first, "Share your setup")
        XCTAssertEqual(titles("watch").first, "Apple Watch")
        XCTAssertEqual(titles("face id").first, "Lock with Face ID or passcode")
        XCTAssertEqual(titles("weather").first, "Severe weather alerts")
        XCTAssertEqual(titles("close-out").first, "Close-out reminder before shift end")
        XCTAssertEqual(titles("closeout").first, "Close-out reminder before shift end")
        XCTAssertEqual(titles("checkin").first, "Mid-shift check-in reminder")
        XCTAssertEqual(titles("check in").first, "Mid-shift check-in reminder")
        XCTAssertEqual(titles("overdue").first, "Still-open alerts")
        XCTAssertEqual(titles("erase").first, "Delete all data")
        XCTAssertEqual(titles("shift steps").first, "Start-of-shift steps")
    }

    func testReminderFindsEveryReminderRow() {
        let found = titles("reminder")
        for title in ["Task reminders", "Default reminder for dated items", "Close-out reminder before shift end",
                      "Mid-shift check-in reminder", "Remind at the start of that day's shift"] {
            XCTAssertTrue(found.contains(title), "\(title) is found by “reminder”")
        }
        XCTAssertEqual(titles("reminders"), found, "A plural finds the same rows")
        XCTAssertEqual(Set(titles("backup")), ["Export backup", "Restore from backup", "Daily automatic backup"])
        XCTAssertEqual(Set(titles("BACKUPS")), ["Export backup", "Restore from backup", "Daily automatic backup"])
    }

    func testEveryWordTypedHasToMatch() {
        XCTAssertEqual(titles("task reminders"), ["Task reminders"])
        XCTAssertEqual(titles("  "), [])
        XCTAssertEqual(titles(""), [])
        XCTAssertEqual(titles("zzzz"), [])
        XCTAssertEqual(titles("dark zzzz"), [])
        XCTAssertFalse(titles("rem").isEmpty, "The start of a word is enough")
        XCTAssertEqual(SettingsSearch.words("Close-out’s Café 7–5"), ["close", "outs", "cafe", "7", "5"])
    }

    func testARealSettingComesBeforeAPointerElsewhere() {
        XCTAssertEqual(titles("lock screen").first, "Shift on Lock Screen")
        XCTAssertEqual(titles("home screen"), ["App icon badge", "Widgets"], "The badge setting, then where widgets are")
        let widgets = SettingsSearch.results(for: "widgets")
        XCTAssertEqual(widgets.map(\.title), ["Widgets", "Widgets data sharing"], "Its exact name comes first")
        guard case .elsewhere(let note) = widgets[0].place else { return XCTFail("Widgets aren't a setting") }
        XCTAssertTrue(note.contains("widget"))
    }

    func testTheIndexIsComplete() {
        let entries = SettingsSearch.entries
        XCTAssertEqual(Set(entries.map(\.id)).count, entries.count, "No two entries share a name and section")
        var anchors = Set<SettingsAnchor>()
        var screens = Set<SettingsScreen>()
        for entry in entries {
            XCTAssertFalse(entry.title.isEmpty)
            XCTAssertFalse(entry.section.isEmpty)
            switch entry.place {
            case .row(let anchor): anchors.insert(anchor)
            case .screen(let screen): screens.insert(screen)
            case .elsewhere(let note):
                XCTAssertEqual(entry.section, SettingsSearch.notInSettings)
                XCTAssertFalse(note.isEmpty)
            }
            XCTAssertEqual(SettingsSearch.results(for: entry.title).first?.id, entry.id,
                           "Typing a row's own name finds it first: \(entry.title)")
        }
        XCTAssertEqual(anchors, Set(SettingsAnchor.allCases), "Every anchor is used by an entry")
        XCTAssertEqual(screens, Set(SettingsScreen.allCases), "Every screen is used by an entry")
    }

    /// Every anchor the index points at is placed on a row (`.settingsAnchor(.name)`) exactly once in
    /// the app, so a result never scrolls to a row that's gone, and SettingsView itself uses the
    /// search. Reads the app's source next to this package; skipped where it isn't there.
    func testEveryAnchorIsOnARowInSettings() throws {
        let repo = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // SecondBrainCoreTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // SecondBrainCore
            .deletingLastPathComponent()   // Packages
            .deletingLastPathComponent()
        let app = repo.appendingPathComponent("App", isDirectory: true)
        guard let files = FileManager.default.enumerator(atPath: app.path)?.allObjects as? [String], !files.isEmpty else {
            throw XCTSkip("The app's source isn't next to the package here")
        }
        let source = try files.filter { $0.hasSuffix(".swift") }.sorted()
            .map { try String(contentsOf: app.appendingPathComponent($0), encoding: .utf8) }
            .joined(separator: "\n")
        for anchor in SettingsAnchor.allCases {
            let uses = source.components(separatedBy: ".settingsAnchor(.\(anchor.rawValue))").count - 1
            XCTAssertEqual(uses, 1, "\(anchor.rawValue) is placed on exactly one row in the app")
        }
        let settings = try String(contentsOf: app.appendingPathComponent("Features/Settings/SettingsView.swift"), encoding: .utf8)
        XCTAssertTrue(settings.contains(".settingsSearch(open:"), "Settings has the search field")
    }
}
