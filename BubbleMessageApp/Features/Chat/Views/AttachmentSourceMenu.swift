import SwiftUI
import PhotosUI

/// The `+` button in `ChatInputBar` that lets the user choose between
/// camera capture and gallery selection.
///
/// ## Flow
/// 1. Tap `+` → `.confirmationDialog` ("Camera" / "Photo Library")
/// 2a. Camera → `.sheet(CameraPickerView)` → `onImagePicked(UIImage)`
/// 2b. Gallery → `.photosPicker` → `.task(id: galleryItem)` loads the image → `onImagePicked(UIImage)`
///
/// ## Why `.task(id:)` for gallery loading?
/// `PhotosUI.PhotosPickerItem.loadTransferable` is async. `.task(id: galleryItem)`
/// re-runs whenever `galleryItem` changes (i.e. every new selection) and is
/// automatically cancelled if the view disappears — zero manual lifecycle management.
struct AttachmentSourceMenu: View {

    /// Called once a `UIImage` is ready (from camera or gallery).
    /// The caller is responsible for dispatching to a `Task` if async work is needed.
    let onImagePicked: (UIImage) -> Void

    // MARK: Private state

    @State private var showSourceDialog  = false
    @State private var showCamera        = false
    @State private var showGallery       = false
    @State private var galleryItem: PhotosPickerItem?

    // MARK: Body

    var body: some View {
        Button(action: { showSourceDialog = true }) {
            Image(systemName: "plus.circle.fill")
                .font(.system(size: 32))
                .foregroundStyle(AppTheme.InputBar.attachmentIcon)
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel("Attach image")
        // Source picker dialog
        .confirmationDialog("Add Attachment", isPresented: $showSourceDialog) {
            Button("Camera") { showCamera = true }
            Button("Photo Library") { showGallery = true }
            Button("Cancel", role: .cancel) {}
        }
        // Camera sheet
        .sheet(isPresented: $showCamera) {
            CameraPickerView(onImageCaptured: onImagePicked)
        }
        // Gallery picker (system sheet — no manual dismiss needed)
        .photosPicker(
            isPresented: $showGallery,
            selection: $galleryItem,
            matching: .images,
            photoLibrary: .shared()
        )
        // Load the selected photo asynchronously.
        // `.task(id:)` cancels any in-flight load when galleryItem changes or
        // the view disappears, preventing stale image callbacks.
        .task(id: galleryItem) {
            guard let item = galleryItem else { return }
            defer { galleryItem = nil }     // reset so next selection re-triggers
            if let data = try? await item.loadTransferable(type: Data.self),
               let image = UIImage(data: data) {
                onImagePicked(image)
            }
        }
    }
}
