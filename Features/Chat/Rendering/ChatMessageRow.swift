import EmoteRendering
import Emotes
import ImageLoading
import Shared
import SwiftUI

struct ChatMessageRow: View {
  @Environment(\.displayScale) private var displayScale
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.locale) private var locale
  @Environment(\.timeZone) private var timeZone
  @Environment(\.openURL) private var openURL
  @Environment(AppPreferences.self) private var preferences
  @Environment(EmotePlaybackCoordinator.self) private var coordinator
  @Environment(ImageLoader.self) private var imageLoader

  @ScaledMetric(relativeTo: .body) private var badgeSize = 18.0

  @State private var textCache = ChatMessageTextCache()
  @State private var emoteSession = EmoteTextRenderSession()
  @State private var inlineHitMap = InlineHitMap<ChatInlineHitTarget>()

  let message: ChatMessage
  let badges: ChatBadgeStore
  let sharedChatChannels: SharedChatChannelStore
  let currentUserLogin: String?
  let emoteHeight: CGFloat
  let visibilityScope: UUID
  let isReplyTarget: Bool
  let onEmoteTap: (EmoteDefinition) -> Void
  let onBadgeTap: (ResolvedChatBadge) -> Void
  let onReply: (ChatMessage) -> Void

  var body: some View {
    let resolvedBadges = self.resolvedBadges
    let sharedAvatarURL = self.sharedAvatarURL
    let badgeSnapshot = ChatBadgeRenderSnapshot(
      badges: resolvedBadges,
      sharedAvatarURL: sharedAvatarURL,
      displayScale: displayScale,
      loader: imageLoader
    )
    let emotes = emoteSession.snapshot(
      definitions: message.content.inlineEmoteDefinitions,
      emoteHeight: emoteHeight,
      pixelHeight: pixelHeight,
      coordinator: coordinator
    )
    let text = textCache.text(
      message: message,
      badges: resolvedBadges,
      sharedAvatarURL: sharedAvatarURL,
      emotes: emotes,
      style: textStyle
    )
    let decoration = ChatMessageRowDecoration(
      message: message,
      isMentioningCurrentUser: message.mentionsUser(login: currentUserLogin),
      isReplyTarget: isReplyTarget
    )

    VStack(alignment: .leading, spacing: 3) {
      if !decoration.callouts.isEmpty {
        calloutHeader(decoration.callouts)
      }

      if let reply = message.source.reply {
        replyHeader(reply)
      }

      messageText(text, emotes: emotes, badgeSnapshot: badgeSnapshot)

      if let gigantified = message.content.gigantifiedEmote {
        gigantifiedEmoteView(gigantified)
      }
    }
    .padding(.leading, decoration.accentColor == nil ? 12 : 14)
    .padding(.trailing, 12)
    .padding(.vertical, decoration.accentColor == nil ? 3 : 5)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(decoration.backgroundColor)
    .overlay(alignment: .leading) {
      if let accentColor = decoration.accentColor {
        Rectangle()
          .fill(accentColor)
          .frame(width: 3)
      }
    }
    .contextMenu {
      if canReply {
        Button("Reply", systemImage: "arrowshape.turn.up.left") {
          onReply(message)
        }
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(message.accessibilityText)
    .accessibilityActions {
      rowAccessibilityActions(resolvedBadges: resolvedBadges)
    }
    .tracksChatEmoteVisibility(
      for: message,
      scope: visibilityScope,
      pixelHeight: pixelHeight,
      session: emoteSession
    )
  }

  private var resolvedBadges: [ResolvedChatBadge] {
    guard preferences.chat.showBadges else { return [] }
    return badges.resolveBadges(
      message.source.effectiveBadges,
      in: message.source.badgeChannelID
    )
  }

  private var sharedAvatarURL: URL? {
    message.source.sharedOrigin.flatMap {
      sharedChatChannels.channel(for: $0.channelID)?.profileImageURL
    }
  }

  private var textStyle: ChatMessageTextCache.Style {
    .init(
      emoteHeight: emoteHeight,
      badgeSize: badgeSize,
      showTimestamps: preferences.chat.showTimestamps,
      displayScale: displayScale,
      colorScheme: colorScheme,
      currentUserLogin: currentUserLogin?.lowercased(),
      locale: locale,
      timeZone: timeZone
    )
  }

  private func messageText(
    _ text: Text,
    emotes: EmoteTextRenderSnapshot,
    badgeSnapshot: ChatBadgeRenderSnapshot
  ) -> some View {
    text
      .font(.body)
      .textRenderer(
        ChatMessageTextRenderer(
          emotes: emotes,
          badges: badgeSnapshot,
          hitMap: inlineHitMap
        )
      )
      .frame(maxWidth: .infinity, alignment: .leading)
      .contentShape(.rect)
      .onTapGesture(count: 1, coordinateSpace: .local, perform: handleTap)
  }

  private func gigantifiedEmoteView(_ definition: EmoteDefinition) -> some View {
    Button {
      onEmoteTap(definition)
    } label: {
      AnimatedEmote(definition: definition, quality: .highestAvailable)
        .frame(width: 84, height: 84)
    }
    .buttonStyle(.plain)
    .padding(.top, 2)
  }

  private func handleTap(at location: CGPoint) {
    if let exact = inlineHitMap.exactValue(at: location) {
      handleInlineTap(exact)
    } else if let exactEmote = emoteSession.exactEmote(at: location) {
      onEmoteTap(exactEmote)
    } else if let paddedBadge = inlineHitMap.paddedValue(
      at: location,
      padding: 5,
      where: {
        if case .badge = $0 { return true }
        return false
      }
    ) {
      handleInlineTap(paddedBadge)
    } else if let paddedEmote = emoteSession.emote(at: location) {
      onEmoteTap(paddedEmote)
    }
  }

  private func handleInlineTap(_ target: ChatInlineHitTarget) {
    switch target {
    case .badge(let badge):
      onBadgeTap(badge)
    case .link(let url):
      openURL(url)
    }
  }

  @ViewBuilder
  private func rowAccessibilityActions(resolvedBadges: [ResolvedChatBadge]) -> some View {
    if canReply {
      Button("Reply to \(message.author)") { onReply(message) }
    }
    ForEach(resolvedBadges) { badge in
      Button("Show \(badge.definition.title) badge") { onBadgeTap(badge) }
    }
    ForEach(accessibilityEmotes, id: \.self) { definition in
      if definition.kind == .cheermote {
        Button("Show \(definition.name) cheermote") { onEmoteTap(definition) }
      } else {
        Button("Show \(definition.name) emote") { onEmoteTap(definition) }
      }
    }
    ForEach(message.content.links, id: \.self) { url in
      Button("Open \(url.host() ?? url.absoluteString)") { openURL(url) }
    }
  }

  private var canReply: Bool {
    !message.id.isEmpty && !message.id.contains("\0")
  }

  private var pixelHeight: Int {
    max(Int(ceil(emoteHeight * displayScale)), 1)
  }

  private var accessibilityEmotes: [EmoteDefinition] {
    var result = message.content.inlineEmoteDefinitions
    if let gigantified = message.content.gigantifiedEmote, !result.contains(gigantified) {
      result.append(gigantified)
    }
    return result
  }

  @ViewBuilder
  private func calloutHeader(_ items: [ChatMessageRowDecoration.CalloutItem]) -> some View {
    HStack(spacing: 8) {
      ForEach(items) { item in
        Label(item.label, systemImage: item.systemImage)
          .font(.caption.weight(.medium))
          .foregroundStyle(item.tint)
          .lineLimit(1)
      }
    }
  }

  @ViewBuilder
  private func replyHeader(_ reply: ChatReplyContext) -> some View {
    HStack(spacing: 4) {
      Image(systemName: "arrowshape.turn.up.left.fill")
        .font(.caption2)

      Group {
        if let body = reply.parentMessageBody, !body.isEmpty {
          Text("Replying to @\(reply.parentAuthorName): \(body)")
        } else if !reply.parentAuthorName.isEmpty {
          Text("Replying to @\(reply.parentAuthorName)")
        } else {
          Text("Replying to a message")
        }
      }
      .font(.caption)
      .lineLimit(1)
      .truncationMode(.tail)
    }
    .foregroundStyle(.secondary)
  }
}
