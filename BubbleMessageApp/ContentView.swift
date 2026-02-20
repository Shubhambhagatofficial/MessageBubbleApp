import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        let repository = LocalChatRepository(context: modelContext)
        ChatListView(repository: repository)
    }
}

#Preview {
    ContentView()
        .modelContainer(SwiftDataStack(inMemory: true).container)
}
