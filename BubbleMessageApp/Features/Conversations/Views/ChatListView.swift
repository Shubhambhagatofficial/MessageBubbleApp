import SwiftUI

struct ChatListView: View {

    // MARK: ViewModel

    @StateObject private var viewModel: ChatListViewModel

    /// Kept as a stored property so it can be forwarded to ChatDetailView.
    private let repository: ChatRepositoryProtocol

    init(repository: ChatRepositoryProtocol) {
        self.repository = repository
        _viewModel = StateObject(
            wrappedValue: ChatListViewModel(repository: repository)
        )
    }

    // MARK: Local state

    @State private var navigationPath = NavigationPath()
    @State private var chatToDelete: Chat?

    // MARK: Body

    var body: some View {
        NavigationStack(path: $navigationPath) {
            ZStack(alignment: .bottomTrailing) {
                content
                newChatButton
            }
            .navigationTitle("Bubble")
            .navigationBarTitleDisplayMode(.large)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarBackground(AppTheme.ChatList.navTint, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .onAppear { Task { await viewModel.loadChats() } }
            .navigationDestination(for: Chat.self) { chat in
                ChatDetailView(chat: chat, repository: repository)
            }
            .alert(
                "Delete Chat?",
                isPresented: deleteAlertPresented,
                presenting: chatToDelete
            ) { chat in
                deleteAlertActions(for: chat)
            } message: { chat in
                Text("\"\(chat.title)\" and all its messages will be permanently deleted.")
            }
            .alert("Something went wrong", isPresented: errorAlertPresented) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(viewModel.errorMessage ?? "")
            }
        }
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        if viewModel.chats.isEmpty {
            emptyState
        } else {
            chatList
        }
    }

    // MARK: Chat list

    private var chatList: some View {
        List {
            ForEach(viewModel.chats) { chat in
                NavigationLink(value: chat) {
                    ChatRowView(
                        chat: chat,
                        timestamp: viewModel.formattedTimestamp(for: chat)
                    )
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(role: .destructive) {
                        chatToDelete = chat
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
            }
        }
        .listStyle(.plain)
    }

    // MARK: Empty state

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "bubble.left.and.bubble.right")
                .font(.system(size: 60))
                .foregroundStyle(AppTheme.ChatList.emptyIcon)

            Text("No Chats Yet")
                .font(.title2.weight(.semibold))

            Text("Tap the button below to start a new conversation.")
                .font(.subheadline)
                .foregroundStyle(AppTheme.ChatList.emptyText)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Floating new chat button

    private var newChatButton: some View {
        Button {
            Task {
                if let chat = await viewModel.createChat(title: "New Chat") {
                    navigationPath.append(chat)
                }
            }
        } label: {
            Image(systemName: "square.and.pencil")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 56, height: 56)
                .background(AppTheme.ChatList.fabGradient)
                .clipShape(Circle())
                .shadow(color: Color.indigo.opacity(0.35), radius: 8, y: 4)
        }
        .padding(.trailing, 20)
        .padding(.bottom, 28)
    }

    // MARK: Alert builders

    @ViewBuilder
    private func deleteAlertActions(for chat: Chat) -> some View {
        Button("Delete", role: .destructive) {
            Task { await viewModel.deleteChat(id: chat.id) }
        }
        Button("Cancel", role: .cancel) {
            chatToDelete = nil
        }
    }

    // MARK: Binding helpers

    private var deleteAlertPresented: Binding<Bool> {
        Binding(
            get: { chatToDelete != nil },
            set: { if !$0 { chatToDelete = nil } }
        )
    }

    private var errorAlertPresented: Binding<Bool> {
        Binding(
            get: { viewModel.errorMessage != nil },
            set: { _ in }
        )
    }
}
