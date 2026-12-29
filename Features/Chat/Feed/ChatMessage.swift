import Emotes
import Foundation

struct ChatCheermoteOccurrence: Hashable, Sendable {
  let definition: EmoteDefinition
  let bits: Int
  let colorHex: String
  let rawText: String
}

enum ChatMessageSegment: Hashable, Sendable {
  case text(String)
  case emote(EmoteOccurrence)
  case cheermote(ChatCheermoteOccurrence)
  case mention(String)
  case link(text: String, url: URL)
}

struct ParsedChatMessageContent: Hashable, Sendable {
  let segments: [ChatMessageSegment]
  let inlineEmoteDefinitions: [EmoteDefinition]
  let gigantifiedEmote: EmoteDefinition?
  let mentionedLogins: Set<String>
  let links: [URL]
}

struct ChatMessage: Equatable, Identifiable, Sendable {
  let source: IncomingChatMessage
  let content: ParsedChatMessageContent
  let hasProvisionalEmotes: Bool
  let hasProvisionalCheermotes: Bool

  var id: String { source.id }

  var author: String {
    source.authorDisplayName.isEmpty ? source.authorLogin : source.authorDisplayName
  }

  var localizedLoginSuffix: String? {
    guard !source.authorDisplayName.isEmpty,
      !source.authorLogin.isEmpty,
      source.authorDisplayName.lowercased() != source.authorLogin.lowercased()
    else { return nil }

    return " (\(source.authorLogin))"
  }

  var fullAuthorName: String {
    author + (localizedLoginSuffix ?? "")
  }

  var authorColorHex: String? { source.authorColorHex }

  var colorFallbackSeed: String {
    source.authorID.isEmpty ? source.authorLogin : source.authorID
  }

  var accessibilityText: String {
    var parts: [String] = []

    if let reply = source.reply, !reply.parentAuthorName.isEmpty {
      parts.append(String(localized: "Replying to \(reply.parentAuthorName)."))
    }
    if source.isFirstMessage {
      parts.append(String(localized: "First time chatter."))
    } else if source.isReturningChatter {
      parts.append(String(localized: "Returning chatter."))
    }
    if source.highlight == .highlightedMessage {
      parts.append(String(localized: "Highlighted message."))
    } else if source.highlight == .subOnlyBypass {
      parts.append(String(localized: "Sent via Channel Points."))
    } else if case .customReward = source.highlight {
      parts.append(String(localized: "Channel Points redemption."))
    }
    if let bits = source.bits, bits > 0 {
      parts.append(String(localized: "Cheered \(bits) Bits."))
    }
    if source.sharedOrigin != nil {
      parts.append(String(localized: "Shared chat."))
    }

    let body =
      source.isAction
      ? "\(fullAuthorName) \(source.rawText)"
      : "\(fullAuthorName): \(source.rawText)"
    parts.append(body)

    return parts.joined(separator: " ")
  }

  func mentionsUser(login: String?) -> Bool {
    guard let login, !login.isEmpty else { return false }

    let normalized = login.lowercased()
    guard source.authorLogin.lowercased() != normalized else { return false }

    return content.mentionedLogins.contains(normalized)
  }

  @MainActor
  init(
    source: IncomingChatMessage,
    catalog: ChannelEmoteCatalog,
    cheermotes: ChannelCheermoteCatalog = ChannelCheermoteCatalog(channelID: ""),
    parser: ChatMessageParser
  ) {
    self.source = source
    self.hasProvisionalEmotes = !catalog.isComplete
    self.hasProvisionalCheermotes = (source.bits ?? 0) > 0 && !cheermotes.isComplete
    self.content = parser.parse(
      source: source,
      emoteCatalog: catalog,
      cheermoteCatalog: cheermotes
    )
  }
}
