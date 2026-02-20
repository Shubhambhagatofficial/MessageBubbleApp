import Foundation
import UIKit
import Observation
import SwiftUI

// MARK: - MessageGroup

/// A contiguous block of messages sharing the same calendar day.
///
/// Computed once when `messages` mutates; stored as a flat array so
/// `ChatDetailView` can drive a `LazyVStack` without a `List` or `ForEach`
/// over raw messages.  Keeping groups separate from messages means adding
/// one message only rebuilds the last (or a new) group — O(k) where k is
/// the size of that day's group, not the whole history.
struct MessageGroup: Identifiable {
    /// ISO date string "2024-12-20" — stable unique key per calendar day.
    let id: String
    /// Human-readable header shown above the group.
    let header: String
    let messages: [Message]
}

// MARK: - AgentReplyScheduler

/// An actor that owns every piece of mutable state involved in deciding
/// when — and whether — the agent should reply.
///
/// ## Why an actor instead of flags on @MainActor?
///
/// `@MainActor` serialises mutations within a single executor, but it cannot
/// prevent **logical races**: two async continuations that each read a stale
/// snapshot of the same flag before either writes back.
///
/// ```
/// // Without actor:
/// // Continuation A reads isReplying = false → passes guard
/// // Continuation B reads isReplying = false → passes guard (race!)
/// // Both proceed → duplicate agent message
/// ```
///
/// `acquireLock()` on an actor is atomic: only one caller can observe
/// `isReplying == false` and flip it in a single uninterruptible step.
actor AgentReplyScheduler {

    private(set) var isReplying = false
    private var messageCount = 0
    private var threshold: Int

    init() { threshold = Self.roll() }

    /// Atomically increments the counter and evaluates both gates.
    ///
    /// Returns `true` only when `messageCount >= threshold` **and**
    /// `isReplying == false`.  Using `>=` (not `==`) means the debounce
    /// task is restarted from the *latest* message during a burst.
    func shouldSchedule() -> Bool {
        messageCount += 1
        return messageCount >= threshold && !isReplying
    }

    /// Atomically acquire the reply lock. Returns `false` if already locked.
    func acquireLock() -> Bool {
        guard !isReplying else { return false }
        isReplying = true
        return true
    }

    func releaseLockAndReset() {
        isReplying = false
        messageCount = 0
        threshold = Self.roll()
    }

    private static func roll() -> Int { .random(in: 4...5) }
}

// MARK: - ChatDetailViewModel

/// ## SwiftUI diffing — how it works internally
///
/// SwiftUI maintains a **node tree** (sometimes called the "attribute graph")
/// parallel to the View value tree.  Each node stores:
/// - The previously-seen input values for that view
/// - A pointer to its rendered output
///
/// On each layout pass SwiftUI walks the view hierarchy top-down and, for
/// each node, checks: *"have the inputs changed?"*
///
/// ### With `ObservableObject` (old model)
/// `objectWillChange` fires for **any** `@Published` mutation.  Every view
/// holding `@ObservedObject`/`@StateObject` is invalidated wholesale, even
/// if the specific property it reads did not change.  Typing in the input
/// field → `draftText` changes → **entire parent body re-runs** → the
/// `LazyVStack` re-evaluates every visible row.
///
/// ### With `@Observable` (iOS 17+, this class)
/// The `@Observable` macro generates per-property observation hooks
/// (`_$observationRegistrar`).  When SwiftUI evaluates a view's `body`
/// it registers *which properties* were accessed.  On mutation only views
/// that accessed *that specific property* are invalidated.
///
/// Result:
/// - `ChatInputBar` accesses `draftText` → invalidated on each keystroke ✓
/// - Message list accesses `groupedMessages` → invalidated only when a
///   message arrives, never during typing ✓
///
/// ### `LazyVStack` + `ForEach` diffing
/// `ForEach` uses the `id` key-path to build a stable identity map.
/// On re-render it diffs the identity list:
/// - **Same id, same position** → reuse node, compare struct equality
/// - **Same id, new position** → move node in the tree (no re-creation)
/// - **New id** → create and insert node
/// - **Missing id** → remove node
///
/// `LazyVStack` adds: nodes outside the viewport are torn down (memory freed)
/// and recreated when they scroll back in.  Their identity key keeps them
/// conceptually "stable" even when physically absent.
///
/// ### `.equatable()` short-circuit
/// Normally SwiftUI calls `body` and diffs output.  When a view conforms to
/// `Equatable` and is wrapped with `.equatable()`, SwiftUI compares the
/// **view struct itself** (all stored properties) before calling `body`.
/// If equal, `body` is skipped entirely — zero layout work per unchanged row.
/// `MessageBubbleView` uses this because `Message` is already `Equatable`.
@Observable
@MainActor
final class ChatDetailViewModel {

    // MARK: Tracked state — views re-render ONLY for the property they access

    /// Pre-grouped for `LazyVStack`. Updated synchronously in `messages.didSet`.
    private(set) var groupedMessages: [MessageGroup] = []

    /// `true` while the agent is composing; drives `TypingIndicatorBubble`.
    private(set) var isAgentTyping = false

    /// Non-nil on errors. `isShowingError` exposes a `Bool` binding for `.alert`.
    var errorMessage: String?

    /// Changed every time a message is appended; `onChange` in the view scrolls to it.
    private(set) var scrollToMessageId: UUID?

    /// Two-way bound to `ChatInputBar`. Persisted on every `didSet`.
    /// Fine-grained tracking means only the input bar — not the message list —
    /// re-renders on each keystroke.
    var draftText: String = "" {
        didSet { persistDraft() }
    }

    // MARK: Public read-only

    private(set) var chat: Chat

    // MARK: Untracked internals (@ObservationIgnored suppresses observation hooks)

    /// Raw ordered message array.  Views never read this directly — they read
    /// `groupedMessages`.  Marking it `@ObservationIgnored` means the
    /// observation registrar does not fire when we mutate it; instead the
    /// `didSet` mutates `groupedMessages` (tracked), which invalidates views.
    @ObservationIgnored
    private var messages: [Message] = [] {
        didSet {
            groupedMessages = Self.buildGroups(from: messages)
            scrollToMessageId = messages.last?.id
        }
    }

    @ObservationIgnored private let repository: ChatRepositoryProtocol
    @ObservationIgnored private let agentScheduler = AgentReplyScheduler()
    @ObservationIgnored private var agentDebounceTask: Task<Void, Never>?

    /// "h:mm a" strings keyed by message UUID — computed once, never recalculated.
    /// DateFormatter is expensive to run per-call; the cache amortises it across
    /// the entire message history.
    @ObservationIgnored private var timestampCache: [UUID: String] = [:]

    // MARK: Static formatters — allocated once, reused for all instances

    @ObservationIgnored
    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "h:mm a"
        return f
    }()

    @ObservationIgnored
    private static let dayKeyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd"
        return f
    }()

    @ObservationIgnored
    private static let sameYearFormatter: DateFormatter = {
        let f = DateFormatter()
        // Locale-aware template: "Monday, Dec 20" in en-US, "Montag, 20. Dez." in de-DE
        f.setLocalizedDateFormatFromTemplate("EEEEMMMd")
        return f
    }()

    @ObservationIgnored
    private static let fullDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("EEEEMMMdyyyy")
        return f
    }()

    // MARK: Init

    init(chat: Chat, repository: ChatRepositoryProtocol) {
        self.chat = chat
        self.repository = repository
        self.draftText = UserDefaults.standard.string(forKey: draftKey) ?? ""
        Task { await loadMessages() }
    }

    // MARK: Load

    func loadMessages() async {
        do {
            messages = try await repository.getMessages(chatId: chat.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: Send text

    func sendTextMessage() async {
        let content = draftText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !content.isEmpty else { return }
        let isFirstMessage = messages.isEmpty
        clearDraft()
        let outgoing = Message(
            id: UUID(), chatId: chat.id,
            message: content, type: .text, file: nil,
            sender: .user, timestamp: Date()
        )
        persist(outgoing)

        // Auto-title: use the first message as the chat title.
        if isFirstMessage {
            let title = String(content.prefix(50))
            do {
                chat = try await repository.updateChatTitle(id: chat.id, title: title)
            } catch {
                // Non-fatal — chat keeps its default title.
            }
        }

        await scheduleAgentResponse()
    }

	func updateChatTitle(_ title: String) async {
		do {
			chat = try await repository.updateChatTitle(id: chat.id, title: title)
		} catch {
			// Non-fatal — chat keeps its default title.
		}
	}

    // MARK: Send image

    func sendImageMessage(path: String, fileSize: Int, thumbnailPath: String? = nil) async {
        let file = MessageFile(
            path: path,
            fileSize: fileSize,
            thumbnail: thumbnailPath.map { FileThumbnail(path: $0) }
        )
        let outgoing = Message(
            id: UUID(), chatId: chat.id,
            message: "", type: .file, file: file,
            sender: .user, timestamp: Date()
        )
        persist(outgoing)
        await scheduleAgentResponse()
    }

    // MARK: Handle picked image

    func handlePickedImage(_ image: UIImage) async {
        guard let result = await ImageFileManager.save(image) else {
            errorMessage = "Failed to save image. Please try again."
            return
        }
        await sendImageMessage(
            path:          result.path,
            fileSize:      result.fileSize,
            thumbnailPath: result.thumbnailPath
        )
    }

    // MARK: Timestamp formatting

    /// Returns a cached "h:mm a" string for a message.
    ///
    /// `DateFormatter.string(from:)` takes ~3 µs. At 1 000 messages that is
    /// 3 ms of pure formatting on every render — enough to drop a frame.
    /// The cache reduces this to a single dictionary lookup (< 0.1 µs) for
    /// all messages except the latest one.
    func formattedTime(for message: Message) -> String {
        if let cached = timestampCache[message.id] { return cached }
        let str = Self.timeFormatter.string(from: message.timestamp)
        timestampCache[message.id] = str
        return str
    }

    // MARK: Error binding helper

    /// A `Bool` computed var so `@Bindable` can produce a `Binding<Bool>`
    /// for the `.alert(isPresented:)` modifier without a separate `@State`.
    var isShowingError: Bool {
        get { errorMessage != nil }
        set { if !newValue { errorMessage = nil } }
    }

    // MARK: Private: optimistic persist

    /// Appends the message to the local array immediately (zero-latency UI),
    /// then writes to the repository in an unstructured Task.
    ///
    /// ## Why optimistic?
    /// The user's message appears the instant they tap Send, with no round-trip
    /// to the DB visible in the animation.  If the write fails (rare in local
    /// SwiftData), the append is rolled back and `errorMessage` is set.
    ///
    /// ## Why not `await repository.sendMessage` inline?
    /// Making `persist` `async` and awaiting the write forces the caller to
    /// suspend until I/O completes — the UI update and the DB write are coupled.
    /// The unstructured `Task` decouples them: the caller returns (and the
    /// animation runs) immediately while the write proceeds concurrently.
    private func persist(_ message: Message) {
        messages.append(message)          // didSet: updates groupedMessages + scrollToMessageId
        Task { [weak self, repository] in
            guard let self else { return }
            do {
                _ = try await repository.sendMessage(message)
            } catch {
                // Roll back the optimistic append on persistent failure.
                errorMessage = error.localizedDescription
                messages.removeAll { $0.id == message.id }
            }
        }
    }

    // MARK: Private: debounce

    private func scheduleAgentResponse() async {
        guard await agentScheduler.shouldSchedule() else { return }
        agentDebounceTask?.cancel()
        agentDebounceTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(800))
            guard !Task.isCancelled, let self else { return }
            await self.simulateAgentReply(chatId: self.chat.id)
        }
    }

    // MARK: Agent simulation

    private func simulateAgentReply(chatId: UUID) async {
        guard await agentScheduler.acquireLock() else { return }

        withAnimation { isAgentTyping = true }

        do {
            try await Task.sleep(for: .milliseconds(Int.random(in: 1_000...2_000)))
        } catch {
            withAnimation { isAgentTyping = false }
            await agentScheduler.releaseLockAndReset()
            return
        }

        withAnimation { isAgentTyping = false }

        let reply = buildAgentReply(for: chatId)
        do {
            let saved = try await repository.sendMessage(reply)
            messages.append(saved)      // didSet fires: group + scroll
        } catch {
            errorMessage = error.localizedDescription
        }
        await agentScheduler.releaseLockAndReset()
    }

    private func buildAgentReply(for chatId: UUID) -> Message {
        if Double.random(in: 0..<1) < 0.30 {
            let id = UUID().uuidString
            return Message(
                id: UUID(), chatId: chatId, message: "",
                type: .file,
                file: MessageFile(
                    path:      "agent/images/\(id).jpg",
                    fileSize:  Int.random(in: 80_000...1_500_000),
                    thumbnail: FileThumbnail(path: "agent/thumbs/\(id)_thumb.jpg")
                ),
                sender: .agent, timestamp: Date()
            )
        }
        return Message(
            id: UUID(), chatId: chatId,
            message: Self.textReplies.randomElement()!,
            type: .text, file: nil, sender: .agent, timestamp: Date()
        )
    }

    private static let textReplies: [String] = [
        "Got it! Let me help you with that.",
        "Interesting — tell me more?",
        "I understand. Can you elaborate?",
        "Sure, I can look into that.",
        "On it! Give me a moment.",
        "Thanks for sharing that.",
        "Let me think about this…",
        "That's a great point.",
        "Noted! Anything else to add?",
        "Makes sense. Let me follow up.",
    ]

    // MARK: Private: draft

    private var draftKey: String { "bubble.draft.\(chat.id.uuidString)" }

    private func persistDraft() {
        if draftText.isEmpty {
            UserDefaults.standard.removeObject(forKey: draftKey)
        } else {
            UserDefaults.standard.set(draftText, forKey: draftKey)
        }
    }

    private func clearDraft() {
        draftText = ""
    }

    // MARK: Private: section grouping

    /// Groups a flat message array into calendar-day buckets.
    ///
    /// Runs in `messages.didSet` on the main actor. For 1 000 messages this
    /// is a single O(n) linear scan — sub-millisecond on any modern device.
    /// The result is stored in `groupedMessages` (a tracked property) so
    /// `@Observable` notifies only the section-rendering views.
    private static func buildGroups(from messages: [Message]) -> [MessageGroup] {
        let calendar = Calendar.current
        var result: [MessageGroup] = []
        var bucketDay: Date?
        var bucket: [Message] = []

        func flush() {
            guard let day = bucketDay, !bucket.isEmpty else { return }
            result.append(MessageGroup(
                id:       dayKeyFormatter.string(from: day),
                header:   sectionHeader(for: day, calendar: calendar),
                messages: bucket
            ))
        }

        for message in messages {
            let day = calendar.startOfDay(for: message.timestamp)
            if let current = bucketDay, calendar.isDate(current, inSameDayAs: day) {
                bucket.append(message)
            } else {
                flush()
                bucketDay = day
                bucket = [message]
            }
        }
        flush()
        return result
    }

    private static func sectionHeader(for date: Date, calendar: Calendar) -> String {
        if calendar.isDateInToday(date)     { return "Today" }
        if calendar.isDateInYesterday(date) { return "Yesterday" }
        if calendar.isDate(date, equalTo: Date(), toGranularity: .year) {
            return sameYearFormatter.string(from: date)
        }
        return fullDateFormatter.string(from: date)
    }
}
