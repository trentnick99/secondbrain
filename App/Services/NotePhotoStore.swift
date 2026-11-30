import Foundation
import UIKit

/// Photos attached to notes. Each note's photos are files in the app's private storage, one folder
/// per note. They're shown only inside the open note: never in note lists, on Home, in widgets,
/// in sharing or in backups. Re-encoding each photo drops its original metadata, including where
/// it was taken.
enum NotePhotoStore {
    enum PhotoError: Error { case unreadable, noStorage }

    /// Longest side kept, in pixels. Plenty to read a label or a shelf, and far smaller than a camera original.
    static let maxPixelSize: CGFloat = 2048

    static var rootFolder: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("NotePhotos", isDirectory: true)
    }

    static func folder(for noteID: UUID, root: URL? = rootFolder) -> URL? {
        root?.appendingPathComponent(noteID.uuidString, isDirectory: true)
    }

    /// The note's photos, oldest first (file names start with the time they were added).
    static func photos(for noteID: UUID, root: URL? = rootFolder) -> [URL] {
        guard let folder = folder(for: noteID, root: root),
              let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { return [] }
        return files.filter { $0.pathExtension.lowercased() == "jpg" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    static func hasPhotos(_ noteID: UUID, root: URL? = rootFolder) -> Bool {
        !photos(for: noteID, root: root).isEmpty
    }

    @discardableResult
    static func add(imageData: Data, to noteID: UUID, root: URL? = rootFolder, now: Date = Date()) throws -> URL {
        guard let image = UIImage(data: imageData) else { throw PhotoError.unreadable }
        return try add(image, to: noteID, root: root, now: now)
    }

    @discardableResult
    static func add(_ image: UIImage, to noteID: UUID, root: URL? = rootFolder, now: Date = Date()) throws -> URL {
        guard let folder = folder(for: noteID, root: root) else { throw PhotoError.noStorage }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard let data = downscaled(image).jpegData(compressionQuality: 0.8) else { throw PhotoError.unreadable }
        let stamp = String(format: "%013.0f", now.timeIntervalSince1970 * 1000)
        let url = folder.appendingPathComponent("\(stamp)-\(UUID().uuidString.prefix(8)).jpg")
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }

    /// Redraws the photo upright at no more than `maxPixelSize`. Drawing into a new bitmap is what
    /// leaves the original's metadata behind.
    static func downscaled(_ image: UIImage) -> UIImage {
        let width = image.size.width * image.scale
        let height = image.size.height * image.scale
        guard width > 0, height > 0 else { return image }
        let factor = min(1, maxPixelSize / max(width, height))
        let target = CGSize(width: (width * factor).rounded(), height: (height * factor).rounded())
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }

    static func delete(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
    }

    static func deleteAll(for noteID: UUID, root: URL? = rootFolder) {
        guard let folder = folder(for: noteID, root: root) else { return }
        try? FileManager.default.removeItem(at: folder)
    }

    static func deleteEverything(root: URL? = rootFolder) {
        guard let root else { return }
        try? FileManager.default.removeItem(at: root)
    }

    /// Removes photo folders whose note no longer exists. Folders changed in the last day are left
    /// alone, so a note that's still being written never loses its photos.
    static func removeOrphans(keeping noteIDs: Set<UUID>, root: URL? = rootFolder, now: Date = Date()) {
        guard let root,
              let folders = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: [.contentModificationDateKey]) else { return }
        for folder in folders {
            guard let id = UUID(uuidString: folder.lastPathComponent), !noteIDs.contains(id) else { continue }
            let changed = (try? folder.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            if now.timeIntervalSince(changed) > 24 * 3600 { try? FileManager.default.removeItem(at: folder) }
        }
    }
}
