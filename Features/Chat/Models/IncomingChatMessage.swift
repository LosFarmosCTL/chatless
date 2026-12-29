import Foundation
import Twitch

public struct ChatReplyContext: Equatable, Sendable {
  public let parentMessageID: String
  public let parentUserID: String?
  public let parentUserLogin: String?
  public let parentDisplayName: String?
  public let parentMessageBody: String?
  public let threadMessageID: String?

  public var parentAuthorName: String {
    if let parentDisplayName, !parentDisplayName.isEmpty {
      return parentDisplayName
    }
    return parentUserLogin ?? ""
  }

  public init(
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

public enum ChatMessageHighlight: Equatable, Sendable {
  case highlightedMessage
  case subOnlyBypass
  case customReward(id: String)
}

public enum ChatMessagePowerUp: Equatable, Sendable {
  case gigantifiedEmote
  case messageEffect(animationID: String?)
}

public struct ChatSharedOrigin: Equatable, Sendable {
  public let channelID: String
  public let messageID: String?
  public let channelLogin: String?
  public let channelDisplayName: String?
  public let badges: [ChatBadge]
  public let isSourceOnly: Bool

  public init(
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

public struct IncomingChatMessage: Equatable, Identifiable, Sendable {
  public let id: String
  public let channelID: String

  public let authorID: String
  public let authorLogin: String
  public let authorDisplayName: String
  public let authorColorHex: String?

  public let badges: [ChatBadge]

  public let sentAt: Date?
  public let rawText: String
  public let isAction: Bool

  public let twitchEmotes: [ChatEmote]

  public let reply: ChatReplyContext?
  public let isFirstMessage: Bool
  public let isReturningChatter: Bool
  public let highlight: ChatMessageHighlight?
  public let powerUp: ChatMessagePowerUp?
  public let bits: Int?
  public let sharedOrigin: ChatSharedOrigin?

  public var effectiveBadges: [ChatBadge] {
    if let sharedOrigin, !sharedOrigin.badges.isEmpty {
      return sharedOrigin.badges
    }
    return badges
  }

  public var badgeChannelID: String {
    if let sharedOrigin, !sharedOrigin.badges.isEmpty {
      return sharedOrigin.channelID
    }
    return channelID
  }

  public init(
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
