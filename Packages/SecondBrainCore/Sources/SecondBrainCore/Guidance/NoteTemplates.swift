import Foundation

/// A ready-made note to fill in: shift notes, floor walk notes, 1:1 talking points, meeting notes
/// and market visit prep. Headings only, so nothing is filled in for you, and nothing in them asks
/// for personal, medical, attendance or disciplinary details.
public struct NoteTemplate: Identifiable, Hashable, Sendable {
    public let id: String
    /// "Shift notes", as shown in the menu.
    public let name: String
    /// One line under the name in the menu.
    public let hint: String
    public let systemImage: String
    public let type: NoteType
    public let body: String
    public let checklist: [String]
    public let tags: [String]

    public init(id: String, name: String, hint: String, systemImage: String, type: NoteType,
                body: String, checklist: [String] = [], tags: [String] = []) {
        self.id = id
        self.name = name
        self.hint = hint
        self.systemImage = systemImage
        self.type = type
        self.body = body
        self.checklist = checklist
        self.tags = tags
    }

    /// The note this template starts, titled with the day: "Shift notes · Thu, Dec 10".
    public func draft(on date: Date, calendar: Calendar, person: String? = nil) -> NoteDraft {
        var title = name
        if let person = person?.trimmingCharacters(in: .whitespacesAndNewlines), !person.isEmpty {
            title += " · " + (person.split(separator: " ").first.map(String.init) ?? person)
        }
        title += " · " + RelativeDateText.mediumDate(date, calendar: calendar)
        return NoteDraft(title: title, body: body, type: type, checklist: checklist, tags: tags)
    }
}

/// A note made from a template, before anything is written in it.
public struct NoteDraft: Hashable, Sendable {
    public let title: String
    public let body: String
    public let type: NoteType
    public let checklist: [String]
    public let tags: [String]

    public init(title: String, body: String, type: NoteType, checklist: [String], tags: [String]) {
        self.title = title
        self.body = body
        self.type = type
        self.checklist = checklist
        self.tags = tags
    }

    /// True while nothing has been written or ticked, so leaving it right away doesn't leave an
    /// empty template behind (the same as an empty note).
    public func isUntouched(title: String, body: String, checklist: [String], anyDone: Bool) -> Bool {
        func same(_ a: String, _ b: String) -> Bool {
            a.trimmingCharacters(in: .whitespacesAndNewlines) == b.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return !anyDone && same(title, self.title) && same(body, self.body)
            && checklist.map { $0.trimmingCharacters(in: .whitespaces) } == self.checklist
    }
}

public enum NoteTemplates {
    public static let all: [NoteTemplate] = [shift, walk, oneOnOne, meeting, visitPrep]

    public static func template(_ id: String) -> NoteTemplate? { all.first { $0.id == id } }

    /// The template for a talk with one person.
    public static var forPerson: NoteTemplate { oneOnOne }

    static let shift = NoteTemplate(
        id: "shift", name: "Shift notes", hint: "Wins, what's still open and what the next shift needs",
        systemImage: "clock.badge.checkmark", type: .operational,
        body: """
        Wins:
        -

        Still open:
        -

        For the next shift:
        -

        Safety:
        -
        """,
        tags: ["shift"])

    static let walk = NoteTemplate(
        id: "walk", name: "Floor walk notes", hint: "What you saw, area by area",
        systemImage: "figure.walk", type: .operational,
        body: """
        Area:

        Safety:
        -

        Holes and outs:
        -

        Features and signs:
        -

        Clean and zoned:
        -
        """,
        tags: ["walk"])

    static let oneOnOne = NoteTemplate(
        id: "oneonone", name: "1:1 talking points", hint: "Work topics for a check-in with one person",
        systemImage: "person.2", type: .associate,
        body: """
        Wins since last time:
        -

        Goals and training:
        -

        What they need from me:
        -

        Agreed:
        -
        """,
        tags: ["1:1"])

    static let meeting = NoteTemplate(
        id: "meeting", name: "Meeting notes", hint: "Who, topics, decisions and actions",
        systemImage: "person.3", type: .meeting,
        body: """
        Who:

        Topics:
        -

        Decisions:
        -

        Actions (one per line, with a name and a day):
        -
        """,
        tags: ["meeting"])

    static let visitPrep = NoteTemplate(
        id: "visit", name: "Visit prep", hint: "Getting ready for a market or leadership walk",
        systemImage: "star", type: .department,
        body: """
        Route:

        Wins to show:
        -

        Opportunities and the plan:
        -

        Questions to ask:
        -
        """,
        checklist: ["Walk the route the day before", "Features full and signed", "Pallets and carts off the floor",
                    "Exits and aisles clear", "Backroom clean and labeled"],
        tags: ["visit"])
}
