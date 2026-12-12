import Foundation
import SwiftUI
import UniformTypeIdentifiers
import SecondBrainCore

// MARK: - Opening a setup file from Messages, AirDrop, Mail or Files
//
// The app declares the setup file type in Config/SecondBrain-Info.plist (UTExportedTypeDeclarations
// `$(PRODUCT_BUNDLE_IDENTIFIER).setup`, extension .coachsetup, conforming to public.json, plus
// CFBundleDocumentTypes). Tapping a setup file opens Coach Spark with a file URL; `AppRouter.open(url:)`
// sends it here. The file is read once and shown in the same preview as Settings › Share your setup ›
// Add a setup. Nothing is added until the person ticks what they want, taps Add and confirms.

extension UTType {
    /// "Coach Spark setup.coachsetup". Found by its extension, so it matches the type declared in the
    /// app's Info.plist whatever the bundle id is.
    static var coachSetup: UTType {
        UTType(filenameExtension: SetupFile.fileExtension, conformingTo: .json) ?? .json
    }
}

/// A setup file that was opened, waiting to be shown. A new one replaces it.
struct IncomingSetup: Identifiable, Equatable {
    let id = UUID()
    let outcome: SetupFile.Outcome
}

enum IncomingSetupFile {
    /// Reads a setup file the app was handed or the person picked. iOS's permission to read it may
    /// not last, so it's read right away. `tidyInbox` removes the copy iOS put in Documents/Inbox
    /// (from Mail, Messages or AirDrop) once it's read; the original stays where it came from.
    static func read(_ url: URL, tidyInbox: Bool) -> SetupFile.Outcome {
        let scoped = url.startAccessingSecurityScopedResource()
        defer {
            if scoped { url.stopAccessingSecurityScopedResource() }
            if tidyInbox { removeInboxCopy(url) }
        }
        if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > SetupFile.maxBytes {
            return .problem(.tooBig)
        }
        guard let data = contents(of: url) else { return .problem(.couldNotOpen) }
        return SetupFile.read(data)
    }

    /// Reads through a file coordinator, so a file in iCloud Drive is downloaded first.
    private static func contents(of url: URL) -> Data? {
        var data: Data?
        var coordinatorError: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &coordinatorError) { readURL in
            data = try? Data(contentsOf: readURL)
        }
        return data ?? (try? Data(contentsOf: url))
    }

    private static func removeInboxCopy(_ url: URL) {
        guard let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first,
              SetupFile.isInboxCopy(url, documents: documents) else { return }
        try? FileManager.default.removeItem(at: url)
    }
}

extension AppRouter {
    /// A setup file opened from Messages, AirDrop, Mail or Files: read it now, then show the preview.
    func openSetupFile(_ url: URL) {
        showIncomingSetup(IncomingSetupFile.read(url, tidyInbox: true),
                          welcomeDone: AppGroup.defaults.bool(forKey: SettingsKey.hasCompletedOnboarding),
                          locked: AppLock.shared.isLocked)
    }

    /// Shows what's in a setup file (or why it can't be added). Like any route from outside, it waits
    /// while a sheet has unsaved typed work. It also waits for the welcome screens on a first launch and
    /// for Face ID while App Lock is on, so nothing can be added without unlocking (RootView opens it
    /// when they're done). Nothing is added from here.
    func showIncomingSetup(_ outcome: SetupFile.Outcome, welcomeDone: Bool, locked: Bool = false) {
        incomingSetup = IncomingSetup(outcome: outcome)
        if welcomeDone && !locked {
            open(.setupFile)
        } else {
            heldRoute = .setupFile
        }
    }
}

/// The sheet for a setup file that was opened. A newer file opened while it's showing replaces it.
struct IncomingSetupView: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        NavigationStack {
            IncomingSetupContent(incoming: router.incomingSetup)
                .id(router.incomingSetup?.id)
        }
    }
}

private struct IncomingSetupContent: View {
    let incoming: IncomingSetup?
    @Environment(AppRouter.self) private var router
    @State private var addedSummary: String?

    private var outcome: SetupFile.Outcome { incoming?.outcome ?? .problem(.couldNotOpen) }

    var body: some View {
        content
            .navigationTitle("Add a setup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbarItems }
        // `router.incomingSetup` isn't cleared on close: clearing it while the sheet slides away would
        // flash the error view. The next file replaces it.
    }

    @ViewBuilder
    private var content: some View {
        if let addedSummary {
            added(addedSummary)
        } else if let package = outcome.package {
            SetupImportView(package: package) { summary in addedSummary = summary }
        } else {
            problem(outcome.problem ?? .couldNotOpen)
        }
    }

    @ToolbarContentBuilder
    private var toolbarItems: some ToolbarContent {
        if addedSummary != nil {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { router.dismissSheet() }
                    .accessibilityIdentifier("incomingSetupDone")
            }
        } else {
            ToolbarItem(placement: .cancellationAction) {
                Button(outcome.package == nil ? "Close" : "Cancel") { router.dismissSheet() }
                    .accessibilityIdentifier("incomingSetupCancel")
            }
        }
    }

    private func problem(_ problem: SetupFile.Problem) -> some View {
        ContentUnavailableView {
            Label(problem.title, systemImage: problem == .backup ? "externaldrive" : "doc.questionmark")
        } description: {
            Text(problem.message)
        }
        .accessibilityIdentifier("incomingSetupProblem")
    }

    private func added(_ summary: String) -> some View {
        ContentUnavailableView {
            Label("Added to your setup", systemImage: "checkmark.circle")
        } description: {
            Text(summary)
        }
        .accessibilityIdentifier("incomingSetupAdded")
    }
}
