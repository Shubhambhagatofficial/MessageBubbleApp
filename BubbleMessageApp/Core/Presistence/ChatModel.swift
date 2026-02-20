import Foundation
import SwiftData

@Model
final class ChatModel {
    @Attribute(.unique) var id: UUID
    var title: String
    var lastMessage: String?
    var lastMessageTimestamp: Date?
    var createdAt: Date
    var updatedAt: Date

    @Relationship(deleteRule: .cascade, inverse: \MessageModel.chat)
    var messages: [MessageModel] = []

    init(
        id: UUID = UUID(),
        title: String,
        lastMessage: String? = nil,
        lastMessageTimestamp: Date? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.lastMessage = lastMessage
        self.lastMessageTimestamp = lastMessageTimestamp
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}
