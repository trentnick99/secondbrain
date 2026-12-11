import XCTest
@testable import SecondBrainCore

final class PeopleGlanceTests: XCTestCase {
    let cal = Fixtures.calendar
    let now = Fixtures.now   // Monday, Nov 23, 2026, 10 AM

    func testLastTalkedIgnoresNotes() {
        let touches = [
            PeopleGlance.Touch(kind: .conversation, date: Fixtures.date(2026, 11, 18, 9)),
            PeopleGlance.Touch(kind: .note, date: Fixtures.date(2026, 11, 22, 9)),
            PeopleGlance.Touch(kind: .request, date: Fixtures.date(2026, 11, 20, 15))
        ]
        XCTAssertEqual(PeopleGlance.lastTalked(touches), Fixtures.date(2026, 11, 20, 15), "A note you wrote isn't a talk")
        XCTAssertNil(PeopleGlance.lastTalked([PeopleGlance.Touch(kind: .note, date: now)]))
        XCTAssertNil(PeopleGlance.lastTalked([]))
    }

    func testTalkedText() {
        func text(_ y: Int, _ m: Int, _ d: Int) -> String? {
            PeopleGlance.talkedText(Fixtures.date(y, m, d, 8), now: now, calendar: cal)
        }
        XCTAssertEqual(text(2026, 11, 23), "Talked today")
        XCTAssertEqual(text(2026, 11, 22), "Talked yesterday")
        XCTAssertEqual(text(2026, 11, 20), "Talked 3 days ago")
        XCTAssertEqual(text(2026, 11, 9), "Talked 2 weeks ago")
        XCTAssertEqual(text(2026, 9, 3), "Talked Sep 3")
        XCTAssertEqual(text(2025, 12, 1), "Talked Dec 1, 2025")
        XCTAssertNil(PeopleGlance.talkedText(nil, now: now, calendar: cal))
        XCTAssertEqual(PeopleGlance.talkedText(Fixtures.date(2026, 11, 24), now: now, calendar: cal), "Talked today",
                       "A date a little ahead (another time zone) still reads as today")
    }

    func testFollowUpText() {
        XCTAssertEqual(PeopleGlance.followUpText(Fixtures.date(2026, 11, 22), hasTime: false, now: now, calendar: cal), "Follow-up overdue")
        XCTAssertEqual(PeopleGlance.followUpText(Fixtures.date(2026, 11, 23), hasTime: false, now: now, calendar: cal), "Follow up today")
        XCTAssertEqual(PeopleGlance.followUpText(Fixtures.date(2026, 11, 23, 9), hasTime: true, now: now, calendar: cal), "Follow-up overdue")
        XCTAssertEqual(PeopleGlance.followUpText(Fixtures.date(2026, 11, 24), hasTime: false, now: now, calendar: cal), "Follow up tomorrow")
        XCTAssertEqual(PeopleGlance.followUpText(Fixtures.date(2026, 11, 27), hasTime: false, now: now, calendar: cal), "Follow up Friday")
        XCTAssertEqual(PeopleGlance.followUpText(Fixtures.date(2026, 12, 18), hasTime: false, now: now, calendar: cal), "Follow up Dec 18")
        XCTAssertNil(PeopleGlance.followUpText(nil, hasTime: false, now: now, calendar: cal))
    }

    func testLineAndQuiet() {
        XCTAssertEqual(PeopleGlance.line(lastTalked: Fixtures.date(2026, 11, 20), nextFollowUp: Fixtures.date(2026, 11, 27),
                                         now: now, calendar: cal), "Talked 3 days ago · Follow up Friday")
        XCTAssertEqual(PeopleGlance.line(lastTalked: nil, nextFollowUp: Fixtures.date(2026, 11, 23), now: now, calendar: cal),
                       "Follow up today")
        XCTAssertNil(PeopleGlance.line(lastTalked: nil, nextFollowUp: nil, now: now, calendar: cal))
        XCTAssertFalse(PeopleGlance.isQuiet(Fixtures.date(2026, 11, 10), now: now, calendar: cal))
        XCTAssertTrue(PeopleGlance.isQuiet(Fixtures.date(2026, 11, 9), now: now, calendar: cal), "Two weeks without a talk")
        XCTAssertTrue(PeopleGlance.isQuiet(nil, now: now, calendar: cal))
    }

    func testQuickSummariesNeedNoPrivacyNudge() {
        XCTAssertFalse(PeopleGlance.quickSummaries.isEmpty)
        for summary in PeopleGlance.quickSummaries {
            XCTAssertNil(SensitiveContent.check(summary), summary)
        }
    }
}

final class NoteTemplateTests: XCTestCase {
    func testTemplatesAreDistinctAndFilledIn() {
        let ids = NoteTemplates.all.map(\.id)
        XCTAssertEqual(ids.count, Set(ids).count)
        XCTAssertEqual(Set(NoteTemplates.all.map(\.name)).count, ids.count)
        for template in NoteTemplates.all {
            XCTAssertFalse(template.body.isEmpty, template.name)
            XCTAssertFalse(template.hint.isEmpty, template.name)
            XCTAssertTrue(template.checklist.allSatisfy { !$0.trimmingCharacters(in: .whitespaces).isEmpty })
            XCTAssertEqual(NoteTemplates.template(template.id), template)
        }
        for id in ["shift", "walk", "oneonone", "meeting"] {
            XCTAssertNotNil(NoteTemplates.template(id), id)
        }
        XCTAssertEqual(NoteTemplates.forPerson.type, .associate)
    }

    func testTemplatesAskForNothingSensitive() {
        for template in NoteTemplates.all {
            for text in [template.name, template.hint, template.body] + template.checklist {
                XCTAssertNil(SensitiveContent.check(text), "\(template.name): \(text)")
            }
        }
    }

    func testAnEmptyTemplateFindsNoFollowUps() {
        for template in NoteTemplates.all {
            let found = CommitmentDetector.detect(in: template.body, context: Fixtures.context())
            XCTAssertTrue(found.isEmpty, "\(template.name) headings aren't action items: \(found.map(\.parsed.title))")
        }
    }

    func testDraftTitleAndUntouched() throws {
        let shift = try XCTUnwrap(NoteTemplates.template("shift"))
        let draft = shift.draft(on: Fixtures.now, calendar: Fixtures.calendar)
        XCTAssertEqual(draft.title, "Shift notes · Mon, Nov 23")
        XCTAssertEqual(draft.type, .operational)
        XCTAssertTrue(draft.isUntouched(title: draft.title, body: draft.body + "\n", checklist: [], anyDone: false))
        XCTAssertFalse(draft.isUntouched(title: draft.title, body: draft.body + "\nDock door 3 is sticking", checklist: [], anyDone: false))
        XCTAssertFalse(draft.isUntouched(title: "Black Friday shift", body: draft.body, checklist: [], anyDone: false))

        let oneOnOne = NoteTemplates.forPerson.draft(on: Fixtures.now, calendar: Fixtures.calendar, person: "Avery Brooks")
        XCTAssertEqual(oneOnOne.title, "1:1 talking points · Avery · Mon, Nov 23")

        let visit = try XCTUnwrap(NoteTemplates.template("visit")).draft(on: Fixtures.now, calendar: Fixtures.calendar)
        XCTAssertTrue(visit.isUntouched(title: visit.title, body: visit.body, checklist: visit.checklist, anyDone: false))
        XCTAssertFalse(visit.isUntouched(title: visit.title, body: visit.body, checklist: visit.checklist, anyDone: true),
                       "Ticking an item counts as using it")
        XCTAssertFalse(visit.isUntouched(title: visit.title, body: visit.body, checklist: Array(visit.checklist.dropLast()), anyDone: false))
    }
}
