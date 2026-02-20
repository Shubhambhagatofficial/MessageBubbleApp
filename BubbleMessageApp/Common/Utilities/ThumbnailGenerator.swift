import UIKit

/// Generates, saves, and caches downscaled image thumbnails.
///
/// ## Four-level lookup (fastest → slowest)
/// 1. **Memory cache** (`ImageCache`) — zero I/O, sub-millisecond
/// 2. **Disk cache** (Caches/Bubble/thumbnails/) — one file read, no CPU scaling
/// 3. **Pre-existing thumbnail** (`existingThumbnailPath`) — caller-supplied saved path
/// 4. **Generate** — load full image, `preparingThumbnail(of:)`, write JPEG to disk
///
/// `preparingThumbnail(of:)` uses ImageIO's thumbnail pipeline internally:
/// it reads only the image header + a low-res embedded thumbnail where possible,
/// avoiding decoding the full-resolution image into memory.
enum ThumbnailGenerator {

    static let maxDimension: CGFloat = 320

    // MARK: Public

    /// Returns a thumbnail `UIImage` for the image at `sourcePath`.
    ///
    /// - Parameters:
    ///   - sourcePath: Absolute path to the full-size source image.
    ///   - existingThumbnailPath: Optional path to an already-saved thumbnail
    ///     (e.g. stored in `MessageFile.thumbnail.path`). Checked before generating.
    static func thumbnail(
        for sourcePath: String,
        existingThumbnailPath: String? = nil
    ) async -> UIImage? {

        let cacheKey = sourcePath   // memory cache is keyed to the source path

        // 1 — Memory cache
        if let cached = await ImageCache.shared.image(for: cacheKey) {
            return cached
        }

        // 2 — Disk cache (previously generated thumbnail)
        let diskPath = thumbnailDiskPath(for: sourcePath)
        if let saved = UIImage(contentsOfFile: diskPath) {
            await ImageCache.shared.insert(saved, for: cacheKey)
            return saved
        }

        // 3 — Pre-existing thumbnail supplied by the caller (resolve remote if needed)
        if let thumbPath = existingThumbnailPath,
           let resolvedThumb = await ImageFileManager.localPath(for: thumbPath),
           let existing = UIImage(contentsOfFile: resolvedThumb) {
            await ImageCache.shared.insert(existing, for: cacheKey)
            return existing
        }

        // 4 — Resolve the source path (download if remote URL)
        guard let localSource = await ImageFileManager.localPath(for: sourcePath) else {
            return nil
        }

        // 5 — Generate: detach to a background thread so the main actor
        //     is never blocked by image I/O or pixel resizing.
        return await Task.detached(priority: .userInitiated) {
            guard let original = UIImage(contentsOfFile: localSource) else { return nil }
            let size = targetSize(for: original.size)
            guard let thumb = original.preparingThumbnail(of: size) else { return nil }
            saveToDisk(thumb, at: diskPath)
            await ImageCache.shared.insert(thumb, for: cacheKey)
            return thumb
        }.value
    }

    // MARK: Internal helpers

    /// Deterministic cache path keyed to the source filename (UUID-based, unique).
    /// Exposed as `internal` so `ImageFileManager` can check whether a thumbnail
    /// was written after calling `thumbnail(for:)`.
    static func thumbnailDiskPath(for sourcePath: String) -> String {
        let stem = URL(fileURLWithPath: sourcePath)
            .deletingPathExtension()
            .lastPathComponent
        return cacheDirectory
            .appendingPathComponent("\(stem)_thumb.jpg")
            .path
    }

    /// Created once; `createDirectory` is a no-op if the directory already exists.
    private static let cacheDirectory: URL = {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let dir  = base.appendingPathComponent("Bubble/thumbnails", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    /// Scale the image so its longer edge equals `maxDimension`, preserving aspect ratio.
    private static func targetSize(for size: CGSize) -> CGSize {
        let longest = max(size.width, size.height)
        guard longest > maxDimension else { return size }    // already small enough
        let scale = maxDimension / longest
        return CGSize(width: (size.width  * scale).rounded(),
                      height: (size.height * scale).rounded())
    }

    private static func saveToDisk(_ image: UIImage, at path: String) {
        guard let data = image.jpegData(compressionQuality: 0.75) else { return }
        try? data.write(to: URL(fileURLWithPath: path), options: .atomic)
    }
}
