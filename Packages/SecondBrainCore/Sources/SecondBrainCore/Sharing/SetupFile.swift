import Foundation

/// A setup file opened from Messages, AirDrop, Mail or Files (or picked in Settings): whether a URL
/// is one, and what's in it. Nothing is added here; the app shows the preview and adds only what
/// the person confirms.
///
/// Setups are shared as "Coach Spark setup.coachsetup", a JSON file with its own extension, so
/// tapping one opens Coach Spark without the app claiming every JSON file. Older setups saved as
/// plain .json still work from Settings › Share your setup › Add a setup from a file.
public enum SetupFile {
    /// The extension the app's setup file type is registered with (see the app's Info.plist).
    public static let fileExtension = "coachsetup"
    /// What a setup file is called, without its extension.
    public static let displayName = "Coach Spark setup"
    /// Far bigger than any real setup. A larger file isn't read.
    public static let maxBytes = 5_000_000

    /// What to do with a URL the app is asked to open.
    public enum Opening: Equatable, Sendable {
        /// A `secondbrain://` link to a screen.
        case deepLink
        /// A file, read as a setup.
        case file
        /// Anything else.
        case ignore
    }

    public static func opening(_ url: URL, deepLinkScheme: String) -> Opening {
        if url.isFileURL { return .file }
        if url.scheme?.lowercased() == deepLinkScheme.lowercased() { return .deepLink }
        return .ignore
    }

    /// Why a file can't be added, with what to say.
    public enum Problem: Equatable, Sendable {
        /// A full backup, which goes back in with Restore from backup instead.
        case backup
        /// Not a Coach Spark setup (or not JSON at all).
        case notASetup
        /// A setup with nothing this version can add; `newer` when a newer version made it.
        case empty(newer: Bool)
        case tooBig
        /// The file couldn't be read at all.
        case couldNotOpen

        public var title: String {
            switch self {
            case .backup: return "That's a backup"
            case .notASetup: return "Not a setup file"
            case .empty: return "Nothing to add"
            case .tooBig: return "Not a setup file"
            case .couldNotOpen: return "Couldn't open the file"
            }
        }

        public var message: String {
            switch self {
            case .backup:
                return "That's a full Coach Spark backup, not a setup. To bring a backup back, save it to Files, then use Settings › Restore from backup."
            case .notASetup:
                return "That file isn't a Coach Spark setup. Ask for the file made with Settings › Share your setup."
            case .empty(let newer):
                return newer
                    ? "That setup was made with a newer version of Coach Spark, and nothing in it can be added by this one. Update Coach Spark, then open the file again."
                    : "That setup file is empty."
            case .tooBig:
                return "That file is too big to be a Coach Spark setup."
            case .couldNotOpen:
                return "Coach Spark couldn't read that file. Save it to Files, then add it from Settings › Share your setup › Add a setup from a file."
            }
        }

        /// The same, for a file picked in Settings › Share your setup › Add a setup from a file.
        public var pickedMessage: String {
            switch self {
            case .backup: return SetupPackage.ReadError.isBackup.message
            case .couldNotOpen: return "That file couldn't be opened. Pick it again, or ask for it to be sent again."
            case .notASetup, .empty, .tooBig: return message
            }
        }
    }

    /// What an opened file turned out to be.
    public enum Outcome: Equatable, Sendable {
        case setup(SetupPackage)
        case problem(Problem)

        public var package: SetupPackage? {
            if case .setup(let package) = self { return package }
            return nil
        }

        public var problem: Problem? {
            if case .problem(let problem) = self { return problem }
            return nil
        }
    }

    /// Reads a file's contents. A backup, another JSON file, a file that isn't JSON, an empty setup
    /// and a very large file each get their own message instead of the preview.
    public static func read(_ data: Data) -> Outcome {
        guard data.count <= maxBytes else { return .problem(.tooBig) }
        do {
            let package = try SetupPackage.read(data)
            if package.isEmpty || package.entries().isEmpty { return .problem(.empty(newer: package.isNewer)) }
            return .setup(package)
        } catch SetupPackage.ReadError.isBackup {
            return .problem(.backup)
        } catch {
            return .problem(.notASetup)
        }
    }

    /// True for the copy iOS puts in the app's Documents/Inbox when a file comes from Mail, Messages
    /// or AirDrop. That copy is the app's to remove once it's read (the original stays where it came
    /// from), so it doesn't pile up in Files › On My iPhone › Coach Spark. Nothing else is ever removed.
    public static func isInboxCopy(_ url: URL, documents: URL) -> Bool {
        guard url.isFileURL else { return false }
        let inbox = documents.appendingPathComponent("Inbox", isDirectory: true).standardizedFileURL.resolvingSymlinksInPath().path
        let file = url.standardizedFileURL.resolvingSymlinksInPath().path
        return file.hasPrefix(inbox.hasSuffix("/") ? inbox : inbox + "/")
    }
}
