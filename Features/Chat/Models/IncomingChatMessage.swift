import Foundation
import Twitch

struct ChatReplyContext: Equatable, Sendable {
  let parentMessageID: String
  let parentUserLogin: String?
  let parentDisplayName: String?
  let parentMessageBody: String?

  var parentAuthorName: String {
    if let parentDisplayName, !parentDisplayName.isEmpty {
      return parentDisplayName
    }
    return parentUserLogin ?? ""
  }
}

enum ChatMessageHighlight: Equatable, Sendable {
  case highlightedMessage
  case subOnlyBypass
  case customReward(id: String)
}

enum ChatMessagePowerUp: Equatable, Sendable {
  case gigantifiedEmote
  case messageEffect(animationID: String?)
}

struct ChatSharedOrigin: Equatable, Sendable {
  let channelID: String
  let badges: [ChatBadge]
}

struct IncomingChatMessage: Equatable, Identifiable, Sendable {
  let id: String
  let channelID: String

  let authorID: String
  let authorLogin: String
  let authorDisplayName: String
  let authorColorHex: String?

  let badges: [ChatBadge]

  let sentAt: Date?
  let rawText: String
  let isAction: Bool

  let twitchEmotes: [ChatEmote]

  let reply: ChatReplyContext?
  let isFirstMessage: Bool
  let isReturningChatter: Bool
  let highlight: ChatMessageHighlight?
  let powerUp: ChatMessagePowerUp?
  let bits: Int?
  let sharedOrigin: ChatSharedOrigin?

  var effectiveBadges: [ChatBadge] {
    if let sharedOrigin, !sharedOrigin.badges.isEmpty {
      return sharedOrigin.badges
    }
    return badges
  }

  var badgeChannelID: String {
    if let sharedOrigin, !sharedOrigin.badges.isEmpty {
      return sharedOrigin.channelID
    }
    return channelID
  }
}
