import SwiftUI

/// The main chat thread screen.
///
/// ## Performance architecture for 1 000+ messages
///
/// ### Problem: state explosion during typing
/// With `ObservableObject`, every `@Published` mutation fires `objectWillChange`.
/// A parent holding `@StateObject var vm` re-renders its entire body — including
/// the message list — on **every keystroke** in the input field.
///
/// **Fix: `@Observable` + fine-grained tracking.**
/// `@Observable` tracks which stored property each view body *reads*.
/// - `ChatInputBar` reads `draftText` → invalidated on keystrokes ✓
/// - Message list reads `groupedMessages` → invalidated only on message append ✓
/// - No `GeometryReader`, no `onReceive`, zero reactive overhead while typing ✓
///
/// ### LazyVStack vs List vs VStack
/// | | `VStack` | `List` | `LazyVStack` |
/// |---|---|---|---|
/// | Renders all rows | ✓ (bad) | ✗ | ✗ |
/// | Defers offscreen rows | ✗ | ✓ | ✓ |
/// | Full scroll control | ✓ | limited | ✓ |
/// | Custom animations | easy | tricky | easy |
/// | Selection/swipe overhead | none | always present | none |
///
/// `LazyVStack` inside `ScrollView` is the right choice here: no forced row
/// chrome, works with `ScrollViewReader`, and supports `.id()` anchors for
/// precise scrolling.
///
/// ### Stable IDs
/// `Message.id` is a UUID assigned at creation — it never changes.
/// `ForEach` uses it to build an identity map.  Stable IDs let SwiftUI:
/// - Reuse existing view nodes instead of recreating them
/// - Animate insertions/removals without affecting siblings
/// - Skip `body` evaluation for rows whose struct value hasn't changed
///   (once combined with `.equatable()` on `MessageBubbleView`)
///
/// ### Background DB writes (optimistic append)
/// `persist()` in the ViewModel appends to `messages` synchronously (UI updates
/// instantly) then fires an unstructured `Task` for the repository write.
/// The UI is never blocked waiting for I/O.  If the write fails, the optimistic
/// row is removed and an error is shown.
///
/// ### Image caching
/// `ThumbnailGenerator` uses a 4-level lookup (memory → disk → caller path →
/// generate). `FileBubbleView` uses `.task(id: file.path)` which SwiftUI
/// cancels automatically when the cell scrolls off-screen, stopping background
/// work for hidden rows.
struct ChatDetailView: View {

    // MARK: ViewModel

    /// `@State` (not `@StateObject`) is correct for `@Observable` classes.
    /// SwiftUI stores the reference in the view's state and uses `@Observable`'s
    /// own tracking machinery to know when to invalidate descendants.
    @State private var viewModel: ChatDetailViewModel
	@State private var isEditingTitle = false
	@State private var tempTitle: String = ""

    // MARK: Init

    init(chat: Chat, repository: ChatRepositoryProtocol) {
        _viewModel = State(wrappedValue: ChatDetailViewModel(chat: chat, repository: repository))
    }

    // MARK: Body

    var body: some View {
        /// `@Bindable` creates `Binding<T>` accessors for `@Observable` properties.
        /// Declared inside `body` so it's reconstructed only when the view itself
        /// is recreated — not on every property change.
        @Bindable var vm = viewModel

        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(viewModel.groupedMessages) { group in
                        // Date section header
                        SectionHeaderView(text: group.header)

                        // Message rows
                        ForEach(group.messages) { message in
                            MessageBubbleView(
                                message:   message,
                                timestamp: viewModel.formattedTime(for: message)
                            )
                            // `.equatable()` tells SwiftUI to compare the view struct
                            // (all stored properties) before calling `body`.
                            // Since `Message` and `String` are both `Equatable`,
                            // unchanged rows cost zero layout work on re-renders.
                            .equatable()
                            .id(message.id)
                        }
                    }

                    // Typing indicator — appears below all messages
                    if viewModel.isAgentTyping {
                        TypingIndicatorBubble()
                            .id("typing-indicator")
                            .transition(.asymmetric(
                                insertion: .move(edge: .bottom).combined(with: .opacity),
                                removal:   .opacity
                            ))
                    }
                }
                .padding(.top, 8)
                // Extra bottom padding so the last bubble isn't flush with the input bar
                .padding(.bottom, 4)
            }
            // iOS 17+: scroll view initially shows the bottom of its content.
            // This replaces an explicit "scroll to last on load" workaround and
            // is the only way to reliably position a LazyVStack at the bottom
            // before its lower rows have been rendered.
            .background(AppTheme.ChatDetail.background)
            .defaultScrollAnchor(.bottom)
            // Scroll to newly-arrived messages (user send or agent reply).
            // `onChange` uses the two-parameter form (iOS 17+) to ignore
            // the initial nil → UUID transition on load, which `.defaultScrollAnchor`
            // already handles.
            .onChange(of: viewModel.scrollToMessageId) { _, id in
                guard let id else { return }
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                    proxy.scrollTo(id, anchor: .bottom)
                }
            }
            // Scroll to the typing indicator as soon as it appears so the user
            // sees that the agent is composing even if they sent many messages quickly.
            .onChange(of: viewModel.isAgentTyping) { _, isTyping in
                guard isTyping else { return }
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    proxy.scrollTo("typing-indicator", anchor: .bottom)
                }
            }
            // Keyboard handling: `.ignoresSafeArea(.keyboard)` prevents the scroll view
            // from shrinking when the keyboard appears. Without it, the scroll view frame
            // shrinks AND the safe area inset grows — the input bar jumps by 2× the
            // expected distance. The `.safeAreaInset` below handles the real adjustment.
            .ignoresSafeArea(.keyboard)
            .safeAreaInset(edge: .bottom) {
                ChatInputBar(
                    text:          $vm.draftText,
                    onSend:        { await viewModel.sendTextMessage() },
                    onImagePicked: { image in Task { await viewModel.handlePickedImage(image) } }
                )
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbarBackground(AppTheme.ChatDetail.toolbarTint, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
		.toolbar {
			ToolbarItem(placement: .principal) {
				Button {
					tempTitle = viewModel.chat.title
					isEditingTitle = true
				} label: {
					HStack(spacing: 4) {
						Text(viewModel.chat.title)
							.font(.headline)
                            .foregroundStyle(.white)
							.lineLimit(1)

						Image(systemName: "chevron.down")
							.font(.caption)
							.foregroundColor(.white.opacity(0.7))
					}
				}
			}
		}
		.alert("Edit Chat Title", isPresented: $isEditingTitle) {
			TextField("Chat Title", text: $tempTitle)

			Button("Cancel", role: .cancel) { }

			Button("Save") {
				Task {
					await viewModel.updateChatTitle(tempTitle)
				}
			}
		}
        .alert("Something went wrong", isPresented: $vm.isShowingError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }
}

// MARK: - SectionHeaderView

/// Date label centred between message groups.
///
/// A dedicated struct (not a `@ViewBuilder` function) lets SwiftUI build a
/// stable node for each header.  When new messages arrive in an existing group,
/// the header node is reused without re-rendering.
private struct SectionHeaderView: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption)
            .fontWeight(.medium)
            .foregroundStyle(AppTheme.ChatDetail.sectionPillText)
            .padding(.vertical, 5)
            .padding(.horizontal, 14)
            .background(
                Capsule()
                    .fill(AppTheme.ChatDetail.sectionPillBackground)
            )
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
    }
}
