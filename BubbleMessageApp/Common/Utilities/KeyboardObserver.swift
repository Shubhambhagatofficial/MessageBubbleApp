import UIKit
import Observation

/// Tracks the software keyboard frame and publishes its visible height.
///
/// ## When NOT to use this
///
/// For **iOS 16+ SwiftUI-only screens**, don't use this class at all.
/// Use the declarative stack instead:
///
/// ```swift
/// ScrollView { messageList }
///     .ignoresSafeArea(.keyboard)             // (1)
///     .safeAreaInset(edge: .bottom) {          // (2)
///         ChatInputBar(...)
///     }
/// ```
///
/// Why this avoids layout jumps:
/// - **(1)** tells SwiftUI the scroll view must NOT adjust its own frame when
///   the keyboard appears. Without this, the scroll view shrinks AND the safe
///   area inset grows — the input bar jumps by the safe area amount twice.
/// - **(2)** pins `ChatInputBar` to the current safe-area bottom edge.
///   SwiftUI animates the edge in sync with the UIKit keyboard animation curve
///   (it reads the same `UIKeyboardAnimationDurationUserInfoKey` and
///   `UIKeyboardAnimationCurveUserInfoKey` that UIKit uses internally).
///   No manual `withAnimation` or offset calculation is required.
///
/// ## When to use this
///
/// - You need raw keyboard height for a **custom animation** or a
///   **UIKit-based layer** that lives below SwiftUI.
/// - You are supporting iOS 15 or older where `safeAreaInset` behaves differently.
/// - You need `animationDuration` to synchronise a non-SwiftUI transition.
///
/// ## Layout jump causes (and fixes)
///
/// | Cause | Symptom | Fix |
/// |---|---|---|
/// | Double adjustment | Input bar moves 2× the expected distance | Add `.ignoresSafeArea(.keyboard)` to the ScrollView |
/// | Height state change during animation | Input bar jumps then settles | Animate with the keyboard's own curve/duration from the notification |
/// | `@State var keyboardHeight` in a parent | Entire parent re-renders | Move keyboard state to a leaf `@Observable` object |
/// | `GeometryReader` inside a list cell | Every cell re-measures on keyboard show | Never read geometry inside list cells |
@Observable
final class KeyboardObserver {

    // MARK: Published state

    /// Visible height of the keyboard above the home indicator (0 when hidden).
    private(set) var height: CGFloat = 0

    /// Matches the UIKit keyboard animation duration; use this when driving
    /// a manual `withAnimation(.easeInOut(duration: animationDuration))`.
    private(set) var animationDuration: TimeInterval = 0.25

    // MARK: Init

    init() { subscribe() }

    deinit {
        tokens.forEach { NotificationCenter.default.removeObserver($0) }
    }

    // MARK: Private

    private var tokens: [NSObjectProtocol] = []

    private func subscribe() {
        // `keyboardWillChangeFrameNotification` fires for both show AND hide,
        // and also for floating/undocked keyboards on iPad — more reliable than
        // using separate show/hide notifications.
        let token = NotificationCenter.default.addObserver(
            forName: UIResponder.keyboardWillChangeFrameNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            self?.handle(notification)
        }
        tokens.append(token)
    }

    private func handle(_ notification: Notification) {
        guard let info = notification.userInfo else { return }

        let endFrame = info[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect ?? .zero
        let duration = info[UIResponder.keyboardAnimationDurationUserInfoKey] as? TimeInterval ?? 0.25

        // Height = distance from screen bottom to keyboard top.
        // When keyboard is hidden, endFrame.minY == screenHeight → height == 0.
        let screenHeight = UIScreen.main.bounds.height
        height            = max(0, screenHeight - endFrame.minY)
        animationDuration = duration
    }
}
