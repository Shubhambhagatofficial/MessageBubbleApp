import Foundation
import Combine

@MainActor
final class ChatListViewModel: ObservableObject {

    // MARK: Published state

    /// Sorted by `lastMessageTimestamp` descending (most recently active first).
    /// Starts empty; filled immediately on init — no loading spinner needed.
    @Published private(set) var chats: [Chat] = []

    /// Non-nil when any async operation fails. Bind to an alert in the view.
    @Published private(set) var errorMessage: String?

    // MARK: Dependencies

    private let repository: ChatRepositoryProtocol

    // MARK: Init

    init(repository: ChatRepositoryProtocol) {
        self.repository = repository
        // Fire-and-forget on init; local DB reads are fast enough to feel instant.
        Task { await loadChats() }
    }

    // MARK: Load

    /// Re-fetches and re-sorts the full chat list.
    /// Call this on `onAppear` or after navigating back from a chat thread
    /// to pick up any messages added while the list was off-screen.
    func loadChats() async {
        do {
            chats = try await repository.getAllChats()
                .sorted(by: sortPredicate)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: Create

    /// Creates a new chat and inserts it at the top. Returns the chat on success.
    @discardableResult
    func createChat(title: String) async -> Chat? {
        let trimmed = title.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }

        do {
            let chat = try await repository.createChat(title: trimmed)
            chats.insert(chat, at: 0)
            return chat
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    // MARK: Delete

    func deleteChat(id: UUID) async {
        do {
            try await repository.deleteChat(id: id)
            // Optimistic removal — skip re-fetching the whole list.
            chats.removeAll { $0.id == id }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: Swipe-to-delete helper (IndexSet → UUID)

    func deleteChats(at offsets: IndexSet) async {
        for index in offsets {
            await deleteChat(id: chats[index].id)
        }
    }

    // MARK: Timestamp formatting

    func formattedTimestamp(for chat: Chat) -> String {
        // Fall back to updatedAt so new chats (no messages yet) still show a time.
        let date = chat.lastMessageTimestamp ?? chat.updatedAt
        return RelativeTimestampFormatter.format(date)
    }

    // MARK: Private helpers

    private var sortPredicate: (Chat, Chat) -> Bool {
        { ($0.lastMessageTimestamp ?? $0.updatedAt) > ($1.lastMessageTimestamp ?? $1.updatedAt) }
    }
}
