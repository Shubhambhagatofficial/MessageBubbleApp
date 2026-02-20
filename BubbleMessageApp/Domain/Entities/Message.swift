import Foundation

// MARK: - Supporting types

enum MessageType: String, Codable, Equatable {
    case text
    case file
}

enum MessageSender: String, Codable, Equatable {
    case user
    case agent
}

struct FileThumbnail: Codable, Equatable {
    let path: String
}

struct MessageFile: Codable, Equatable {
    let path: String
    let fileSize: Int
    let thumbnail: FileThumbnail?
}

// MARK: - Message

/// Pure domain model for a single chat message.
/// JSON timestamps are milliseconds since epoch —
/// configure `JSONDecoder.dateDecodingStrategy = .millisecondsSince1970`.
struct Message: Identifiable, Codable, Equatable {
    let id: UUID
    let chatId: UUID
    var message: String
    var type: MessageType
    /// Non-nil only when `type == .file`.
    var file: MessageFile?
    var sender: MessageSender
    let timestamp: Date
}
