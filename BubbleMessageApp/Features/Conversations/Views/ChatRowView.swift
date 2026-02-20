import SwiftUI

/// A single row in the chat list.
///
/// Intentionally owns only a `Chat` value and a pre-computed `timestamp` string —
/// no reference to the ViewModel — so SwiftUI only re-renders this row when
/// its specific `Chat` value changes (struct equality via `Equatable`).
struct ChatRowView: View {

    let chat: Chat
    let timestamp: String

    var body: some View {
        HStack(spacing: 12) {
            // Avatar circle with first letter
            Text(String(chat.title.prefix(1)).uppercased())
                .font(.headline.weight(.semibold))
                .foregroundStyle(AppTheme.ChatList.avatarForeground)
                .frame(width: 44, height: 44)
                .background(AppTheme.ChatList.avatarBackground)
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(chat.title)
                        .font(.headline)
                        .lineLimit(1)

                    Spacer()

                    Text(timestamp)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if let preview = chat.lastMessage, !preview.isEmpty {
                    Text(preview)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .truncationMode(.tail)
                } else {
                    Text("No messages yet")
                        .font(.subheadline)
                        .foregroundStyle(.tertiary)
                        .italic()
                }
            }
        }
        .padding(.vertical, 6)
    }
}
