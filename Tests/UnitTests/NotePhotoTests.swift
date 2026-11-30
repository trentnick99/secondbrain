import ImageIO
import SwiftData
import UIKit
import UniformTypeIdentifiers
import XCTest
@testable import SecondBrain

/// Note photos: kept small, stripped of where they were taken, one folder per note, and removed
/// with the note or with Delete all data.
@MainActor
final class NotePhotoTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("NotePhotos-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func photo(width: CGFloat, height: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { ctx in
            UIColor.systemTeal.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
    }

    /// A JPEG carrying a GPS location, like one straight from a phone camera.
    private func jpegWithLocation() throws -> Data {
        let image = try XCTUnwrap(photo(width: 640, height: 480).cgImage)
        let data = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
        let gps: [CFString: Any] = [kCGImagePropertyGPSLatitude: 36.37, kCGImagePropertyGPSLatitudeRef: "N",
                                    kCGImagePropertyGPSLongitude: 94.21, kCGImagePropertyGPSLongitudeRef: "W"]
        CGImageDestinationAddImage(destination, image, [kCGImagePropertyGPSDictionary: gps] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return data as Data
    }

    private func properties(_ url: URL) throws -> [CFString: Any] {
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
        return try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    }

    func testAPhotoIsKeptSmallAndInItsNotesFolder() throws {
        let note = UUID()
        let url = try NotePhotoStore.add(photo(width: 4032, height: 3024), to: note, root: root)
        let props = try properties(url)
        let width = try XCTUnwrap(props[kCGImagePropertyPixelWidth] as? Int)
        let height = try XCTUnwrap(props[kCGImagePropertyPixelHeight] as? Int)
        XCTAssertEqual(max(width, height), 2048, "The long side is capped")
        XCTAssertEqual(width * 3, height * 4, "The shape is kept")
        XCTAssertEqual(NotePhotoStore.photos(for: note, root: root), [url])
        XCTAssertTrue(NotePhotoStore.hasPhotos(note, root: root))
        XCTAssertFalse(NotePhotoStore.hasPhotos(UUID(), root: root), "Another note has none")
    }

    func testWhereAPhotoWasTakenIsNotKept() throws {
        let original = try jpegWithLocation()
        let source = try XCTUnwrap(CGImageSourceCreateWithData(original as CFData, nil))
        let before = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        XCTAssertNotNil(before?[kCGImagePropertyGPSDictionary], "The test photo really has a location")

        let url = try NotePhotoStore.add(imageData: original, to: UUID(), root: root)
        XCTAssertNil(try properties(url)[kCGImagePropertyGPSDictionary], "The saved copy has no location")
    }

    func testPhotosAreInTheOrderTheyWereAddedAndCanBeDeleted() throws {
        let note = UUID()
        let first = try NotePhotoStore.add(photo(width: 100, height: 100), to: note, root: root, now: Date(timeIntervalSince1970: 1_000))
        let second = try NotePhotoStore.add(photo(width: 100, height: 100), to: note, root: root, now: Date(timeIntervalSince1970: 2_000))
        XCTAssertEqual(NotePhotoStore.photos(for: note, root: root), [first, second])
        NotePhotoStore.delete(first)
        XCTAssertEqual(NotePhotoStore.photos(for: note, root: root), [second])
        NotePhotoStore.deleteAll(for: note, root: root)
        XCTAssertTrue(NotePhotoStore.photos(for: note, root: root).isEmpty)
    }

    func testOrphanedPhotosGoOnlyWhenTheyreOld() throws {
        let kept = UUID(), gone = UUID(), fresh = UUID()
        for id in [kept, gone, fresh] { try NotePhotoStore.add(photo(width: 50, height: 50), to: id, root: root) }
        let old = Date().addingTimeInterval(-3 * 86_400)
        for id in [kept, gone] {
            try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: try XCTUnwrap(NotePhotoStore.folder(for: id, root: root)).path)
        }
        NotePhotoStore.removeOrphans(keeping: [kept], root: root)
        XCTAssertTrue(NotePhotoStore.hasPhotos(kept, root: root), "A note that exists keeps its photos")
        XCTAssertFalse(NotePhotoStore.hasPhotos(gone, root: root), "A deleted note's old photos are removed")
        XCTAssertTrue(NotePhotoStore.hasPhotos(fresh, root: root), "A note still being written isn't touched")
    }

    func testDeleteAllDataRemovesPhotos() throws {
        let container = try PersistenceController.makeInMemory()
        let context = ModelContext(container)
        let note = Note(title: "Endcap", body: "")
        context.insert(note)
        try NotePhotoStore.add(photo(width: 50, height: 50), to: note.id, root: root)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "photos-\(UUID())"))
        BackupService.deleteEverything(in: context, defaults: defaults, backupsFolder: nil, photosFolder: root)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.path), "Every note photo is gone")
    }
}
