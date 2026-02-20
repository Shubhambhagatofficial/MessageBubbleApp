import Foundation
import SwiftData

@Model
final class MessageModel {
    @Attribute(.unique) var id: UUID
    var chatId: UUID
    var message: String
    /// Raw value of `MessageType` ("text" | "file").
    var type: String
    var sender: String
    var timestamp: Date

    // Flattened file fields — avoids a nested @Model for a simple value type.
    var filePath: String?
    var fileSize: Int?
    var thumbnailPath: String?

    var chat: ChatModel?

    init(
        id: UUID = UUID(),
        chatId: UUID,
        message: String,
        type: String,
        sender: String,
        timestamp: Date = Date(),
        filePath: String? = nil,
        fileSize: Int? = nil,
        thumbnailPath: String? = nil
    ) {
        self.id = id
        self.chatId = chatId
        self.message = message
        self.type = type
        self.sender = sender
        self.timestamp = timestamp
        self.filePath = filePath
        self.fileSize = fileSize
        self.thumbnailPath = thumbnailPath
    }
}
