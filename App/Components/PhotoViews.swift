import PhotosUI
import SwiftUI
import UIKit

/// The Photos section of an open task or note: thumbnails, Add from library, Take photo. This is the
/// only place photos appear. While the app isn't active (the app switcher), they're covered.
struct PhotosSection: View {
    let itemID: UUID
    /// "task" or "note", for the footer.
    var itemName = "note"
    var onChange: () -> Void = {}
    @Environment(\.scenePhase) private var scenePhase
    @Environment(AppRouter.self) private var router
    @State private var photos: [URL] = []
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showCamera = false
    @State private var viewing: PhotoRef?

    var body: some View {
        Section {
            if !photos.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 88), spacing: 8)], spacing: 8) {
                    ForEach(Array(photos.enumerated()), id: \.element) { index, url in
                        Button { viewing = PhotoRef(url: url) } label: {
                            PhotoThumbnail(url: url, hidden: scenePhase != .active)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Photo \(index + 1) of \(photos.count)")
                        .accessibilityIdentifier("photo-\(index)")
                    }
                }
                .padding(.vertical, 4)
                // Presented from the grid, not the Section: a modifier on a List section can be
                // lost when its rows are rebuilt, so the viewer opened and closed straight away.
                .fullScreenCover(item: $viewing) { ref in
                    PhotoViewer(url: ref.url) {
                        PhotoStore.delete(ref.url)
                        reload()
                        onChange()
                    }
                }
            }
            PhotosPicker(selection: $pickerItems, maxSelectionCount: 6, matching: .images) {
                Label("Add from library", systemImage: "photo.on.rectangle")
            }
            .accessibilityIdentifier("photoLibrary")
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button { showCamera = true } label: { Label("Take photo", systemImage: "camera") }
                    .accessibilityIdentifier("photoCamera")
            }
        } header: {
            Text("Photos")
        } footer: {
            Text("Photos stay on this iPhone inside this \(itemName). They don't show in lists, on Home, in widgets, sharing or backups. Don't photograph associates, customers or confidential screens, and follow your store's photo policy.")
        }
        .onAppear(perform: reload)
        .onChange(of: pickerItems) { _, items in
            guard !items.isEmpty else { return }
            Task {
                var failed = 0
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       (try? PhotoStore.add(imageData: data, to: itemID)) != nil {
                        continue
                    }
                    failed += 1
                }
                pickerItems = []
                reload()
                onChange()
                if failed > 0 { router.showToast("Couldn't add \(failed) photo\(failed == 1 ? "" : "s")") }
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in
                if (try? PhotoStore.add(image, to: itemID)) == nil { router.showToast("Couldn't save that photo") }
                reload()
                onChange()
            }
            .ignoresSafeArea()
        }
    }

    private func reload() {
        photos = PhotoStore.photos(for: itemID)
    }
}

struct PhotoRef: Identifiable {
    let url: URL
    var id: String { url.path }
}

/// A square thumbnail, made small off the main thread so a big photo doesn't stall scrolling.
struct PhotoThumbnail: View {
    let url: URL
    let hidden: Bool
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.surface)
            if let image, !hidden {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: hidden ? "eye.slash" : "photo").foregroundStyle(.secondary)
            }
        }
        .frame(minWidth: 88, maxWidth: .infinity)
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .task(id: url) {
            let path = url.path
            image = await Task.detached(priority: .userInitiated) {
                UIImage(contentsOfFile: path)?.preparingThumbnail(of: CGSize(width: 240, height: 240))
            }.value
        }
    }
}

/// One photo, full size, with Delete (asks first).
struct PhotoViewer: View {
    let url: URL
    let onDelete: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            Group {
                if scenePhase == .active, let image = UIImage(contentsOfFile: url.path) {
                    Image(uiImage: image).resizable().scaledToFit()
                        .accessibilityLabel("Photo")
                } else {
                    Image(systemName: "eye.slash").font(.largeTitle).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black.opacity(0.92))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .destructiveAction) {
                    Button(role: .destructive) { confirmDelete = true } label: { Label("Delete", systemImage: "trash") }
                        .accessibilityIdentifier("photoDelete")
                }
            }
            .confirmationDialog("Delete this photo?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete photo", role: .destructive) {
                    onDelete()
                    dismiss()
                }
            } message: {
                Text("It can't be brought back.")
            }
        }
    }
}

/// The system camera, returning one photo. Nothing is saved to the photo library.
struct CameraPicker: UIViewControllerRepresentable {
    let onPhoto: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { parent.onPhoto(image) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}
