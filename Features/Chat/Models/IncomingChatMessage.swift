import Foundation
import Twitch

struct ChatReplyContext: Equatable, Sendable {
  let parentMessageID: String
  let parentUserID: String?
  let parentUserLogin: String?
  let parentDisplayName: String?
  let parentMessageBody: String?
  let threadMessageID: String?

  var parentAuthorName: String {
    if let parentDisplayName, !parentDisplayName.isEmpty {
      return parentDisplayName
    }
    return parentUserLogin ?? ""
  }

  init(
    parentMessageID: String,
    parentUserID: String? = nil,
    parentUserLogin: String? = nil,
    parentDisplayName: String? = nil,
    parentMessageBody: String? = nil,
    threadMessageID: String? = nil
  ) {
    self.parentMessageID = parentMessageID
    self.parentUserID = parentUserID
    self.parentUserLogin = parentUserLogin
    self.parentDisplayName = parentDisplayName
    self.parentMessageBody = parentMessageBody
    self.threadMessageID = threadMessageID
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
  let messageID: String?
  let channelLogin: String?
  let channelDisplayName: String?
  let badges: [ChatBadge]
  let isSourceOnly: Bool

  init(
    channelID: String,
    messageID: String? = nil,
    channelLogin: String? = nil,
    channelDisplayName: String? = nil,
    badges: [ChatBadge] = [],
    isSourceOnly: Bool = false
  ) {
    self.channelID = channelID
    self.messageID = messageID
    self.channelLogin = channelLogin
    self.channelDisplayName = channelDisplayName
    self.badges = badges
    self.isSourceOnly = isSourceOnly
  }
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

  init(
    id: String,
    channelID: String,
    authorID: String,
    authorLogin: String,
    authorDisplayName: String,
    authorColorHex: String? = nil,
    badges: [ChatBadge] = [],
    sentAt: Date? = nil,
    rawText: String,
    isAction: Bool = false,
    twitchEmotes: [ChatEmote] = [],
    reply: ChatReplyContext? = nil,
    isFirstMessage: Bool = false,
    isReturningChatter: Bool = false,
    highlight: ChatMessageHighlight? = nil,
    powerUp: ChatMessagePowerUp? = nil,
    bits: Int? = nil,
    sharedOrigin: ChatSharedOrigin? = nil
  ) {
    self.id = id
    self.channelID = channelID
    self.authorID = authorID
    self.authorLogin = authorLogin
    self.authorDisplayName = authorDisplayName
    self.authorColorHex = authorColorHex
    self.badges = badges
    self.sentAt = sentAt
    self.rawText = rawText
    self.isAction = isAction
    self.twitchEmotes = twitchEmotes
    self.reply = reply
    self.isFirstMessage = isFirstMessage
    self.isReturningChatter = isReturningChatter
    self.highlight = highlight
    self.powerUp = powerUp
    self.bits = bits
    self.sharedOrigin = sharedOrigin
  }
}
