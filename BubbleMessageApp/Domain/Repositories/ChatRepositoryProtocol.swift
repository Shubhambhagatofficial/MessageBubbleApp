import Foundation

protocol ChatRepositoryProtocol {
    /// Returns all chats sorted by `updatedAt` descending.
    func getAllChats() async throws -> [Chat]

    /// Creates and persists a new chat with the given title.
    func createChat(title: String) async throws -> Chat

    /// Deletes a chat and all its messages via cascade.
    func deleteChat(id: UUID) async throws

    /// Returns messages for a chat sorted by `timestamp` ascending.
    func getMessages(chatId: UUID) async throws -> [Message]

    /// Persists a message and updates the parent chat's metadata atomically.
    /// Returns the saved domain model reflecting the final persisted state.
    func sendMessage(_ message: Message) async throws -> Message

    /// Updates a chat's title and bumps `updatedAt`.
    func updateChatTitle(id: UUID, title: String) async throws -> Chat
}
