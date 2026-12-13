import PhotosUI
import SwiftData
import SwiftUI
import SecondBrainCore

/// Quick Capture — type or speak, glance at the interpretation, save. Clear captures save with the
/// Return key; anything ambiguous is shown for confirmation first. "Inbox" saves the raw text as-is.
struct QuickCaptureView: View {
    var initialKind: CaptureKind?
    /// Pre-filled text, e.g. from a Shortcuts link. It's only interpreted — saving still takes a tap.
    var initialText: String? = nil

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppRouter.self) private var router
    @Environment(\.openTaskInPlace) private var openTaskInPlace
    @Query(sort: \Associate.name) private var associates: [Associate]

    @State private var text = ""
    @State private var draft = CaptureDraft()
    @AppStorage(SettingsKey.importDueToday, store: AppGroup.defaults) private var dueToday = false
    /// What Save will store: undated tasks are due today when that setting is on.
    private var finalDraft: CaptureDraft { draft.applyingDueTodaySetting(dueToday) }
    @State private var speech = SpeechCaptureService()
    @State private var textBeforeDictation = ""
    @State private var showAdjust = false
    @State private var saveTrigger = 0
    /// Photos waiting to be added to whatever is saved. Only a count is shown here.
    @State private var pendingPhotos: [UIImage] = []
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var showCamera = false
    /// Open tasks, loaded once, to spot one like what you're typing.
    @State private var openTasks: [TaskSnapshot] = []
    @State private var similar: TaskSnapshot?
    /// Return was pressed once while the "Already on your list" note showed for this task.
    @State private var similarSeen: UUID?
    @FocusState private var focused: Bool
    @State private var confirmDiscard = false
    /// The round mic and photo buttons and the bar's buttons grow with the text size (within reason).
    @ScaledMetric(relativeTo: .title3) private var circleSize: CGFloat = 52
    @ScaledMetric(relativeTo: .headline) private var barButtonHeight: CGFloat = 52
    @Environment(\.dynamicTypeSize) private var typeSize
    private var circle: CGFloat { min(circleSize, 76) }

    private let parser = NaturalLanguageParser()

    private var photoButtonLabel: String {
        switch pendingPhotos.count {
        case 0: return "Add a photo"
        case 1: return "Add a photo. 1 photo added"
        case 6...: return "\(pendingPhotos.count) photos added, the most for one item"
        default: return "Add a photo. \(pendingPhotos.count) photos added"
        }
    }

    /// Clears what was typed, then closes once the question has gone away (closing while iOS 26's
    /// popover is still on its way out can leave Capture open).
    private func discardAndClose() {
        speech.reset()
        text = ""
        pendingPhotos = []
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            if router.sheet == .capture { router.sheet = nil } else { dismiss() }
        }
    }

    /// Typed text or photos that would be lost by closing.
    private var hasUnsavedCapture: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !pendingPhotos.isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    inputField
                    SensitiveContentNotice(text: text)
                    if showsSimilar, let match = similar {
                        SimilarTaskNotice(match: match) { openExisting(match) }
                    }
                    kindChips
                    if !pendingPhotos.isEmpty { photoStatus }
                    if !draft.isEmpty {
                        InterpretationCard(draft: finalDraft, onAdjust: { showAdjust = true })
                        if draft.isUndatedTask {
                            Toggle(isOn: $dueToday) {
                                Label("No date? Due today", systemImage: "calendar.badge.clock")
                                    .font(.subheadline)
                            }
                            .tint(Theme.accent)
                            .padding(.horizontal, 4)
                            .accessibilityIdentifier("captureDueTodayToggle")
                            .accessibilityHint("Saves anything without a date as due today. Stays on until you turn it off.")
                        }
                        if !draft.createsNote && draft.recurrence == nil {
                            CaptureDateChips(draft: $draft, shown: finalDraft)
                        }
                        if draft.needsReview { ambiguityList }
                    } else {
                        examples
                    }
                }
                .padding()
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.background)
            .navigationTitle("Quick Capture")
            .pushesTasks()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if hasUnsavedCapture { confirmDiscard = true } else { speech.reset(); dismiss() }
                    }
                }
            }
            .confirmationDialog("Discard this capture?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("Discard", role: .destructive) { discardAndClose() }
                Button("Keep editing", role: .cancel) {}
            } message: {
                Text("What you typed isn't saved.")
            }
            .safeAreaInset(edge: .bottom) { bottomBar }
            .sheet(isPresented: $showAdjust) {
                CaptureAdjustSheet(draft: $draft, associates: associates)
            }
        }
        .interactiveDismissDisabled(hasUnsavedCapture)
        .holdsOutsideRoutes("capture", while: hasUnsavedCapture)
        .onAppear {
            focused = true
            openTasks = ((try? context.fetch(TaskQueries.open())) ?? []).map(\.snapshot)
            if let initialText, text.isEmpty {
                text = initialText.replacingOccurrences(of: "\n", with: " ")
            }
            if let initialKind {
                draft.kind = initialKind
                draft.locked.insert(.kind)
            }
        }
        .onChange(of: text) { _, newValue in
            // Multi-line fields insert a newline on Return; in Quick Capture, Return means "save".
            if newValue.contains("\n") {
                text = newValue.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
                reparse()
                handleReturn()
                return
            }
            reparse()
        }
        .onChange(of: speech.transcript) { _, newValue in
            guard !newValue.isEmpty else { return }
            text = textBeforeDictation.isEmpty ? newValue : textBeforeDictation + " " + newValue
        }
        .onChange(of: photoItems) { _, items in
            guard !items.isEmpty else { return }
            Task {
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                        pendingPhotos.append(PhotoStore.downscaled(image))
                    }
                }
                photoItems = []
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in pendingPhotos.append(PhotoStore.downscaled(image)) }
                .ignoresSafeArea()
        }
        .onDisappear { speech.reset() }
        .sensoryFeedback(.success, trigger: saveTrigger)
    }

    /// How many photos will be saved with this capture. No thumbnails: a picture only ever shows
    /// inside the saved task or note.
    private var photoStatus: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label("\(pendingPhotos.count) photo\(pendingPhotos.count == 1 ? "" : "s") will be saved with this",
                      systemImage: "paperclip")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(draft.recurrence == nil ? Color.secondary : Theme.warning)
                    .accessibilityIdentifier("capturePhotoCount")
                Spacer(minLength: 8)
                Button("Remove") { pendingPhotos = [] }
                    .font(.footnote.weight(.semibold))
                    .accessibilityIdentifier("capturePhotoRemove")
            }
            if draft.recurrence != nil {
                Text("Photos aren't kept with repeating tasks. Remove the repeat to keep them.")
                    .font(.footnote).foregroundStyle(Theme.warning)
            }
        }
        .padding(.horizontal, 4)
    }

    /// Camera button in the bottom bar: take a photo or pick from the library, for any kind of capture.
    private var photoButton: some View {
        Menu {
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button { showCamera = true } label: { Label("Take photo", systemImage: "camera") }
                    .accessibilityIdentifier("capturePhotoCamera")
            }
            PhotosPicker(selection: $photoItems, maxSelectionCount: max(1, 6 - pendingPhotos.count), matching: .images) {
                Label("Choose from library", systemImage: "photo.on.rectangle")
            }
            .accessibilityIdentifier("capturePhotoLibrary")
        } label: {
            Image(systemName: pendingPhotos.isEmpty ? "camera.fill" : "camera.badge.ellipsis")
                .font(.title3)
                .frame(width: circle, height: circle)
                .background(Theme.surfaceRaised, in: Circle())
                .overlay(Circle().strokeBorder(Theme.stroke))
                .foregroundStyle(Theme.textPrimary)
                .overlay(alignment: .topTrailing) {
                    if !pendingPhotos.isEmpty {
                        Text("\(pendingPhotos.count)")
                            .font(.caption2.weight(.bold)).foregroundStyle(Theme.onSignal)
                            .frame(minWidth: 18, minHeight: 18)
                            .background(Theme.signal, in: Circle())
                    }
                }
        }
        .disabled(pendingPhotos.count >= 6)
        .accessibilityLabel(photoButtonLabel)
        .accessibilityIdentifier("capturePhotoMenu")
    }

    // MARK: Input

    private var inputField: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("What do you need to remember?", text: $text, axis: .vertical)
                .font(.title3)
                .lineLimit(2...6)
                .focused($focused)
                .submitLabel(.done)
                .onSubmit(handleReturn)
                .foregroundStyle(Theme.textPrimary)
                .padding(16)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                // Accent focus ring while typing or listening (accent in Graphite, olive in Concrete).
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(focused || speech.isListening ? Theme.accent : Theme.stroke,
                                  lineWidth: focused || speech.isListening ? 2.5 : 1))
                .accessibilityIdentifier("captureTextField")
            if speech.isListening {
                Label(speech.isOnDevice ? "Listening (on-device)…" : "Listening…", systemImage: "waveform")
                    .font(.footnote.weight(.semibold)).foregroundStyle(Theme.accent)
                    .symbolEffect(.variableColor.iterative, options: .repeating)
            } else if case .unavailable(let message) = speech.state {
                Label(message, systemImage: "mic.slash").font(.footnote).foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private var kindChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(CaptureKind.allCases) { kind in
                    Chip(title: kind.title, systemImage: kind.systemImage, isSelected: draft.kind == kind) {
                        draft.kind = kind
                        draft.locked.insert(.kind)
                    }
                    .accessibilityIdentifier("captureKind-\(kind.rawValue)")
                }
            }
            .padding(.trailing, 24)
        }
        .trailingFade()
    }

    private var ambiguityList: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Check before saving", systemImage: "exclamationmark.bubble")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.warning)
            ForEach(draft.ambiguities) { item in
                Text("• " + item.message).font(.subheadline)
            }
            Button("Adjust details") { showAdjust = true }
                .font(.subheadline.weight(.semibold))
        }
        .card()
    }

    private var examples: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title: "Try saying", systemImage: "sparkles")
            ForEach(["Check with John tomorrow about his schedule.",
                     "Make sure dairy is cleaned up before Friday.",
                     "Remind me every Monday to review safety observations.",
                     "Talk to the overnight coach about the freight backlog."], id: \.self) { sample in
                Button { text = sample } label: {
                    Text("“\(sample)”").font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                }
                .buttonStyle(.plain)
            }
        }
        .card()
    }

    /// One row normally; at the largest text sizes Save gets a row of its own so nothing is cut off.
    private var bottomBar: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        micButton
                        photoButton
                        inboxButton
                    }
                    saveButton
                }
            } else {
                HStack(spacing: 10) {
                    micButton
                    photoButton
                    inboxButton
                    saveButton
                }
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(alignment: .top) {
            // Thumb-zone bar above the keyboard: page color with a hairline on top.
            Theme.background
                .overlay(alignment: .top) { Rectangle().fill(Theme.separator).frame(height: 1) }
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private var micButton: some View {
        Button {
            if !speech.isListening { textBeforeDictation = text }
            Task { await speech.toggle() }
        } label: {
            Image(systemName: speech.isListening ? "stop.fill" : "mic.fill")
                .font(.title3)
                .frame(width: circle, height: circle)
                .background(speech.isListening ? Theme.dangerFill : Theme.surfaceRaised, in: Circle())
                .overlay(Circle().strokeBorder(Theme.stroke))
                .foregroundStyle(speech.isListening ? Theme.ink : Theme.textPrimary)
        }
        .accessibilityLabel(speech.isListening ? "Stop voice capture" : "Start voice capture")
    }

    private var inboxButton: some View {
        Button {
            saveToInbox()
        } label: {
            Label("Inbox", systemImage: "tray")
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(draft.isEmpty ? Theme.textTertiary : Theme.textPrimary)
                .frame(maxWidth: .infinity, minHeight: barButtonHeight)
                .background(Theme.surfaceRaised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.stroke))
                .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.floorPress)
        .disabled(draft.isEmpty)
        .accessibilityHint("Saves exactly what you typed to sort later")
    }

    private var saveButton: some View {
        Button {
            save()
        } label: {
            Text(saveLabel)
                .font(.title3.weight(.heavy))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.floorProminent(minHeight: barButtonHeight))
        .layoutPriority(1)
        .disabled(draft.isEmpty)
        .accessibilityIdentifier("captureSaveButton")
    }

    // MARK: Actions

    private func reparse() {
        let captureContext = AppSettings.captureContext(knownAssociates: associates.filter { !$0.isArchived }.map(\.name))
        let parsed = parser.parse(text, context: captureContext)
        draft = draft.merging(parsed)
        similar = draft.isEmpty ? nil : SimilarTasks.bestMatch(for: draft.title.isEmpty ? draft.rawText : draft.title, among: openTasks)
    }

    /// Only tasks are compared (not notes or repeating tasks).
    private var showsSimilar: Bool { similar != nil && !draft.createsNote && draft.recurrence == nil }

    private var saveLabel: String {
        if draft.needsReview { return "Confirm & Save" }
        return showsSimilar ? "Save anyway" : "Save"
    }

    private func handleReturn() {
        if draft.needsReview {
            focused = false   // reveal the interpretation; the person confirms with the button
        } else if showsSimilar, let match = similar, similarSeen != match.id {
            similarSeen = match.id
            focused = false   // show "Already on your list" first; Return again or Save anyway adds it
        } else {
            save()
        }
    }

    /// Opens the task you already have instead of adding another. Nothing is saved.
    private func openExisting(_ match: TaskSnapshot) {
        speech.reset()
        router.openTask(match.id, inPlace: openTaskInPlace)
    }

    private func save() {
        guard !draft.isEmpty else { return }
        speech.reset()
        if let result = CaptureSaver.save(finalDraft, in: context) {
            saveTrigger += 1
            var message = result.confirmation
            switch result {
            case .note(let note): message = attachPhotos(to: note.id, message)
            case .task(let task): message = attachPhotos(to: task.id, message)
            case .series: if !pendingPhotos.isEmpty { message += ". Photos aren't kept with repeating tasks" }
            }
            router.showToast(message)
        }
        dismiss()
    }

    /// Saves the waiting photos with the new task or note and says how it went.
    private func attachPhotos(to id: UUID, _ message: String) -> String {
        guard !pendingPhotos.isEmpty else { return message }
        let saved = pendingPhotos.filter { (try? PhotoStore.add($0, to: id)) != nil }.count
        let failed = pendingPhotos.count - saved
        if failed == 0 { return "\(message) with \(saved) photo\(saved == 1 ? "" : "s")" }
        return "\(message). Couldn't add \(failed) photo\(failed == 1 ? "" : "s")"
    }

    private func saveToInbox() {
        speech.reset()
        if let task = CaptureSaver.saveToInbox(text, in: context) {
            saveTrigger += 1
            router.showToast(attachPhotos(to: task.id, "Saved to Inbox"))
        }
        dismiss()
    }
}

/// Shows how the capture was understood.
struct InterpretationCard: View {
    /// "Jordan", "Priya (new)" for someone not in Associates yet, or "Stock 2 (team)" — teams never become contacts.
    private var personLabel: String {
        if StoreRole.isGroupName(draft.associateName) { return "\(draft.associateName) (team)" }
        return draft.associateIsKnown ? draft.associateName : "\(draft.associateName) (new)"
    }

    let draft: CaptureDraft
    var onAdjust: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionTitle(title: "Interpreted as", systemImage: "wand.and.stars")
                Button("Adjust", action: onAdjust).font(.subheadline.weight(.semibold))
            }
            Text(draft.title.isEmpty ? draft.rawText : draft.title)
                .font(.headline)
            if !draft.details.isEmpty {
                Text(draft.details).font(.subheadline).foregroundStyle(.secondary)
            }
            FlowLayout(spacing: 6) {
                tag(draft.kind.title, draft.kind.systemImage)
                if !draft.associateName.isEmpty {
                    tag(personLabel, StoreRole.isGroupName(draft.associateName) ? "person.3" : "person")
                }
                if !draft.delegateTo.isEmpty { tag("Hand off to \(draft.delegateTo) · waiting", "person.badge.clock") }
                if !draft.department.isEmpty { tag(draft.department, "building.2") }
                if let rule = draft.recurrence {
                    tag(rule.summary(calendar: .current), "repeat")
                }
                if let due = draft.dueDate {
                    tag(RelativeDateText.dueText(due: due, hasTime: draft.hasDueTime, now: Date(), calendar: .current), "calendar")
                }
                if let reminder = draft.reminderDate {
                    tag("Remind " + RelativeDateText.dueText(due: reminder, hasTime: true, now: Date(), calendar: .current)
                        + (draft.reminderIsDefault ? " (default)" : ""), "bell")
                }
                if draft.createsNote == false {
                    tag(draft.category.title, draft.category.systemImage)
                    if draft.priority != .normal { tag(draft.priority.title, "flag") }
                }
            }
            ForEach(draft.notes, id: \.self) { note in
                Text(note).font(.caption).foregroundStyle(.secondary)
            }
        }
        .card()
        .accessibilityElement(children: .contain)
    }

    private func tag(_ text: String, _ icon: String) -> some View {
        Label(text, systemImage: icon)
            .font(.caption.weight(.medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Theme.surfaceRaised, in: Capsule())
    }
}
