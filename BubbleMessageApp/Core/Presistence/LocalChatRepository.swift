import Foundation
import SwiftData

/// Concrete SwiftData-backed implementation of `ChatRepositoryProtocol`.
/// All operations run on the `ModelContext` passed at init — callers are
/// responsible for ensuring that context is used on the correct actor
/// (typically `@MainActor` via `container.mainContext`).
@MainActor
final class LocalChatRepository: ChatRepositoryProtocol {

    private let context: ModelContext

    init(context: ModelContext) {
        self.context = context
    }

    // MARK: - getAllChats

    func getAllChats() async throws -> [Chat] {
        let descriptor = FetchDescriptor<ChatModel>(
            sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]
        )
        let models = try context.fetch(descriptor)
        return models.map(\.domainChat)
    }

    // MARK: - createChat

    func createChat(title: String) async throws -> Chat {
        let model = ChatModel(title: title)
        context.insert(model)
        try context.save()
        return model.domainChat
    }

    // MARK: - deleteChat

    func deleteChat(id: UUID) async throws {
        let descriptor = FetchDescriptor<ChatModel>(
            predicate: #Predicate { $0.id == id }
        )
        guard let model = try context.fetch(descriptor).first else { return }
        context.delete(model)
        try context.save()
    }

    // MARK: - getMessages

    func getMessages(chatId: UUID) async throws -> [Message] {
        let descriptor = FetchDescriptor<MessageModel>(
            predicate: #Predicate { $0.chatId == chatId },
            sortBy: [SortDescriptor(\.timestamp)]
        )
        let models = try context.fetch(descriptor)
        return models.map(\.domainMessage)
    }

    // MARK: - sendMessage

    func sendMessage(_ message: Message) async throws -> Message {
        // Persist the message
        let msgModel = MessageModel(
            id:            message.id,
            chatId:        message.chatId,
            message:       message.message,
            type:          message.type.rawValue,
            sender:        message.sender.rawValue,
            timestamp:     message.timestamp,
            filePath:      message.file?.path,
            fileSize:      message.file?.fileSize,
            thumbnailPath: message.file?.thumbnail?.path
        )

        // Link to parent chat
        let chatId = message.chatId
        let chatDescriptor = FetchDescriptor<ChatModel>(
            predicate: #Predicate { $0.id == chatId }
        )
        if let chatModel = try context.fetch(chatDescriptor).first {
            msgModel.chat = chatModel

            // Update chat metadata
            let preview: String? = message.type == .text ? message.message : "Sent a file"
            chatModel.lastMessage = preview
            chatModel.lastMessageTimestamp = message.timestamp
            chatModel.updatedAt = message.timestamp
        }

        context.insert(msgModel)
        try context.save()
        return msgModel.domainMessage
    }

    // MARK: - updateChatTitle

    func updateChatTitle(id: UUID, title: String) async throws -> Chat {
        let descriptor = FetchDescriptor<ChatModel>(
            predicate: #Predicate { $0.id == id }
        )
        guard let model = try context.fetch(descriptor).first else {
            throw RepositoryError.notFound
        }
        model.title = title
        model.updatedAt = Date()
        try context.save()
        return model.domainChat
    }
}

// MARK: - RepositoryError

enum RepositoryError: LocalizedError {
    case notFound
    var errorDescription: String? {
        switch self {
        case .notFound: return "The requested record was not found."
        }
    }
}

// MARK: - Model → Domain mapping

private extension ChatModel {
    var domainChat: Chat {
        Chat(
            id:                   id,
            title:                title,
            lastMessage:          lastMessage,
            lastMessageTimestamp: lastMessageTimestamp,
            createdAt:            createdAt,
            updatedAt:            updatedAt
        )
    }
}

private extension MessageModel {
    var domainMessage: Message {
        let file: MessageFile? = filePath.map { path in
            MessageFile(
                path:      path,
                fileSize:  fileSize ?? 0,
                thumbnail: thumbnailPath.map { FileThumbnail(path: $0) }
            )
        }
        return Message(
            id:        id,
            chatId:    chatId,
            message:   message,
            type:      MessageType(rawValue: type) ?? .text,
            file:      file,
            sender:    MessageSender(rawValue: sender) ?? .user,
            timestamp: timestamp
        )
    }
}
