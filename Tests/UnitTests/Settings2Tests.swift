import SwiftData
import UniformTypeIdentifiers
import XCTest
@testable import SecondBrain
import SecondBrainCore

/// Opening a setup file from Messages, AirDrop, Mail or Files: the file type the app registers, reading
/// the file, and where the router sends it (the preview, waiting behind unsaved work or the welcome
/// screens, or a message for a backup or another file).
@MainActor
final class Settings2Tests: XCTestCase {
    var container: ModelContainer!
    var context: ModelContext!
    private var folder: URL!

    override func setUp() async throws {
        container = PersistenceController.makeInMemory()
        context = ModelContext(container)
        DataChange.handlers = []
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("Settings2Tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: folder)
        context = nil
        container = nil
    }

    private func defaults() throws -> UserDefaults {
        let name = "Settings2Tests.\(UUID().uuidString)"
        let store = try XCTUnwrap(UserDefaults(suiteName: name))
        store.removePersistentDomain(forName: name)
        return store
    }

    private func sample() -> SetupPackage {
        SetupPackage(createdAt: Date(timeIntervalSince1970: 1_790_000_000), areas: ["Stocking"],
                     teams: [SetupPackage.Team(name: "Truck crew", hours: .evening, area: "Stocking")],
                     jobs: [SetupPackage.Job(job: "Unloader TA", tasks: ["Unload", "Sort", "Zone"], everyDay: ["Unload"])])
    }

    private func write(_ data: Data, named name: String) throws -> URL {
        let url = folder.appendingPathComponent(name)
        try data.write(to: url)
        return url
    }

    // MARK: The file type

    func testTheSetupFileTypeIsRegisteredWithoutClaimingEveryJSONFile() throws {
        let type = UTType.coachSetup
        XCTAssertTrue(type.identifier.hasSuffix(".setup"), "Declared in Info.plist as <bundle id>.setup, found: \(type.identifier)")
        XCTAssertEqual(type.preferredFilenameExtension, "coachsetup")
        XCTAssertTrue(type.conforms(to: .json), "Still JSON, so it reads anywhere")
        XCTAssertEqual(UTType(filenameExtension: "json"), .json, "Plain JSON files stay JSON")

        let url = try SetupSharing.writeFile(sample())
        XCTAssertEqual(url.lastPathComponent, "Coach Spark setup.coachsetup")
        XCTAssertEqual(UTType(filenameExtension: url.pathExtension), type, "The shared file is the registered type")
    }

    // MARK: Reading it

    func testASharedFileOpensOnAnotherPhoneAndAddsWhatsTicked() throws {
        let url = try SetupSharing.writeFile(sample())
        let outcome = IncomingSetupFile.read(url, tidyInbox: false)
        let package = try XCTUnwrap(outcome.package)
        XCTAssertEqual(package, sample())
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path), "A file outside the Inbox is never removed")

        // An older setup saved as plain .json reads the same.
        let old = try write(try sample().encoded(), named: "Coach Spark setup.json")
        XCTAssertEqual(IncomingSetupFile.read(old, tidyInbox: false), .setup(sample()))

        let target = try defaults()
        let rows = SetupMerge.preview(package, current: SetupSharing.current(in: context, defaults: target))
        XCTAssertTrue(rows.allSatisfy(\.canAdd), "Everything is new to this phone")
        XCTAssertTrue(JobKeyTasksStore.all(defaults: target).isEmpty, "Nothing is added just by opening it")
        let job = try XCTUnwrap(rows.first { $0.entry.part == .jobs })
        SetupSharing.add(package, selected: [job.id], in: context, defaults: target)
        XCTAssertEqual(JobKeyTasksStore.all(defaults: target).map(\.job), ["Unloader TA"])
        XCTAssertFalse(PlannerTeamsStore.teams(defaults: target).contains { $0.name == "Truck crew" }, "Unticked: not added")
    }

    func testABackupOrAnotherFileGetsAMessageInsteadOfThePreview() throws {
        let backup = try write(try BackupService.makeBackup(from: context, defaults: try defaults()), named: "Backup.coachsetup")
        XCTAssertEqual(IncomingSetupFile.read(backup, tidyInbox: false), .problem(.backup))
        let other = try write(Data(#"{"hello": "world"}"#.utf8), named: "Other.coachsetup")
        XCTAssertEqual(IncomingSetupFile.read(other, tidyInbox: false), .problem(.notASetup))
        let text = try write(Data("Unload, sort, zone".utf8), named: "Notes.coachsetup")
        XCTAssertEqual(IncomingSetupFile.read(text, tidyInbox: false), .problem(.notASetup))
        let missing = folder.appendingPathComponent("Gone.coachsetup")
        XCTAssertEqual(IncomingSetupFile.read(missing, tidyInbox: false), .problem(.couldNotOpen))
    }

    func testOnlyTheCopyIOSPutInTheInboxIsTidiedAway() throws {
        let documents = try XCTUnwrap(FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first)
        let inbox = documents.appendingPathComponent("Inbox", isDirectory: true)
        let copy = inbox.appendingPathComponent("Settings2Tests-\(UUID().uuidString).coachsetup")
        do {
            try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
            try sample().encoded().write(to: copy)
        } catch {
            throw XCTSkip("Can't write to Documents/Inbox here: \(error.localizedDescription)")
        }
        XCTAssertEqual(IncomingSetupFile.read(copy, tidyInbox: true), .setup(sample()))
        XCTAssertFalse(FileManager.default.fileExists(atPath: copy.path), "The Inbox copy is removed once read")

        let kept = documents.appendingPathComponent("Settings2Tests-\(UUID().uuidString).coachsetup")
        try sample().encoded().write(to: kept)
        defer { try? FileManager.default.removeItem(at: kept) }
        XCTAssertEqual(IncomingSetupFile.read(kept, tidyInbox: true), .setup(sample()))
        XCTAssertTrue(FileManager.default.fileExists(atPath: kept.path), "A file kept in Coach Spark's folder stays")
    }

    // MARK: Where it goes

    func testAFileURLOpensThePreviewAndLinksStillWork() throws {
        let key = SettingsKey.hasCompletedOnboarding
        let before = AppGroup.defaults.object(forKey: key)
        AppGroup.defaults.set(true, forKey: key)
        defer { AppGroup.defaults.set(before, forKey: key) }

        let router = AppRouter()
        let url = try SetupSharing.writeFile(sample())
        router.open(url: url)
        XCTAssertEqual(router.sheet, .setupFile, "A setup file opens the preview")
        XCTAssertEqual(router.incomingSetup?.outcome, .setup(sample()))
        XCTAssertNil(router.heldRoute)

        router.open(url: try XCTUnwrap(URL(string: "secondbrain://settings")))
        XCTAssertEqual(router.sheet, .settings, "secondbrain:// links still open their screen")

        let other = try write(Data(#"{"formatVersion": 2, "tasks": []}"#.utf8), named: "Backup.coachsetup")
        router.open(url: other)
        XCTAssertEqual(router.sheet, .setupFile)
        XCTAssertEqual(router.incomingSetup?.outcome, .problem(.backup), "A backup shows a message, not a preview")
        XCTAssertTrue(router.incomingSetup?.outcome.problem?.message.contains("Restore from backup") == true)
    }

    func testASetupFileWaitsWhileASheetHasUnsavedWork() {
        let router = AppRouter()
        router.open(.capture(nil))
        router.unsavedWork.insert("capture")

        router.showIncomingSetup(.setup(sample()), welcomeDone: true)
        XCTAssertEqual(router.sheet, .capture, "Quick Capture stays open with its text")
        XCTAssertEqual(router.heldRoute, .setupFile, "The setup waits")
        XCTAssertEqual(Route.setupFile.waitingTitle, "A setup file")

        router.sheet = nil
        router.sheetDidDismiss()
        XCTAssertEqual(router.sheet, .setupFile, "Then the preview opens")
        XCTAssertEqual(router.incomingSetup?.outcome, .setup(sample()), "With the file that was opened")
    }

    func testOnFirstLaunchTheSetupWaitsForTheWelcomeScreens() {
        let router = AppRouter()
        router.showIncomingSetup(.setup(sample()), welcomeDone: false)
        XCTAssertNil(router.sheet, "Nothing covers the welcome screens")
        XCTAssertEqual(router.heldRoute, .setupFile)

        router.sheetDidDismiss()   // the welcome screens close (RootView's onDismiss)
        XCTAssertEqual(router.sheet, .setupFile)
        XCTAssertNil(router.heldRoute)
    }

    func testWithAppLockOnTheSetupWaitsForTheUnlock() {
        let router = AppRouter()
        router.showIncomingSetup(.setup(sample()), welcomeDone: true, locked: true)
        XCTAssertNil(router.sheet, "Nothing can be added without unlocking")
        XCTAssertEqual(router.heldRoute, .setupFile)

        router.sheetDidDismiss()   // unlocked (RootView's onChange of the lock)
        XCTAssertEqual(router.sheet, .setupFile)
    }

    func testANewerFileReplacesOneStillShowing() throws {
        let router = AppRouter()
        router.showIncomingSetup(.problem(.notASetup), welcomeDone: true)
        let first = try XCTUnwrap(router.incomingSetup)
        router.showIncomingSetup(.setup(sample()), welcomeDone: true)
        XCTAssertEqual(router.sheet, .setupFile)
        XCTAssertNotEqual(router.incomingSetup?.id, first.id, "The sheet shows the newer file")
        XCTAssertEqual(router.incomingSetup?.outcome, .setup(sample()))
    }
}
