import Emotes
import Foundation
import Synchronization

private struct ChatMessageParseState {
  var segments: [ChatMessageSegment] = []
  var inlineEmoteDefinitions: [EmoteDefinition] = []
  var mentionedLogins: Set<String> = []
  var links: [URL] = []

  var remainingBits: Int
  let emoteCatalog: ChannelEmoteCatalog
  let cheermoteCatalog: ChannelCheermoteCatalog
  let linkDetector: NSDataDetector?

  private var seenInlineEmotes: Set<EmoteDefinition> = []
  private var seenLinks: Set<URL> = []

  init(
    remainingBits: Int,
    emoteCatalog: ChannelEmoteCatalog,
    cheermoteCatalog: ChannelCheermoteCatalog,
    linkDetector: NSDataDetector?
  ) {
    self.remainingBits = remainingBits
    self.emoteCatalog = emoteCatalog
    self.cheermoteCatalog = cheermoteCatalog
    self.linkDetector = linkDetector
  }

  mutating func appendPlainText(_ value: Substring) {
    guard !value.isEmpty else { return }
    appendPlainText(String(value))
  }

  mutating func appendPlainText(_ value: String) {
    guard !value.isEmpty else { return }

    if case .text(let existing) = segments.last {
      segments[segments.count - 1] = .text(existing + value)
    } else {
      segments.append(.text(value))
    }
  }

  mutating func appendEmote(_ definition: EmoteDefinition) {
    recordInlineEmote(definition)

    if definition.isZeroWidth, !segments.isEmpty {
      var baseIndex = segments.index(before: segments.endIndex)
      if case .text(let whitespace) = segments[baseIndex],
        whitespace.allSatisfy(\.isWhitespace)
      {
        guard baseIndex > segments.startIndex else {
          segments.append(.emote(EmoteOccurrence(base: definition)))
          return
        }
        baseIndex = segments.index(before: baseIndex)
      }

      if case .emote(let occurrence) = segments[baseIndex] {
        let afterBase = segments.index(after: baseIndex)
        if afterBase < segments.endIndex {
          segments.removeSubrange(afterBase..<segments.endIndex)
        }
        segments[baseIndex] = .emote(
          EmoteOccurrence(base: occurrence.base, overlays: occurrence.overlays + [definition])
        )
        return
      }
    }

    segments.append(.emote(EmoteOccurrence(base: definition)))
  }

  mutating func appendCheermote(_ cheermote: ChatCheermoteOccurrence) {
    recordInlineEmote(cheermote.definition)
    segments.append(.cheermote(cheermote))
  }

  mutating func appendLink(text: String, url: URL) {
    segments.append(.link(text: text, url: url))
    if seenLinks.insert(url).inserted {
      links.append(url)
    }
  }

  private mutating func recordInlineEmote(_ definition: EmoteDefinition) {
    if seenInlineEmotes.insert(definition).inserted {
      inlineEmoteDefinitions.append(definition)
    }
  }
}

struct ChatMessageParser: Sendable {
  private static let nonWhitespaceRegex = /\S+/
  private static let mentionPrefixRegex = /@([A-Za-z0-9_]+)/
  private static let sharedLinkDetector = Mutex<NSDataDetector?>(
    try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
  )

  @concurrent
  static func parseBatch(
    sources: [IncomingChatMessage],
    emoteCatalog: ChannelEmoteCatalog,
    cheermoteCatalog: ChannelCheermoteCatalog
  ) async -> [ChatMessage] {
    let parser = ChatMessageParser()
    let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
    var results: [ChatMessage] = []
    results.reserveCapacity(sources.count)

    for source in sources {
      guard !Task.isCancelled else { return [] }
      results.append(
        ChatMessage(
          source: source,
          catalog: emoteCatalog,
          cheermotes: cheermoteCatalog,
          parser: parser,
          linkDetector: detector
        )
      )
    }

    return results
  }

  func parse(
    source: IncomingChatMessage,
    emoteCatalog: ChannelEmoteCatalog,
    cheermoteCatalog: ChannelCheermoteCatalog,
    linkDetector: NSDataDetector? = nil
  ) -> ParsedChatMessageContent {
    var fragments = stripLeadingReplyMention(from: source.emoteFragments, reply: source.reply)
    let gigantifiedEmote = extractGigantifiedTwitchEmote(for: source.powerUp, from: &fragments)

    var state = ChatMessageParseState(
      remainingBits: cheermoteCatalog.isEmpty ? 0 : max(source.bits ?? 0, 0),
      emoteCatalog: emoteCatalog,
      cheermoteCatalog: cheermoteCatalog,
      linkDetector: linkDetector
    )
    if let replyLogin = source.reply?.parentUserLogin?.lowercased(), !replyLogin.isEmpty {
      state.mentionedLogins.insert(replyLogin)
    }

    for fragment in fragments {
      switch fragment {
      case .twitchEmote(let name, let id):
        state.appendEmote(.twitch(name: name, id: id))
      case .text(let text):
        parseTextFragment(text, into: &state)
      }
    }

    return ParsedChatMessageContent(
      segments: state.segments,
      inlineEmoteDefinitions: state.inlineEmoteDefinitions,
      gigantifiedEmote: gigantifiedEmote,
      mentionedLogins: state.mentionedLogins,
      links: state.links
    )
  }

  private func parseTextFragment(_ text: String, into state: inout ChatMessageParseState) {
    var cursor = text.startIndex

    for match in text.matches(of: Self.nonWhitespaceRegex) {
      let token = String(text[match.range])

      if state.remainingBits > 0,
        let cheer = state.cheermoteCatalog.match(token: token),
        cheer.bits <= state.remainingBits
      {
        parsePlainSegment(String(text[cursor..<match.range.lowerBound]), into: &state)
        state.remainingBits -= cheer.bits
        state.appendCheermote(
          ChatCheermoteOccurrence(
            definition: cheer.emoteDefinition,
            bits: cheer.bits,
            colorHex: cheer.tier.colorHex
          )
        )
        cursor = match.range.upperBound
      } else if let definition = state.emoteCatalog.definition(named: token) {
        parsePlainSegment(String(text[cursor..<match.range.lowerBound]), into: &state)
        state.appendEmote(definition)
        cursor = match.range.upperBound
      }
    }

    if cursor < text.endIndex {
      parsePlainSegment(String(text[cursor...]), into: &state)
    }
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
    if lastIndex > 0, lastIndex == fragments.count,
      case .text(let previous) = fragments[lastIndex - 1]
    {
      let trimmed = previous.replacing(/\s+$/, with: "")
      if trimmed.isEmpty {
        fragments.remove(at: lastIndex - 1)
      } else {
        fragments[lastIndex - 1] = .text(trimmed)
      }
    }

    return .twitch(name: name, id: id)
  }

  private func parsePlainSegment(_ text: String, into state: inout ChatMessageParseState) {
    guard !text.isEmpty else { return }

    let detectedLinks = detectLinks(in: text, using: state.linkDetector)
    guard !detectedLinks.isEmpty else {
      parseMentions(in: text[...], into: &state)
      return
    }

    var cursor = text.startIndex
    for match in detectedLinks where match.range.lowerBound >= cursor {
      if cursor < match.range.lowerBound {
        parseMentions(in: text[cursor..<match.range.lowerBound], into: &state)
      }
      state.appendLink(text: String(text[match.range]), url: match.url)
      cursor = match.range.upperBound
    }

    if cursor < text.endIndex {
      parseMentions(in: text[cursor...], into: &state)
    }
  }

  private func parseMentions(in text: Substring, into state: inout ChatMessageParseState) {
    var cursor = text.startIndex

    for tokenMatch in text.matches(of: Self.nonWhitespaceRegex) {
      let token = text[tokenMatch.range]
      guard let mention = token.prefixMatch(of: Self.mentionPrefixRegex),
        mention.1.count <= 25
      else { continue }

      state.appendPlainText(text[cursor..<mention.range.lowerBound])
      state.mentionedLogins.insert(mention.1.lowercased())
      state.segments.append(.mention(String(text[mention.range])))
      cursor = mention.range.upperBound
    }

    state.appendPlainText(text[cursor...])
  }

  private func stripLeadingReplyMention(
    from fragments: [EmoteSourceFragment],
    reply: ChatReplyContext?
  ) -> [EmoteSourceFragment] {
    guard let reply, case .text(let leadingText) = fragments.first else { return fragments }

    let candidates = [reply.parentUserLogin, reply.parentDisplayName]
      .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty }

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

      if !updated.isEmpty { return updated }
    }

    return fragments
  }

  private func detectLinks(
    in text: String,
    using localDetector: NSDataDetector?
  ) -> [(range: Range<String.Index>, url: URL)] {
    guard text.contains(".") || text.contains("://") else { return [] }

    if let localDetector {
      return Self.matchLinks(in: text, using: localDetector)
    }

    return Self.sharedLinkDetector.withLock { detector in
      guard let detector else { return [] }
      return Self.matchLinks(in: text, using: detector)
    }
  }

  private static func matchLinks(
    in text: String,
    using detector: NSDataDetector
  ) -> [(range: Range<String.Index>, url: URL)] {
    let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
    return detector.matches(in: text, options: [], range: nsRange).compactMap { match in
      guard let url = match.url,
        let scheme = url.scheme?.lowercased(),
        scheme == "http" || scheme == "https",
        let range = Range(match.range, in: text)
      else { return nil }

      return (range: range, url: url)
    }
  }
}
