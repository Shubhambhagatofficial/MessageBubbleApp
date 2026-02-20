import SwiftUI

/// Fullscreen image viewer presented over `FileBubbleView` on tap.
///
/// Gestures:
/// - **Pinch** — zoom 1× → 5×  (`MagnificationGesture`, two-finger)
/// - **Drag**  — pan when zoomed; swipe-down (>120 pt) to dismiss when at 1×
/// - **Double-tap** — snap back to 1× and reset pan offset
/// - **Close button** — always-visible escape hatch
struct FullscreenImageViewer: View {

    let imagePath: String

    @Environment(\.dismiss) private var dismiss

    // MARK: Image state

    @State private var image: UIImage?
    @State private var isLoading = true
    @State private var loadFailed = false

    // MARK: Gesture state

    @State private var scale:      CGFloat = 1.0
    @State private var lastScale:  CGFloat = 1.0
    @State private var offset:     CGSize  = .zero
    @State private var lastOffset: CGSize  = .zero

    // MARK: Body

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()

            Group {
                if isLoading {
                    ProgressView().tint(.white)
                } else if loadFailed || image == nil {
                    unavailablePlaceholder
                } else if let image {
                    zoomableImage(image)
                }
            }

            closeButton
        }
        .task { await loadFullImage() }
        .statusBarHidden(true)
        .preferredColorScheme(.dark)
    }

    // MARK: Zoomable image

    private func zoomableImage(_ uiImage: UIImage) -> some View {
        Image(uiImage: uiImage)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .scaleEffect(scale)
            .offset(offset)
            .gesture(zoomGesture)
            .gesture(panGesture)
            .onTapGesture(count: 2) { resetZoom() }
    }

    // MARK: Zoom gesture (MagnificationGesture — two fingers)

    private var zoomGesture: some Gesture {
        MagnificationGesture()
            .onChanged { value in
                let raw = lastScale * value
                scale = min(max(raw, 1.0), 5.0)    // clamp 1× – 5×
            }
            .onEnded { _ in
                lastScale = scale
                // Snap back to 1× if user pinches below minimum.
                if scale < 1.0 {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                        resetZoom()
                    }
                }
            }
    }

    // MARK: Pan / dismiss gesture (DragGesture — one finger)

    private var panGesture: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
                if scale > 1.0 {
                    // Pan the image while zoomed.
                    // Clamp so the image edge never passes the screen centre.
                    let maxX = (scale - 1) * UIScreen.main.bounds.width  / 2
                    let maxY = (scale - 1) * UIScreen.main.bounds.height / 2
                    offset = CGSize(
                        width:  clamp(lastOffset.width  + value.translation.width,  in: -maxX...maxX),
                        height: clamp(lastOffset.height + value.translation.height, in: -maxY...maxY)
                    )
                } else {
                    // At 1×: only track vertical movement for the dismiss gesture.
                    offset = CGSize(width: 0, height: value.translation.height)
                }
            }
            .onEnded { value in
                if scale <= 1.0 && value.translation.height > 120 {
                    // Swipe-down past threshold → dismiss with slide animation.
                    withAnimation(.easeIn(duration: 0.2)) { offset.height = UIScreen.main.bounds.height }
                    dismiss()
                } else if scale > 1.0 {
                    lastOffset = offset
                } else {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { offset = .zero }
                }
            }
    }

    // MARK: Close button

    private var closeButton: some View {
        Button {
            dismiss()
        } label: {
            Image(systemName: "xmark.circle.fill")
                .font(.title)
                // Two-layer rendering: white icon on a translucent gray circle.
                .foregroundStyle(.white, Color(.systemGray2).opacity(0.6))
                .padding(16)
        }
        .accessibilityLabel("Close")
    }

    // MARK: Error state

    private var unavailablePlaceholder: some View {
        VStack(spacing: 12) {
            Image(systemName: "photo.fill")
                .font(.system(size: 52))
                .foregroundStyle(Color(.systemGray3))
            Text("Image unavailable")
                .font(.subheadline)
                .foregroundStyle(Color(.systemGray3))
        }
    }

    // MARK: Async loading

    /// Loads the full-size image, checking `ImageCache` before hitting the disk.
    private func loadFullImage() async {
        // The thumbnail task may have already cached the full image under this key.
        if let cached = await ImageCache.shared.image(for: imagePath) {
            image = cached
            isLoading = false
            return
        }

        let loaded = await Task.detached(priority: .userInitiated) {
            UIImage(contentsOfFile: imagePath)
        }.value

        if let loaded {
            await ImageCache.shared.insert(loaded, for: imagePath)
            image = loaded
        } else {
            loadFailed = true
        }
        isLoading = false
    }

    // MARK: Helpers

    private func resetZoom() {
        scale      = 1.0
        lastScale  = 1.0
        offset     = .zero
        lastOffset = .zero
    }

    private func clamp(_ value: CGFloat, in range: ClosedRange<CGFloat>) -> CGFloat {
        min(range.upperBound, max(range.lowerBound, value))
    }
}
