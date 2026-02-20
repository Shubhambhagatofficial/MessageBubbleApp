import SwiftUI

/// Renders a file/image message bubble.
///
/// Replaces the static placeholder in `FileBubbleContent` with:
/// - Async thumbnail loading (4-level cache via `ThumbnailGenerator`)
/// - Three render states: loading / loaded / error
/// - Optional caption (`message.message` when non-empty)
/// - File size badge in MB
/// - Tap → fullscreen viewer
///
/// Kept as a separate struct so `MessageBubbleView` can skip it entirely
/// for text-only rows during SwiftUI's diffing pass.
struct FileBubbleView: View {

    let message: Message
    let isUser: Bool

    // MARK: State

    @State private var thumbnail: UIImage?
    @State private var loadState: LoadState = .loading
    @State private var showFullscreen = false

    private var file: MessageFile? { message.file }

    // MARK: Body

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            imageArea
                .onTapGesture { showFullscreen = true }

            if let file {
                bottomMeta(file: file)
            }
        }
        .padding(.top, 8)
        // `.task` is tied to the view's lifetime — SwiftUI cancels it automatically
        // when the cell scrolls off-screen, preventing background work for hidden rows.
        .task(id: file?.path) { await loadThumbnail() }
        .fullScreenCover(isPresented: $showFullscreen) {
            if let file {
                FullscreenImageViewer(imagePath: file.path)
            }
        }
    }

    // MARK: Image area

    @ViewBuilder
    private var imageArea: some View {
        ZStack {
            switch loadState {
            case .loading:
                loadingView
            case .loaded:
                if let thumb = thumbnail {
                    Image(uiImage: thumb)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .transition(.opacity.animation(.easeIn(duration: 0.2)))
                } else {
                    errorView
                }
            case .error:
                errorView
            }
        }
        .frame(width: 216, height: 160)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .padding([.horizontal, .top], 8)
        .padding(.bottom, 6)
        // Extend tap area to the full frame, including empty space.
        .contentShape(Rectangle())
    }

    private var loadingView: some View {
        ZStack {
            Color(.systemGray5)
            ProgressView()
                .tint(isUser ? .white : .secondary)
        }
    }

    private var errorView: some View {
        ZStack {
            Color(.systemGray5)
            VStack(spacing: 8) {
                Image(systemName: "photo.fill")
                    .font(.system(size: 32))
                    .foregroundStyle(Color(.systemGray3))
                Text("Unavailable")
                    .font(.caption2)
                    .foregroundStyle(Color(.systemGray3))
            }
        }
    }

    // MARK: Caption + size

    @ViewBuilder
    private func bottomMeta(file: MessageFile) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            // Caption: only shown when the message body is non-empty.
            if !message.message.isEmpty {
                Text(message.message)
                    .font(.subheadline)
                    .foregroundStyle(isUser ? AppTheme.Bubble.userText : AppTheme.Bubble.agentText)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 10)
            }

            HStack(spacing: 4) {
                Image(systemName: "paperclip")
                    .font(.caption2)
                Text(formattedSize(file.fileSize))
                    .font(.caption)
            }
            .foregroundStyle(isUser ? Color.white.opacity(0.7) : Color.secondary)
            .padding(.horizontal, 10)
            .padding(.bottom, 8)
        }
    }

    // MARK: Async loading

    private func loadThumbnail() async {
        guard let file else {
            loadState = .error
            return
        }

        loadState = .loading

        let result = await ThumbnailGenerator.thumbnail(
            for: file.path,
            existingThumbnailPath: file.thumbnail?.path
        )

        // Guard against a race where the task was cancelled mid-flight
        // and the view has already been deallocated.
        guard !Task.isCancelled else { return }

        if let result {
            thumbnail  = result
            loadState  = .loaded
        } else {
            loadState  = .error
        }
    }

    // MARK: Helpers

    private func formattedSize(_ bytes: Int) -> String {
        switch bytes {
        case ..<1_024:               return "\(bytes) B"
        case ..<(1_024 * 1_024):    return String(format: "%.1f KB", Double(bytes) / 1_024)
        default:                     return String(format: "%.1f MB", Double(bytes) / 1_048_576)
        }
    }

    private enum LoadState { case loading, loaded, error }
}
