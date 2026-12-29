import Foundation
import Twitch
import TwitchIRC

extension IncomingChatMessage {
  init(event: ChatEvent, message: Twitch.ChatMessage) {
    let extracted = Self.extractDetails(event: event, message: message)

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
      twitchEmotes: message.emotes,
      reply: extracted.reply,
      isFirstMessage: extracted.isFirstMessage,
      isReturningChatter: message.isReturningChatter == true,
      highlight: extracted.highlight,
      powerUp: extracted.powerUp,
      bits: extracted.bits,
      sharedOrigin: extracted.sharedOrigin
    )
  }

  private struct ExtractedDetails {
    let reply: ChatReplyContext?
    let isFirstMessage: Bool
    let highlight: ChatMessageHighlight?
    let powerUp: ChatMessagePowerUp?
    let bits: Int?
    let sharedOrigin: ChatSharedOrigin?
  }

  private static func extractDetails(
    event: ChatEvent,
    message: Twitch.ChatMessage
  ) -> ExtractedDetails {
    switch message.details {
    case .irc(let irc):
      return extractIRCDetails(event: event, message: message, irc: irc)
    case .eventSub(let eventSub):
      return extractEventSubDetails(event: event, message: message, eventSub: eventSub)
    }
  }

  private static func extractIRCDetails(
    event: ChatEvent,
    message: Twitch.ChatMessage,
    irc: PrivateMessage
  ) -> ExtractedDetails {
    let isFirstMessage =
      message.isFirstMessage == true
      || message.isIntroduction == true
      || irc.messageType == "user-intro"
    let bits = irc.bits.flatMap(Int.init).flatMap { $0 > 0 ? $0 : nil }

    return ExtractedDetails(
      reply: extractIRCReply(irc: irc, fallbackID: message.replyToMessageID),
      isFirstMessage: isFirstMessage,
      highlight: extractIRCHighlight(irc),
      powerUp: extractIRCPowerUp(irc),
      bits: bits,
      sharedOrigin: extractSharedOrigin(event: event, message: message, eventSub: nil)
    )
  }

  private static func extractEventSubDetails(
    event: ChatEvent,
    message: Twitch.ChatMessage,
    eventSub: ChannelChatMessageEvent
  ) -> ExtractedDetails {
    let isFirstMessage =
      message.isFirstMessage == true
      || message.isIntroduction == true
      || eventSub.messageType == .userIntro
    let bits = eventSub.cheer.flatMap { $0.bits > 0 ? $0.bits : nil }

    return ExtractedDetails(
      reply: extractEventSubReply(eventSub: eventSub, fallbackID: message.replyToMessageID),
      isFirstMessage: isFirstMessage,
      highlight: extractEventSubHighlight(eventSub),
      powerUp: extractEventSubPowerUp(eventSub),
      bits: bits,
      sharedOrigin: extractSharedOrigin(event: event, message: message, eventSub: eventSub)
    )
  }

  private static func extractIRCReply(
    irc: PrivateMessage,
    fallbackID: String?
  ) -> ChatReplyContext? {
    if let parent = irc.replyParent, let parentID = parent.id ?? fallbackID {
      return ChatReplyContext(
        parentMessageID: parentID,
        parentUserID: parent.userID,
        parentUserLogin: parent.userLogin,
        parentDisplayName: parent.displayName,
        parentMessageBody: parent.message,
        threadMessageID: irc.replyThreadParent?.messageID
      )
    }
    return fallbackID.map { ChatReplyContext(parentMessageID: $0) }
  }

  private static func extractEventSubReply(
    eventSub: ChannelChatMessageEvent,
    fallbackID: String?
  ) -> ChatReplyContext? {
    if let parent = eventSub.reply {
      return ChatReplyContext(
        parentMessageID: parent.parentID,
        parentUserID: parent.parentUserID,
        parentUserLogin: parent.parentUserLogin,
        parentDisplayName: parent.parentUserDisplayName,
        parentMessageBody: parent.parentBody,
        threadMessageID: parent.threadID
      )
    }
    return fallbackID.map { ChatReplyContext(parentMessageID: $0) }
  }

  private static func extractIRCHighlight(_ irc: PrivateMessage) -> ChatMessageHighlight? {
    switch irc.messageType {
    case "highlighted-message":
      .highlightedMessage
    case "skip-subs-mode-message":
      .subOnlyBypass
    default:
      irc.customRewardID.map { .customReward(id: $0) }
    }
  }

  private static func extractEventSubHighlight(
    _ eventSub: ChannelChatMessageEvent
  ) -> ChatMessageHighlight? {
    switch eventSub.messageType {
    case .channelPointsHighlighted:
      .highlightedMessage
    case .channelPointsSubOnly:
      .subOnlyBypass
    default:
      eventSub.channelPointsCustomRewardID.map { .customReward(id: $0) }
    }
  }

  private static func extractIRCPowerUp(_ irc: PrivateMessage) -> ChatMessagePowerUp? {
    switch irc.messageType {
    case "gigantified-emote-message":
      return .gigantifiedEmote
    case "animated-message":
      let animationID = irc.parsingLeftovers.unusedPairs
        .first { $0.key == "animation-id" }?.value
      return .messageEffect(animationID: animationID)
    default:
      return nil
    }
  }

  private static func extractEventSubPowerUp(
    _ eventSub: ChannelChatMessageEvent
  ) -> ChatMessagePowerUp? {
    switch eventSub.messageType {
    case .powerUpsGigantifiedEmote:
      .gigantifiedEmote
    case .powerUpsMessageEffect:
      .messageEffect(animationID: nil)
    default:
      nil
    }
  }

  private static func extractSharedOrigin(
    event: ChatEvent,
    message: Twitch.ChatMessage,
    eventSub: ChannelChatMessageEvent?
  ) -> ChatSharedOrigin? {
    let isSourceOnly = (message.isSourceOnly ?? eventSub?.isSourceOnly) == true
    guard let sourceChannelID = message.sourceChannelID ?? eventSub?.sourceBroadcasterID,
      !sourceChannelID.isEmpty,
      sourceChannelID != event.channel.id || isSourceOnly
    else { return nil }

    return ChatSharedOrigin(
      channelID: sourceChannelID,
      messageID: message.sourceMessageID ?? eventSub?.sourceMessageID,
      channelLogin: eventSub?.sourceBroadcasterLogin,
      channelDisplayName: eventSub?.sourceBroadcasterDisplayName,
      badges: message.sourceBadges ?? [],
      isSourceOnly: isSourceOnly
    )
  }
}
