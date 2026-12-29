import Emotes
import Foundation

struct ChatCheermoteOccurrence: Hashable, Sendable {
  let definition: EmoteDefinition
  let bits: Int
  let colorHex: String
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

  func mentionsUser(login: String?) -> Bool {
    guard let login, !login.isEmpty else { return false }

    let normalized = login.lowercased()
    guard source.authorLogin.lowercased() != normalized else { return false }

    return content.mentionedLogins.contains(normalized)
  }

  init(
    source: IncomingChatMessage,
    catalog: ChannelEmoteCatalog,
    cheermotes: ChannelCheermoteCatalog = ChannelCheermoteCatalog(channelID: ""),
    parser: ChatMessageParser,
    linkDetector: NSDataDetector? = nil
  ) {
    self.source = source
    self.hasProvisionalEmotes = !catalog.isComplete
    self.hasProvisionalCheermotes = (source.bits ?? 0) > 0 && !cheermotes.isComplete
    self.content = parser.parse(
      source: source,
      emoteCatalog: catalog,
      cheermoteCatalog: cheermotes,
      linkDetector: linkDetector
    )
  }
}
