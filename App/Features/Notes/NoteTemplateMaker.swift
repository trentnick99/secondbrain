import Foundation
import SwiftData
import SecondBrainCore

/// Makes a note from a template (shift notes, floor walk notes, 1:1 talking points, meeting notes,
/// visit prep). The editor saves it; if you leave without writing anything, it's removed like an
/// empty note.
@MainActor
enum NoteTemplateMaker {
    static func make(_ template: NoteTemplate, person: Associate? = nil, now: Date = Date(),
                     calendar: Calendar = .current, in context: ModelContext) -> (note: Note, draft: NoteDraft) {
        let draft = template.draft(on: now, calendar: calendar, person: person?.name)
        let note = Note(title: draft.title, body: draft.body, type: draft.type)
        note.tags = draft.tags
        context.insert(note)
        if let person {
            note.associate = person
            note.department = person.department
        }
        for (index, text) in draft.checklist.enumerated() {
            let item = ChecklistItem(text: text, sortIndex: index)
            context.insert(item)
            item.note = note
        }
        return (note, draft)
    }
}
