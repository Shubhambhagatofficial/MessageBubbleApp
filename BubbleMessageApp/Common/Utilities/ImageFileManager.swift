import UIKit

/// Saves user-picked images to the local filesystem and returns their metadata.
///
/// ## Directory layout
/// ```
/// ~/Library/Application Support/Bubble/images/<UUID>.jpg   ← full-size (persisted)
/// ~/Library/Caches/Bubble/thumbnails/<UUID>_thumb.jpg      ← regeneratable (managed by ThumbnailGenerator)
/// ```
///
/// **Why Application Support, not Documents?**
/// - `Documents/` is user-visible in the Files app and backed up to iCloud by default —
///   unnecessary for internally-managed chat attachments.
/// - `Application Support/` is backed up but not user-visible.
/// - `Caches/` is **not** backed up; thumbnails live there because they are always
///   regeneratable from the source image.
///
/// **Why not store image data in the DB?**
/// - SQLite/SwiftData rows are loaded into RAM during queries; embedding binary blobs
///   forces every message fetch to deserialise megabytes of image data.
/// - File-path strings are tiny (~80 bytes) and let the OS page images in/out on demand.
/// - The OS file cache (unified buffer cache) is shared across processes; the DB blob
///   approach duplicates bytes in both the DB page cache and the decoded UIImage buffer.
enum ImageFileManager {

    // MARK: Public types

    struct AttachmentResult {
        /// Absolute path in Application Support — stable across app launches.
        let path: String
        /// File size in bytes (from filesystem attributes after write).
        let fileSize: Int
        /// Absolute path of the generated thumbnail in Caches, or `nil` if generation failed.
        let thumbnailPath: String?
    }

    // MARK: Public API

    /// Saves `image` to `Application Support/Bubble/images/` as a JPEG and generates
    /// a thumbnail via `ThumbnailGenerator`.
    ///
    /// - Parameter image: The full-size `UIImage` from the picker or camera.
    /// - Returns: An `AttachmentResult` with path, size, and thumbnail path,
    ///   or `nil` if the JPEG could not be written.
    static func save(_ image: UIImage) async -> AttachmentResult? {
        // Encoding is CPU-bound — keep it off the main thread.
        let result: (path: String, data: Data)? = await Task.detached(priority: .userInitiated) {
            guard let data = image.jpegData(compressionQuality: 0.85) else { return nil }
            let filename = "\(UUID().uuidString).jpg"
            let path = imagesDirectory.appendingPathComponent(filename).path
            do {
                try data.write(to: URL(fileURLWithPath: path), options: .atomic)
                return (path, data)
            } catch {
                return nil
            }
        }.value

        guard let (path, data) = result else { return nil }

        // File size from the written data length is reliable; avoids a stat() call.
        let fileSize = data.count

        // Generate (or retrieve) a thumbnail — returns nil if generation fails.
        let thumbnailPath: String? = await withCheckedContinuation { continuation in
            Task.detached(priority: .utility) {
                // ThumbnailGenerator writes to Caches/Bubble/thumbnails/ internally.
                // We need its disk path so we can store it in the DB.
                let thumbPath = ThumbnailGenerator.thumbnailDiskPath(for: path)
                // Pre-warm the memory cache by loading the thumbnail.
                _ = await ThumbnailGenerator.thumbnail(for: path)
                continuation.resume(returning: FileManager.default.fileExists(atPath: thumbPath) ? thumbPath : nil)
            }
        }

        return AttachmentResult(path: path, fileSize: fileSize, thumbnailPath: thumbnailPath)
    }

    // MARK: Remote → Local

    /// Returns `true` if the path looks like a remote URL.
    static func isRemotePath(_ path: String) -> Bool {
        path.hasPrefix("http://") || path.hasPrefix("https://")
    }

    /// If `path` is a remote URL, downloads the image and saves it locally.
    /// Returns the local file path. If `path` is already local, returns it as-is.
    /// Returns `nil` if the download or save fails.
    static func localPath(for path: String) async -> String? {
        guard isRemotePath(path) else { return path }

        // Check if we already downloaded this URL (keyed by its SHA-like hash).
        let filename = stableFilename(for: path)
        let localURL = imagesDirectory.appendingPathComponent(filename)
        if FileManager.default.fileExists(atPath: localURL.path) {
            return localURL.path
        }

        // Download
        guard let url = URL(string: path) else { return nil }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            try data.write(to: localURL, options: .atomic)
            return localURL.path
        } catch {
            return nil
        }
    }

    /// Deterministic filename for a URL so we don't re-download.
    private static func stableFilename(for urlString: String) -> String {
        let hash = urlString.utf8.reduce(into: UInt64(5381)) { h, byte in
            h = h &* 33 &+ UInt64(byte)
        }
        return "remote_\(hash).jpg"
    }

    // MARK: Private: directories

    /// `~/Library/Application Support/Bubble/images/` — created once on first access.
    static let imagesDirectory: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir  = base.appendingPathComponent("Bubble/images", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()
}
