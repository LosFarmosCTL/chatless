import Foundation
import Twitch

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
    twitchEmotes: [ChatEmote] = []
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
  }

  init(event: ChatEvent, message: Twitch.ChatMessage) {
    self.init(
      id: message.id,
      channelID: event.channel.id,
      authorID: message.author.id ?? "",
      authorLogin: message.author.login ?? "",
      authorDisplayName: message.author.displayName ?? "",
      authorColorHex: message.color,
      badges: message.badges,
      sentAt: event.timestamp,
      rawText: message.text,
      isAction: message.isAction,
      twitchEmotes: message.emotes
    )
  }
}
