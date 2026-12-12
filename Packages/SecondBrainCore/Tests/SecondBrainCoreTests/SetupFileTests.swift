import XCTest
@testable import SecondBrainCore

/// Opening a setup file from Messages, AirDrop, Mail or Files: a file is told apart from a link, a
/// setup shows its preview, and anything else gets a clear message instead.
final class SetupFileTests: XCTestCase {
    private func sample() -> SetupPackage {
        SetupPackage.make(teams: [PlannerTeam(id: "stock1", name: "Stock 1", hours: .day, area: "Stocking")],
                          jobs: [JobKeyTasks(job: "Unloader TA", tasks: ["Unload", "Zone"], everyDay: ["Unload"])],
                          templates: [], routines: [], standards: [], processSteps: [:],
                          areas: ["Stocking"], now: Fixtures.now)
    }

    func testAFileIsToldApartFromALink() throws {
        let file = URL(fileURLWithPath: "/tmp/Inbox/Coach Spark setup.coachsetup")
        XCTAssertEqual(SetupFile.opening(file, deepLinkScheme: "secondbrain"), .file)
        XCTAssertEqual(SetupFile.opening(URL(fileURLWithPath: "/tmp/Coach Spark setup.json"), deepLinkScheme: "secondbrain"), .file,
                       "A plain .json setup is read the same way")
        XCTAssertEqual(SetupFile.opening(try XCTUnwrap(URL(string: "secondbrain://standards?q=egg")), deepLinkScheme: "secondbrain"), .deepLink)
        XCTAssertEqual(SetupFile.opening(try XCTUnwrap(URL(string: "SecondBrain://home")), deepLinkScheme: "secondbrain"), .deepLink)
        XCTAssertEqual(SetupFile.opening(try XCTUnwrap(URL(string: "https://example.com/setup")), deepLinkScheme: "secondbrain"), .ignore)
        XCTAssertEqual(SetupPackage.fileName, "Coach Spark setup.coachsetup")
        XCTAssertEqual(URL(fileURLWithPath: "/tmp/" + SetupPackage.fileName).pathExtension, SetupFile.fileExtension)
    }

    func testASetupFileOpensItsPreview() throws {
        let package = sample()
        let outcome = SetupFile.read(try package.encoded())
        XCTAssertEqual(outcome, .setup(package))
        XCTAssertEqual(outcome.package, package)
        XCTAssertNil(outcome.problem)
    }

    func testABackupOrAnotherFileGetsAClearMessage() throws {
        let backup = SetupFile.read(Data(#"{"formatVersion": 2, "tasks": [], "notes": []}"#.utf8))
        XCTAssertEqual(backup, .problem(.backup))
        XCTAssertTrue(SetupFile.Problem.backup.message.contains("Restore from backup"), "It says where a backup goes")
        XCTAssertEqual(SetupFile.read(Data(#"{"hello": 1}"#.utf8)), .problem(.notASetup))
        XCTAssertEqual(SetupFile.read(Data("not json at all".utf8)), .problem(.notASetup))
        XCTAssertEqual(SetupFile.read(Data()), .problem(.notASetup))
        XCTAssertTrue(SetupFile.Problem.notASetup.message.contains("Share your setup"))

        let big = Data(repeating: 32, count: SetupFile.maxBytes + 1)
        XCTAssertEqual(SetupFile.read(big), .problem(.tooBig), "A huge file isn't read")

        XCTAssertEqual(SetupFile.read(try SetupPackage(createdAt: Fixtures.now).encoded()), .problem(.empty(newer: false)))
        let newer = Data(#"{"format": "coach-spark-setup", "version": 9, "robots": [{"name": "R2"}], "teams": [{"name": 5}]}"#.utf8)
        XCTAssertEqual(SetupFile.read(newer), .problem(.empty(newer: true)), "Nothing this version can add")
        XCTAssertTrue(SetupFile.Problem.empty(newer: true).message.contains("Update Coach Spark"))
        for problem: SetupFile.Problem in [.backup, .notASetup, .empty(newer: false), .empty(newer: true), .tooBig, .couldNotOpen] {
            XCTAssertFalse(problem.title.isEmpty)
            XCTAssertFalse(problem.message.isEmpty)
            XCTAssertFalse(problem.pickedMessage.isEmpty)
        }
        XCTAssertEqual(SetupFile.Problem.backup.pickedMessage, SetupPackage.ReadError.isBackup.message,
                       "Picked in Settings, a backup is already in Files: it just says to use Restore")
        XCTAssertFalse(SetupFile.Problem.couldNotOpen.pickedMessage.contains("Save it to Files"))
    }

    func testOnlyTheCopyInTheInboxIsTidiedAway() throws {
        let documents = URL(fileURLWithPath: "/var/mobile/Containers/Data/Application/ABC/Documents", isDirectory: true)
        XCTAssertTrue(SetupFile.isInboxCopy(documents.appendingPathComponent("Inbox/Coach Spark setup.coachsetup"), documents: documents))
        XCTAssertTrue(SetupFile.isInboxCopy(documents.appendingPathComponent("Inbox/Coach Spark setup-2.coachsetup"), documents: documents))
        XCTAssertFalse(SetupFile.isInboxCopy(documents.appendingPathComponent("Coach Spark setup.coachsetup"), documents: documents),
                       "A file you keep in Coach Spark's folder stays")
        XCTAssertFalse(SetupFile.isInboxCopy(documents.appendingPathComponent("Backups/backup.json"), documents: documents))
        XCTAssertFalse(SetupFile.isInboxCopy(documents.appendingPathComponent("InboxOld/setup.coachsetup"), documents: documents))
        XCTAssertFalse(SetupFile.isInboxCopy(documents.appendingPathComponent("Inbox"), documents: documents))
        XCTAssertFalse(SetupFile.isInboxCopy(URL(fileURLWithPath: "/private/var/mobile/Library/Mobile Documents/setup.coachsetup"),
                                             documents: documents), "A file opened in place from Files stays")
        XCTAssertFalse(SetupFile.isInboxCopy(try XCTUnwrap(URL(string: "https://example.com/Inbox/x")), documents: documents))
    }
}
