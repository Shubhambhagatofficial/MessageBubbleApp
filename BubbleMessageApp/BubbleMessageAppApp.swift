import SwiftUI
import SwiftData

@main
struct BubbleMessageAppApp: App {
    private let stack = SwiftDataStack()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .modelContainer(stack.container)
                .onAppear { stack.seedIfNeeded() }
        }
    }
}
