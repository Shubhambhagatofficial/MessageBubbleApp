import Foundation
import SwiftData

/// Owns the `ModelContainer` for the app's SwiftData schema.
/// Inject `.mainContext` into repositories; pass `inMemory: true` for tests/previews.
final class SwiftDataStack {

    let container: ModelContainer

    /// - Parameter inMemory: When `true` the store is never written to disk.
    ///   Use this for SwiftUI previews and unit tests.
    init(inMemory: Bool = false) {
        let schema = Schema([ChatModel.self, MessageModel.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory)
        do {
            container = try ModelContainer(for: schema, configurations: [config])
        } catch {
            fatalError("Failed to create SwiftData ModelContainer: \(error)")
        }
    }

    // MARK: - Seed data

    private static let seedKey = "bubble.didSeedInitialData"

    /// Inserts seed chats and messages on first launch only.
    @MainActor
    func seedIfNeeded() {
        guard !UserDefaults.standard.bool(forKey: Self.seedKey) else { return }

        let context = container.mainContext

        // Helper: milliseconds since epoch → Date
        func date(_ ms: Int) -> Date { Date(timeIntervalSince1970: Double(ms) / 1000.0) }

        // ── Chat 1: Mumbai Flight Booking ──────────────────────

        let chatId1 = UUID()
        let chat1 = ChatModel(
            id: chatId1,
            title: "Mumbai Flight Booking",
            lastMessage: "The second option looks perfect! How do I proceed?",
            lastMessageTimestamp: date(1703520480000),
            createdAt: date(1703520000000),
            updatedAt: date(1703520480000)
        )
        context.insert(chat1)

        let chat1Messages: [(UUID, String, String, String, Int, String?, Int?, String?)] = [
            (UUID(), chatId1.uuidString, "Hi! I need help booking a flight to Mumbai.",
             "text", 1703520000000, nil, nil, nil),
            (UUID(), chatId1.uuidString, "Hello! I'd be happy to help you book a flight to Mumbai. When are you planning to travel?",
             "text", 1703520030000, nil, nil, nil),
            (UUID(), chatId1.uuidString, "Next Friday, December 29th.",
             "text", 1703520090000, nil, nil, nil),
            (UUID(), chatId1.uuidString, "Great! And when would you like to return?",
             "text", 1703520120000, nil, nil, nil),
            (UUID(), chatId1.uuidString, "January 5th. Also, I prefer morning flights.",
             "text", 1703520180000, nil, nil, nil),
            (UUID(), chatId1.uuidString, "Perfect! Let me search for morning flights from your location to Mumbai. Could you also share your departure city?",
             "text", 1703520210000, nil, nil, nil),
            (UUID(), chatId1.uuidString, "",
             "file", 1703520300000,
             "https://images.unsplash.com/photo-1436491865332-7a61a109cc05?w=400", 245680,
             "https://images.unsplash.com/photo-1436491865332-7a61a109cc05?w=100"),
            (UUID(), chatId1.uuidString, "Thanks for sharing! I can see you prefer IndiGo. Let me find the best options for you.",
             "text", 1703520330000, nil, nil, nil),
            (UUID(), chatId1.uuidString, "Flight options comparison",
             "file", 1703520420000,
             "https://images.unsplash.com/photo-1464037866556-6812c9d1c72e?w=400", 189420,
             "https://images.unsplash.com/photo-1464037866556-6812c9d1c72e?w=100"),
            (UUID(), chatId1.uuidString, "The second option looks perfect! How do I proceed?",
             "text", 1703520480000, nil, nil, nil),
        ]

        let senders1: [String] = ["user", "agent", "user", "agent", "user", "agent", "user", "agent", "agent", "user"]

        for (i, m) in chat1Messages.enumerated() {
            let msg = MessageModel(
                id: m.0, chatId: chatId1, message: m.2,
                type: m.3, sender: senders1[i],
                timestamp: date(m.4),
                filePath: m.5, fileSize: m.6, thumbnailPath: m.7
            )
            msg.chat = chat1
            context.insert(msg)
        }

        // ── Chat 2: Hotel Reservation Help ─────────────────────

        let chatId2 = UUID()
        let chat2 = ChatModel(
            id: chatId2,
            title: "Hotel Reservation Help",
            lastMessage: "I've found 5 hotels in that area. Here's a comparison.",
            lastMessageTimestamp: date(1703450000000),
            createdAt: date(1703440000000),
            updatedAt: date(1703450000000)
        )
        context.insert(chat2)

        let chat2Seeds: [(String, String, String, Int)] = [
            ("Hi, I need help finding a hotel in Goa for New Year's.", "text", "user", 1703440000000),
            ("I'd love to help! How many nights are you looking at?", "text", "agent", 1703440060000),
            ("3 nights — Dec 30 to Jan 2.", "text", "user", 1703440120000),
            ("Any preferences? Beachfront, budget range?", "text", "agent", 1703440180000),
            ("Beachfront, under ₹8,000 per night.", "text", "user", 1703440240000),
            ("Let me search for options near Baga and Calangute beaches.", "text", "agent", 1703440300000),
            ("That sounds great, thanks!", "text", "user", 1703440360000),
            ("I've found 5 hotels in that area. Here's a comparison.", "text", "agent", 1703450000000),
        ]
        let senders2: [String] = ["user", "agent", "user", "agent", "user", "agent", "user", "agent"]

        for (i, m) in chat2Seeds.enumerated() {
            let msg = MessageModel(
                id: UUID(), chatId: chatId2, message: m.0,
                type: m.1, sender: senders2[i],
                timestamp: date(m.3)
            )
            msg.chat = chat2
            context.insert(msg)
        }

        // ── Chat 3: Restaurant Recommendations ─────────────────

        let chatId3 = UUID()
        let chat3 = ChatModel(
            id: chatId3,
            title: "Restaurant Recommendations",
            lastMessage: "Thanks! I'll check them out.",
            lastMessageTimestamp: date(1703380000000),
            createdAt: date(1703370000000),
            updatedAt: date(1703380000000)
        )
        context.insert(chat3)

        let chat3Seeds: [(String, String, String, Int)] = [
            ("Can you recommend some good restaurants in Koramangala?", "text", "user", 1703370000000),
            ("Sure! What cuisine are you in the mood for?", "text", "agent", 1703370060000),
            ("Something South Indian or continental.", "text", "user", 1703370120000),
            ("Here are my top picks: Vidyarthi Bhavan for dosas, Meghana Foods for a mix, and The Permit Room for continental.", "text", "agent", 1703370180000),
            ("Are any of them open late?", "text", "user", 1703370240000),
            ("Meghana Foods is open until 11 PM, and The Permit Room until midnight.", "text", "agent", 1703370300000),
            ("Thanks! I'll check them out.", "text", "user", 1703380000000),
        ]
        let senders3: [String] = ["user", "agent", "user", "agent", "user", "agent", "user"]

        for (i, m) in chat3Seeds.enumerated() {
            let msg = MessageModel(
                id: UUID(), chatId: chatId3, message: m.0,
                type: m.1, sender: senders3[i],
                timestamp: date(m.3)
            )
            msg.chat = chat3
            context.insert(msg)
        }

        // ── Save & mark seeded ─────────────────────────────────

        do {
            try context.save()
            UserDefaults.standard.set(true, forKey: Self.seedKey)
        } catch {
            print("Seed data failed: \(error)")
        }
    }
}
