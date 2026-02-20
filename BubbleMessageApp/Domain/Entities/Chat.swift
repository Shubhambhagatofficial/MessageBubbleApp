import Foundation

/// Pure domain model for a chat conversation.
/// JSON timestamps are milliseconds since epoch —
/// configure `JSONDecoder.dateDecodingStrategy = .millisecondsSince1970`.
struct Chat: Identifiable, Codable, Equatable, Hashable {
    let id: UUID
    var title: String
    var lastMessage: String?
    var lastMessageTimestamp: Date?
    let createdAt: Date
    var updatedAt: Date
}
