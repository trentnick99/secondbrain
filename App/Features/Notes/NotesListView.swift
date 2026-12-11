import SwiftData
import SwiftUI
import SecondBrainCore

struct NotesListView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @Query(sort: \Note.updatedAt, order: .reverse) private var notes: [Note]
    @State private var search = ""
    @State private var typeFilter: NoteType?
    @State private var pendingDelete: Note?
    /// A note just made from a template, opened in the editor.
    @State private var templateNote: Note?
    @State private var templateDraft: NoteDraft?

    private var filtered: [Note] {
        notes.filter { n in
            (typeFilter == nil || n.type == typeFilter) && n.matches(search)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            Chip(title: "All", isSelected: typeFilter == nil) { typeFilter = nil }
                            ForEach(NoteType.allCases) { type in
                                Chip(title: type.title, systemImage: type.systemImage, isSelected: typeFilter == type) {
                                    typeFilter = (typeFilter == type) ? nil : type
                                }
                            }
                        }
                        .padding(.horizontal)
                    }
                    .trailingFade()
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                    .listRowBackground(Color.clear)
                }
                let pinned = filtered.filter(\.isPinned)
                let others = filtered.filter { !$0.isPinned }
                if !pinned.isEmpty {
                    Section("Pinned") { ForEach(pinned) { row($0) } }
                }
                if !others.isEmpty {
                    Section(pinned.isEmpty ? "Notes" : "Other notes") { ForEach(others) { row($0) } }
                }
                if filtered.isEmpty {
                    ContentUnavailableView(search.isEmpty ? "No notes yet" : "No matches", systemImage: "note.text",
                                           description: Text(search.isEmpty ? "Meeting notes, ideas, department and safety notes live here. Checklist items can become tasks. Tap the pencil for a ready-made note, like shift notes or 1:1 talking points." : "Try a different search."))
                        .listRowBackground(Color.clear)
                }
                Color.clear.frame(height: 72).listRowBackground(Color.clear)
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Notes")
            .searchable(text: $search, prompt: "Search notes, tags, people")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { router.open(.importNotes(nil)) } label: { Image(systemName: "square.and.arrow.down") }
                        .accessibilityLabel("Import notes")
                }
                ToolbarItem(placement: .topBarTrailing) { templateMenu }
            }
            .navigationDestination(item: $templateNote) { note in
                NoteEditorView(note: note, templateDraft: templateDraft)
            }
            .confirmationDialog("Delete this note?", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                                titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    if let note = pendingDelete {
                        PhotoStore.deleteAll(for: note.id)
                        context.delete(note)
                        TaskActions.save(context)
                    }
                    pendingDelete = nil
                }
            } message: {
                Text("Linked tasks are kept.")
            }
        }
    }

    /// New note from a template: shift notes, floor walk notes, 1:1 talking points, meeting notes, visit prep.
    private var templateMenu: some View {
        Menu {
            Section("New note from a template") {
                ForEach(NoteTemplates.all) { template in
                    Button {
                        let made = NoteTemplateMaker.make(template, in: context)
                        templateDraft = made.draft
                        templateNote = made.note
                    } label: {
                        Label(template.name, systemImage: template.systemImage)
                    }
                    .accessibilityIdentifier("noteTemplate-\(template.id)")
                }
            }
        } label: {
            Image(systemName: "square.and.pencil")
        }
        .accessibilityLabel("New note from a template")
        .accessibilityIdentifier("noteTemplatesMenu")
    }

    private func row(_ note: Note) -> some View {
        NavigationLink { NoteEditorView(note: note) } label: { NoteRow(note: note) }
            .swipeActions(edge: .leading) {
                Button {
                    note.isPinned.toggle()
                    TaskActions.save(context)
                } label: { Label(note.isPinned ? "Unpin" : "Pin", systemImage: note.isPinned ? "pin.slash" : "pin") }
                    .tint(Theme.warning)
            }
            .swipeActions(edge: .trailing) {
                Button(role: .destructive) { pendingDelete = note } label: { Label("Delete", systemImage: "trash") }
            }
    }

}

struct NoteRow: View {
    let note: Note

    /// "Today", "Yesterday" or "Nov 25"; the year only for notes from another year.
    static func dateText(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        guard calendar.isDate(date, equalTo: now, toGranularity: .year) else {
            return date.formatted(date: .abbreviated, time: .omitted)
        }
        return RelativeDateText.dayLabel(for: date, now: now, calendar: calendar)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: note.type.systemImage).foregroundStyle(Theme.accent).font(.caption)
                Text(note.displayTitle).font(.body.weight(.medium)).lineLimit(1)
                if note.isPinned { Image(systemName: "pin.fill").font(.caption2).foregroundStyle(Theme.warning) }
            }
            if !note.snippet.isEmpty {
                Text(note.snippet).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
            }
            HStack(spacing: 8) {
                Text(Self.dateText(note.updatedAt))
                if let name = note.associate?.name { Text("· \(name)") }
                let open = (note.checklist ?? []).filter { !$0.isDone }.count
                if open > 0 { Text("· \(open) to do") }
                ForEach(note.tags.prefix(3), id: \.self) { Text("#\($0)").foregroundStyle(Theme.accent) }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
        .padding(.vertical, 2)
    }
}
