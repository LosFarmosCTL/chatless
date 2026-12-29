import Emotes
import Foundation

@MainActor
struct ChatMessageParser {
  private struct ParseState {
    var segments: [ChatMessageSegment] = []
    var mentionedLogins: Set<String> = []
    var links: [URL] = []

    mutating func appendPlainText(_ value: String) {
      guard !value.isEmpty else { return }

      if case .text(let existing) = segments.last {
        segments[segments.count - 1] = .text(existing + value)
      } else {
        segments.append(.text(value))
      }
    }
  }

  private static let linkDetector = try? NSDataDetector(
    types: NSTextCheckingResult.CheckingType.link.rawValue
  )
  private let emoteParser = EmoteMessageParser()

  private enum PreEmoteChunk {
    case fragment(EmoteSourceFragment)
    case cheermote(ChatCheermoteOccurrence)
  }

  func parse(
    source: IncomingChatMessage,
    emoteCatalog: ChannelEmoteCatalog,
    cheermoteCatalog: ChannelCheermoteCatalog
  ) -> ParsedChatMessageContent {
    var fragments = stripLeadingReplyMention(from: source.emoteFragments, reply: source.reply)
    let gigantifiedEmote = extractGigantifiedTwitchEmote(
      for: source.powerUp,
      from: &fragments
    )
    var remainingBits = cheermoteCatalog.isEmpty ? 0 : max(source.bits ?? 0, 0)
    let chunks = extractCheermotes(
      from: fragments,
      remainingBits: &remainingBits,
      cheermoteCatalog: cheermoteCatalog
    )
    var state = ParseState()

    if let replyLogin = source.reply?.parentUserLogin?.lowercased(), !replyLogin.isEmpty {
      state.mentionedLogins.insert(replyLogin)
    }

    var pendingFragments: [EmoteSourceFragment] = []
    func flushPendingFragments() {
      guard !pendingFragments.isEmpty else { return }
      let parsedEmotes = emoteParser.parse(fragments: pendingFragments, catalog: emoteCatalog)
      pendingFragments.removeAll(keepingCapacity: true)
      for segment in parsedEmotes.segments {
        switch segment {
        case .emote(let occurrence):
          state.segments.append(.emote(occurrence))
        case .text(let value):
          parseTextSegment(value, into: &state)
        }
      }
    }

    for chunk in chunks {
      switch chunk {
      case .fragment(let fragment):
        pendingFragments.append(fragment)
      case .cheermote(let cheermote):
        flushPendingFragments()
        state.segments.append(.cheermote(cheermote))
      }
    }
    flushPendingFragments()

    let inlineDefinitions = collectInlineDefinitions(from: state.segments)
    let uniqueLinks = deduplicate(state.links)

    return ParsedChatMessageContent(
      segments: state.segments,
      inlineEmoteDefinitions: inlineDefinitions,
      gigantifiedEmote: gigantifiedEmote,
      mentionedLogins: state.mentionedLogins,
      links: uniqueLinks
    )
  }

  private func extractGigantifiedTwitchEmote(
    for powerUp: ChatMessagePowerUp?,
    from fragments: inout [EmoteSourceFragment]
  ) -> EmoteDefinition? {
    guard powerUp == .gigantifiedEmote,
      let lastIndex = fragments.lastIndex(where: {
        if case .twitchEmote = $0 { return true }
        return false
      }),
      case .twitchEmote(let name, let id) = fragments[lastIndex]
    else { return nil }

    fragments.remove(at: lastIndex)
    trimTrailingWhitespaceAroundRemovedFragment(&fragments, index: lastIndex)

    let parsed = emoteParser.parse(
      fragments: [.twitchEmote(name: name, id: id)],
      catalog: ChannelEmoteCatalog(channelID: "")
    )
    if case .emote(let occurrence) = parsed.segments.first {
      return occurrence.base
    }
    return nil
  }

  private func collectInlineDefinitions(
    from segments: [ChatMessageSegment]
  ) -> [EmoteDefinition] {
    var seen: Set<EmoteDefinition> = []
    var definitions: [EmoteDefinition] = []

    for segment in segments {
      switch segment {
      case .emote(let occurrence):
        for definition in occurrence.definitions where seen.insert(definition).inserted {
          definitions.append(definition)
        }
      case .cheermote(let cheermote):
        if seen.insert(cheermote.definition).inserted {
          definitions.append(cheermote.definition)
        }
      case .text, .mention, .link:
        break
      }
    }

    return definitions
  }

  private func deduplicate(_ urls: [URL]) -> [URL] {
    var seen: Set<URL> = []
    return urls.filter { seen.insert($0).inserted }
  }

  private func parseTextSegment(_ text: String, into state: inout ParseState) {
    let detectedLinks = detectLinks(in: text)

    guard !detectedLinks.isEmpty else {
      parseNonLinkText(text, into: &state)
      return
    }

    var cursor = text.startIndex
    for match in detectedLinks {
      guard match.range.lowerBound >= cursor else { continue }

      if cursor < match.range.lowerBound {
        parseNonLinkText(String(text[cursor..<match.range.lowerBound]), into: &state)
      }

      let linkText = String(text[match.range])
      state.segments.append(.link(text: linkText, url: match.url))
      state.links.append(match.url)
      cursor = match.range.upperBound
    }

    if cursor < text.endIndex {
      parseNonLinkText(String(text[cursor...]), into: &state)
    }
  }

  private func parseNonLinkText(_ text: String, into state: inout ParseState) {
    tokenizeWhitespace(in: text) { token, isWhitespace in
      appendToken(token, isWhitespace: isWhitespace, into: &state)
    }
  }

  private func appendToken(
    _ token: String,
    isWhitespace: Bool,
    into state: inout ParseState
  ) {
    guard !isWhitespace else {
      state.appendPlainText(token)
      return
    }

    if let mention = parseMentionToken(token) {
      state.mentionedLogins.insert(mention.login)
      state.segments.append(.mention(mention.display))
      if !mention.trailing.isEmpty {
        state.appendPlainText(mention.trailing)
      }
      return
    }

    state.appendPlainText(token)
  }

  private func parseMentionToken(
    _ token: String
  ) -> (display: String, login: String, trailing: String)? {
    guard token.first == "@", token.count > 1 else { return nil }

    let afterAt = token.index(after: token.startIndex)
    var end = afterAt

    while end < token.endIndex {
      let character = token[end]
      if character.isASCII && (character.isLetter || character.isNumber || character == "_") {
        end = token.index(after: end)
      } else {
        break
      }
    }

    let login = String(token[afterAt..<end])
    guard !login.isEmpty, login.count <= 25 else { return nil }

    return (
      display: String(token[..<end]),
      login: login.lowercased(),
      trailing: String(token[end...])
    )
  }
}

extension ChatMessageParser {
  private func extractCheermotes(
    from fragments: [EmoteSourceFragment],
    remainingBits: inout Int,
    cheermoteCatalog: ChannelCheermoteCatalog
  ) -> [PreEmoteChunk] {
    guard remainingBits > 0, !cheermoteCatalog.isEmpty else {
      return fragments.map(PreEmoteChunk.fragment)
    }

    var chunks: [PreEmoteChunk] = []
    for fragment in fragments {
      switch fragment {
      case .twitchEmote:
        chunks.append(.fragment(fragment))
      case .text(let text):
        splitCheermotes(
          in: text,
          remainingBits: &remainingBits,
          cheermoteCatalog: cheermoteCatalog,
          into: &chunks
        )
      }
    }
    return chunks
  }

  private func splitCheermotes(
    in text: String,
    remainingBits: inout Int,
    cheermoteCatalog: ChannelCheermoteCatalog,
    into chunks: inout [PreEmoteChunk]
  ) {
    var buffer = ""
    tokenizeWhitespace(in: text) { token, isWhitespace in
      if !isWhitespace,
        remainingBits > 0,
        let match = cheermoteCatalog.match(token: token),
        match.bits <= remainingBits
      {
        if !buffer.isEmpty {
          chunks.append(.fragment(.text(buffer)))
          buffer.removeAll(keepingCapacity: true)
        }
        remainingBits -= match.bits
        chunks.append(
          .cheermote(
            ChatCheermoteOccurrence(
              definition: match.emoteDefinition,
              bits: match.bits,
              colorHex: match.tier.colorHex,
              rawText: token
            )
          )
        )
      } else {
        buffer.append(token)
      }
    }

    if !buffer.isEmpty {
      chunks.append(.fragment(.text(buffer)))
    }
  }

  private func tokenizeWhitespace(
    in text: String,
    visit: (String, Bool) -> Void
  ) {
    guard let first = text.first else { return }

    var start = text.startIndex
    var isWhitespace = first.isWhitespace
    var index = text.index(after: start)

    while index < text.endIndex {
      let nextIsWhitespace = text[index].isWhitespace
      if nextIsWhitespace != isWhitespace {
        visit(String(text[start..<index]), isWhitespace)
        start = index
        isWhitespace = nextIsWhitespace
      }
      index = text.index(after: index)
    }

    visit(String(text[start...]), isWhitespace)
  }

  private func trimTrailingWhitespaceAroundRemovedFragment(
    _ fragments: inout [EmoteSourceFragment],
    index: Int
  ) {
    if index > 0, index == fragments.count,
      case .text(let previous) = fragments[index - 1]
    {
      let trimmed = previous.replacing(/\s+$/, with: "")
      if trimmed.isEmpty {
        fragments.remove(at: index - 1)
      } else {
        fragments[index - 1] = .text(trimmed)
      }
    }
  }

  private func stripLeadingReplyMention(
    from fragments: [EmoteSourceFragment],
    reply: ChatReplyContext?
  ) -> [EmoteSourceFragment] {
    guard let reply,
      case .text(let leadingText) = fragments.first
    else { return fragments }

    let candidates = [reply.parentUserLogin, reply.parentDisplayName]
      .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty }

    guard !candidates.isEmpty else { return fragments }

    for candidate in candidates {
      let prefix = "@\(candidate)"
      guard leadingText.count > prefix.count,
        leadingText.prefix(prefix.count).caseInsensitiveCompare(prefix) == .orderedSame
      else { continue }

      let afterPrefix = leadingText.index(leadingText.startIndex, offsetBy: prefix.count)
      guard leadingText[afterPrefix].isWhitespace else { continue }

      let remainder = String(leadingText[leadingText.index(after: afterPrefix)...])
      var updated = fragments

      if remainder.isEmpty {
        updated.removeFirst()
      } else {
        updated[0] = .text(remainder)
      }

      if !updated.isEmpty {
        return updated
      }
    }

    return fragments
  }

  private func detectLinks(in text: String) -> [(range: Range<String.Index>, url: URL)] {
    guard text.contains(".") || text.contains("://"),
      let detector = Self.linkDetector
    else { return [] }

    let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
    let matches = detector.matches(in: text, options: [], range: nsRange)

    return matches.compactMap { match in
      guard let url = match.url,
        let scheme = url.scheme?.lowercased(),
        scheme == "http" || scheme == "https",
        let range = Range(match.range, in: text)
      else { return nil }

      return (range: range, url: url)
    }
  }
}
