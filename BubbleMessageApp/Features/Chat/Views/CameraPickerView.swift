import SwiftUI
import UIKit

/// A `UIViewControllerRepresentable` wrapper around `UIImagePickerController`
/// configured for camera capture.
///
/// ## Usage
/// Present as a `.sheet` and handle the image in `onImageCaptured`:
/// ```swift
/// .sheet(isPresented: $showCamera) {
///     CameraPickerView { image in
///         Task { await viewModel.handlePickedImage(image) }
///     }
/// }
/// ```
///
/// ## Why UIImagePickerController and not PHPickerViewController?
/// `PHPickerViewController` does **not** support camera capture; it is gallery-only.
/// `UIImagePickerController` with `.sourceType = .camera` is still the correct
/// API for in-app camera access on iOS.
struct CameraPickerView: UIViewControllerRepresentable {

    /// Called on the main actor with the captured image. Never called on cancellation.
    let onImageCaptured: (UIImage) -> Void

    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator {
        Coordinator(onImageCaptured: onImageCaptured, dismiss: dismiss)
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.allowsEditing = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    // MARK: Coordinator

    final class Coordinator: NSObject,
                              UIImagePickerControllerDelegate,
                              UINavigationControllerDelegate {

        private let onImageCaptured: (UIImage) -> Void
        private let dismiss: DismissAction

        init(onImageCaptured: @escaping (UIImage) -> Void, dismiss: DismissAction) {
            self.onImageCaptured = onImageCaptured
            self.dismiss = dismiss
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            defer { dismiss() }
            guard let image = info[.originalImage] as? UIImage else { return }
            onImageCaptured(image)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            dismiss()
        }
    }
}
