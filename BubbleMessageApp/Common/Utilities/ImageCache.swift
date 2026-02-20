import UIKit

/// Actor-isolated, in-memory image cache.
///
/// ## Why an actor?
/// `UIImage` is `@unchecked Sendable` — it's internally thread-safe but Swift
/// doesn't know that. Wrapping the dictionary in an actor gives compile-time
/// proof that no two callers can read and write the store simultaneously,
/// without locks or `DispatchQueue` boilerplate.
///
/// ## Memory pressure
/// Call `clear()` in response to `UIApplication.didReceiveMemoryWarningNotification`
/// to evict all entries. The next access regenerates from disk.
actor ImageCache {

    static let shared = ImageCache()
    private init() {}

    // String key = absolute file-system path (consistent with ThumbnailGenerator).
    private var store: [String: UIImage] = [:]

    // MARK: Interface

    func image(for path: String) -> UIImage? {
        store[path]
    }

    func insert(_ image: UIImage, for path: String) {
        store[path] = image
    }

    func remove(for path: String) {
        store.removeValue(forKey: path)
    }

    /// Evict everything — call on memory warning.
    func clear() {
        store.removeAll()
    }
}
