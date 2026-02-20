import SwiftUI

/// Sticky input bar at the bottom of the chat screen.
///
/// ## Integration (no layout jumps)
///
/// Attach via `.safeAreaInset` on the scroll view, NOT inside a `VStack`:
///
/// ```swift
/// ScrollView {
///     messageList
/// }
/// .ignoresSafeArea(.keyboard)          // ← prevents double adjustment
/// .safeAreaInset(edge: .bottom) {
///     ChatInputBar(
///         text:         $viewModel.draftText,
///         onSend:       { await viewModel.sendTextMessage() },
///         onImagePicked: { image in Task { await viewModel.handlePickedImage(image) } }
///     )
/// }
/// ```
///
/// SwiftUI moves the bar in sync with the keyboard animation automatically.
/// No `KeyboardObserver`, no offset tracking, no `withAnimation` needed.
///
/// ## Draft persistence
/// `text` is bound to `viewModel.draftText`, which persists to `UserDefaults`
/// on every `didSet`. No additional persistence logic is needed here.
///
/// ## Fast typing optimisation
/// - `TextField(axis: .vertical)` is lighter than `TextEditor` — it shares
///   the `UITextField` render path and avoids `UITextView`'s extra layout pass.
/// - `canSend` is a `private var`, computed once per render, not `onChange`.
/// - No `GeometryReader` or `onReceive` — zero reactive overhead while typing.
struct ChatInputBar: View {

    // MARK: Interface

    @Binding var text: String
    let onSend: () async -> Void
    /// Receives a `UIImage` once the user picks from gallery or captures via camera.
    /// Wrap in `Task { await ... }` at the call site if async processing is needed.
    let onImagePicked: (UIImage) -> Void

    // MARK: Private state

    @FocusState private var isTextFieldFocused: Bool

    private var canSend: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // MARK: Body

    var body: some View {
        HStack(alignment: .bottom, spacing: 4) {
            AttachmentSourceMenu(onImagePicked: onImagePicked)

            inputField

            sendButton
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        // `.regularMaterial` blurs the message list behind the bar as the user
        // scrolls — no opaque background needed, and no hard-coded colour.
        .background(.regularMaterial)
        .overlay(alignment: .top) {
            // Hairline separator; drawn as an overlay so it never contributes
            // to the layout height and can't cause a sizing loop.
            Divider()
        }
    }

    // MARK: Sub-views

    private var inputField: some View {
        TextField("Message", text: $text, axis: .vertical)
            // 1 line min → grows up to 4 lines, then scrolls internally.
            // `.lineLimit` tells SwiftUI the intrinsic height range without
            // requiring a GeometryReader or manual height tracking.
            .lineLimit(1...4)
            .focused($isTextFieldFocused)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(AppTheme.InputBar.fieldBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(isTextFieldFocused ? AppTheme.InputBar.focusBorder : .clear, lineWidth: 1.5)
            )
            .animation(.easeInOut(duration: 0.2), value: isTextFieldFocused)
            .submitLabel(.send)
            // `onSubmit` fires when the user taps the Send key.
            // With `axis: .vertical`, a bare Return inserts a newline;
            // the Send label key fires `onSubmit` instead.
            .onSubmit {
                guard canSend else { return }
                Task { await onSend() }
            }
    }

    private var sendButton: some View {
        Button {
            Task { await onSend() }
        } label: {
            Image(systemName: "arrow.up.circle.fill")
                .font(.system(size: 32))
                .foregroundStyle(canSend ? AppTheme.InputBar.sendActive : AppTheme.InputBar.sendInactive)
                // Single `.animation` covers both colour and scale —
                // SwiftUI animates all animatable properties on the same value change.
                .scaleEffect(canSend ? 1.0 : 0.88)
                .animation(
                    .spring(response: 0.25, dampingFraction: 0.65),
                    value: canSend
                )
                .frame(width: 44, height: 44)           // minimum tap target
        }
        .disabled(!canSend)
        .accessibilityLabel(canSend ? "Send message" : "Send (disabled)")
    }
}
