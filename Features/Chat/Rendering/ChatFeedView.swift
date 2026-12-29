import Auth
import EmoteRendering
import Emotes
import Shared
import SwiftUI

struct ChatFeedView: View {
  @Environment(AppPreferences.self) private var preferences
  @Environment(AuthenticationStore.self) private var auth
  @ScaledMetric(relativeTo: .body) private var emoteHeightScale = 1.0

  @State private var visibilityScope = UUID()
  @State private var presentedEmote: EmoteDefinition?
  @State private var presentedBadge: ResolvedChatBadge?

  let feed: ChatFeedStore
  let badges: ChatBadgeStore
  let sharedChatChannels: SharedChatChannelStore
  let replyingToMessageID: String?
  let onReply: (ChatMessage) -> Void

  var body: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 0) {
        ForEach(feed.messages) { message in
          ChatMessageRow(
            message: message,
            badges: badges,
            sharedChatChannels: sharedChatChannels,
            currentUserLogin: auth.activeAccount?.profile.login,
            emoteHeight: emoteHeight,
            visibilityScope: visibilityScope,
            isReplyTarget: message.id == replyingToMessageID,
            onEmoteTap: { presentedEmote = $0 },
            onBadgeTap: { presentedBadge = $0 },
            onReply: onReply
          )
        }
      }
      .scrollTargetLayout()
    }
    .scrollDismissesKeyboard(.interactively)
    .followsChatBottom(when: feed.messages.last?.id)
    .coordinatesEmotePlayback(visibilityScope: visibilityScope)
    .background(.background)
    .sheet(item: $presentedEmote) { emote in
      EmoteDetailSheet(emote: emote)
        .presentationDragIndicator(.visible)
    }
    .sheet(item: $presentedBadge) { badge in
      ChatBadgeDetailSheet(badge: badge)
        .presentationDragIndicator(.visible)
    }
  }

  private var emoteHeight: CGFloat {
    CGFloat(preferences.chat.emoteHeight) * emoteHeightScale
  }
}
