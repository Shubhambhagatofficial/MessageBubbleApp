import SwiftUI

// MARK: - MessageBubbleView

/// A single chat bubble.
///
/// **Rendering contract for callers:**
/// - Pass `timestamp` as a pre-formatted `String`, never a raw `Date`.
///   Formatting inside `body` would run a `DateFormatter` on every layout pass.
/// - Keep this view value-typed: `Message` is `Equatable`, so SwiftUI skips
///   re-renders for unchanged rows automatically.
/// Equatable conformance is synthesised automatically because both stored
/// properties (`message: Message`, `timestamp: String`) are themselves
/// `Equatable`.  The `.equatable()` modifier in `ChatDetailView` uses this
/// to skip calling `body` entirely for rows whose inputs haven't changed —
/// the most impactful single optimisation for a 1 000+ message list.
struct MessageBubbleView: View, Equatable {

    let message: Message
    let timestamp: String           // pre-computed by ViewModel

    private var isUser: Bool { message.sender == .user }

    // MARK: Body

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            // The opposing Spacer naturally caps bubble width to ~72 % of the
            // available width without GeometryReader (which causes a full-pass
            // layout recalculation for every cell on every scroll event).
            if isUser { Spacer(minLength: 70) }

            VStack(alignment: isUser ? .trailing : .leading, spacing: 3) {
                bubbleContent
                    .background(bubbleBackground)
                    .clipShape(bubbleShape)

                Text(timestamp)
                    .font(.caption2)
                    .foregroundStyle(isUser ? AppTheme.Bubble.userTimestamp : AppTheme.Bubble.agentTimestamp)
                    .padding(isUser ? .trailing : .leading, 4)
            }
            // Transition applied here so the *column* (content + timestamp)
            // animates together as one unit.
            .transition(insertionTransition)

            if !isUser { Spacer(minLength: 70) }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 2)
    }

    // MARK: Bubble content

    /// `@ViewBuilder` + exhaustive `switch` lets the compiler collapse branches
    /// into a single conditional type, avoiding `AnyView` boxing overhead.
    @ViewBuilder
    private var bubbleContent: some View {
        switch message.type {
        case .text:
            Text(message.message)
                .font(.body)
                .foregroundStyle(isUser ? AppTheme.Bubble.userText : AppTheme.Bubble.agentText)
                // `fixedSize` lets text shrink to its natural width while still
                // allowing multi-line wrapping — no expensive measurement loop.
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)

        case .file:
            FileBubbleView(message: message, isUser: isUser)
        }
    }

    // MARK: Derived properties (read once per render, not per layout sub-pass)

    @ViewBuilder
    private var bubbleBackground: some View {
        if isUser {
            AppTheme.Bubble.userGradient
        } else {
            AppTheme.Bubble.agentBackground
        }
    }

    /// Smaller radius on the "tail" corner mimics the iMessage tail shape
    /// without a custom `Shape` path (cheaper hit-testing + anti-aliasing).
    private var bubbleShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius:     isUser ? 18 : 6,
            bottomLeadingRadius:  18,
            bottomTrailingRadius: isUser ? 6  : 18,
            topTrailingRadius:    18
        )
    }

    private var insertionTransition: AnyTransition {
        let anchor: UnitPoint = isUser ? .bottomTrailing : .bottomLeading
        return .asymmetric(
            insertion: .scale(scale: 0.82, anchor: anchor).combined(with: .opacity),
            removal:   .opacity
        )
    }
}

// MARK: - TypingIndicatorBubble

/// Three bouncing dots shown while the agent is composing a reply.
/// Lives alongside `MessageBubbleView` so the chat screen imports one file.
struct TypingIndicatorBubble: View {

    @State private var phase = false

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            HStack(spacing: 5) {
                ForEach(0..<3, id: \.self) { i in
                    Circle()
                        .fill(AppTheme.Bubble.typingDot)
                        .frame(width: 8, height: 8)
                        .scaleEffect(phase ? 1.0 : 0.4)
                        .animation(
                            .easeInOut(duration: 0.45)
                                .repeatForever(autoreverses: true)
                                .delay(Double(i) * 0.15),
                            value: phase
                        )
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(AppTheme.Bubble.typingBackground)
            .clipShape(
                UnevenRoundedRectangle(
                    topLeadingRadius:     6,
                    bottomLeadingRadius:  18,
                    bottomTrailingRadius: 18,
                    topTrailingRadius:    18
                )
            )

            Spacer()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 2)
        .transition(.asymmetric(
            insertion: .scale(scale: 0.8, anchor: .bottomLeading).combined(with: .opacity),
            removal:   .opacity
        ))
        .onAppear { phase = true }
    }
}
