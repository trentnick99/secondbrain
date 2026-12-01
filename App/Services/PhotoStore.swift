import Foundation
import UIKit

/// Photos attached to tasks and notes. Each item's photos are files in the app's private storage,
/// one folder per item (named by its id). They're shown only inside the open task or note: never in
/// lists, on Home, in widgets, in sharing or in backups. Re-encoding each photo drops its original
/// metadata, including where it was taken.
enum PhotoStore {
    enum PhotoError: Error { case unreadable, noStorage }

    /// Longest side kept, in pixels. Plenty to read a label or a shelf, and far smaller than a camera original.
    static let maxPixelSize: CGFloat = 2048

    /// Named "NotePhotos" because notes had photos first (build 19); tasks' folders sit beside them.
    static var rootFolder: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("NotePhotos", isDirectory: true)
    }

    static func folder(for itemID: UUID, root: URL? = rootFolder) -> URL? {
        root?.appendingPathComponent(itemID.uuidString, isDirectory: true)
    }

    /// The item's photos, oldest first (file names start with the time they were added).
    static func photos(for itemID: UUID, root: URL? = rootFolder) -> [URL] {
        guard let folder = folder(for: itemID, root: root),
              let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { return [] }
        return files.filter { $0.pathExtension.lowercased() == "jpg" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    static func hasPhotos(_ itemID: UUID, root: URL? = rootFolder) -> Bool {
        !photos(for: itemID, root: root).isEmpty
    }

    @discardableResult
    static func add(imageData: Data, to itemID: UUID, root: URL? = rootFolder, now: Date = Date()) throws -> URL {
        guard let image = UIImage(data: imageData) else { throw PhotoError.unreadable }
        return try add(image, to: itemID, root: root, now: now)
    }

    @discardableResult
    static func add(_ image: UIImage, to itemID: UUID, root: URL? = rootFolder, now: Date = Date()) throws -> URL {
        guard let folder = folder(for: itemID, root: root) else { throw PhotoError.noStorage }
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

    static func deleteAll(for itemID: UUID, root: URL? = rootFolder) {
        guard let folder = folder(for: itemID, root: root) else { return }
        try? FileManager.default.removeItem(at: folder)
    }

    static func deleteEverything(root: URL? = rootFolder) {
        guard let root else { return }
        try? FileManager.default.removeItem(at: root)
    }

    /// Removes photo folders whose task or note no longer exists. Folders changed in the last day are
    /// left alone, so an item that's still being written never loses its photos.
    static func removeOrphans(keeping itemIDs: Set<UUID>, root: URL? = rootFolder, now: Date = Date()) {
        guard let root,
              let folders = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: [.contentModificationDateKey]) else { return }
        for folder in folders {
            guard let id = UUID(uuidString: folder.lastPathComponent), !itemIDs.contains(id) else { continue }
            let changed = (try? folder.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            if now.timeIntervalSince(changed) > 24 * 3600 { try? FileManager.default.removeItem(at: folder) }
        }
    }
}
