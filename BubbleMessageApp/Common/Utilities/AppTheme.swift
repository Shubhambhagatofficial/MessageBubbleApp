import SwiftUI

/// Centralised color and style definitions for the app.
///
/// Two distinct palettes:
/// - **Chat List** — warm indigo tones for the inbox/conversation list
/// - **Chat Detail** — teal/cyan tones for the active conversation thread
///
/// All colors adapt to light/dark mode via `Color(.init(light:dark:))`.
enum AppTheme {

    // MARK: - Brand

    /// Primary brand color used for accent, FAB, send button, links.
    static let accent = Color("AccentColor")

    // MARK: - Chat List palette

    enum ChatList {
        /// Nav bar / large title tint.
        static let navTint = Color.indigo

        /// Row leading icon circle background.
        static let avatarBackground = Color.indigo.opacity(0.12)
        static let avatarForeground = Color.indigo

        /// Subtle row background on press / highlight.
        static let rowHighlight = Color.indigo.opacity(0.06)

        /// FAB gradient.
        static let fabGradient = LinearGradient(
            colors: [Color.indigo, Color.indigo.opacity(0.8)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )

        /// Empty state icon color.
        static let emptyIcon = Color.indigo.opacity(0.3)
        static let emptyText = Color.secondary
    }

    // MARK: - Chat Detail palette

    enum ChatDetail {
        /// Scroll view background — very subtle warm tint.
        static let background = Color(.init(
            light: UIColor.systemGroupedBackground,
            dark:  UIColor.systemBackground
        ))

        /// Section date header pill.
        static let sectionPillBackground = Color(.init(
            light: UIColor.systemGray5,
            dark:  UIColor.systemGray5
        ))
        static let sectionPillText = Color.secondary

        /// Toolbar title tint.
        static let toolbarTint = Color.teal
    }

    // MARK: - Bubbles

    enum Bubble {
        /// User bubble — gradient from teal to cyan.
        static let userGradient = LinearGradient(
            colors: [Color.teal, Color.cyan.opacity(0.85)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        static let userText = Color.white
        static let userTimestamp = Color.teal.opacity(0.5)

        /// Agent bubble — subtle surface.
        static let agentBackground = Color(.init(
            light: UIColor.systemGray6,
            dark:  UIColor.secondarySystemBackground
        ))
        static let agentText = Color.primary
        static let agentTimestamp = Color.secondary

        /// Typing indicator dot color.
        static let typingDot = Color(.systemGray3)
        static let typingBackground = Color(.init(
            light: UIColor.systemGray6,
            dark:  UIColor.secondarySystemBackground
        ))
    }

    // MARK: - Input Bar

    enum InputBar {
        static let fieldBackground = Color(.init(
            light: UIColor.systemGray6,
            dark:  UIColor.tertiarySystemBackground
        ))
        static let focusBorder = Color.teal
        static let attachmentIcon = Color.teal
        static let sendActive = Color.teal
        static let sendInactive = Color(.systemGray4)
        static let barMaterial = Material.regularMaterial
    }
}

// MARK: - UIColor convenience

private extension UIColor {
    /// Creates a dynamic color that resolves differently for light and dark mode.
    convenience init(light: UIColor, dark: UIColor) {
        self.init { traitCollection in
            traitCollection.userInterfaceStyle == .dark ? dark : light
        }
    }
}
