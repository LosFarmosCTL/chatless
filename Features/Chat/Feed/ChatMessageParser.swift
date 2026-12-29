import Emotes
import Foundation

@MainActor
struct ChatMessageParser {
  private struct ParseState {
    var segments: [ChatMessageSegment] = []
    var mentionedLogins: Set<String> = []
    var links: [URL] = []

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
  }

  private static let nonWhitespaceRegex = /\S+/
  private static let mentionPrefixRegex = /@([A-Za-z0-9_]+)/
  private static let linkDetector = try? NSDataDetector(
    types: NSTextCheckingResult.CheckingType.link.rawValue
  )

  private let emoteParser = EmoteMessageParser()

  func parse(
    source: IncomingChatMessage,
    emoteCatalog: ChannelEmoteCatalog,
    cheermoteCatalog: ChannelCheermoteCatalog
  ) -> ParsedChatMessageContent {
    var fragments = stripLeadingReplyMention(from: source.emoteFragments, reply: source.reply)
    let gigantifiedEmote = extractGigantifiedTwitchEmote(for: source.powerUp, from: &fragments)

    var state = ParseState()
    if let replyLogin = source.reply?.parentUserLogin?.lowercased(), !replyLogin.isEmpty {
      state.mentionedLogins.insert(replyLogin)
    }

    let remainingBits = cheermoteCatalog.isEmpty ? 0 : max(source.bits ?? 0, 0)
    if remainingBits > 0 {
      parseFragmentsWithCheermotes(
        fragments,
        remainingBits: remainingBits,
        emoteCatalog: emoteCatalog,
        cheermoteCatalog: cheermoteCatalog,
        into: &state
      )
    } else {
      appendEmoteFragments(fragments, emoteCatalog: emoteCatalog, into: &state)
    }

    var seenLinks: Set<URL> = []
    let uniqueLinks = state.links.filter { seenLinks.insert($0).inserted }

    return ParsedChatMessageContent(
      segments: state.segments,
      inlineEmoteDefinitions: collectInlineDefinitions(from: state.segments),
      gigantifiedEmote: gigantifiedEmote,
      mentionedLogins: state.mentionedLogins,
      links: uniqueLinks
    )
  }

  private func parseFragmentsWithCheermotes(
    _ fragments: [EmoteSourceFragment],
    remainingBits: Int,
    emoteCatalog: ChannelEmoteCatalog,
    cheermoteCatalog: ChannelCheermoteCatalog,
    into state: inout ParseState
  ) {
    var remainingBits = remainingBits
    var pending: [EmoteSourceFragment] = []

    for fragment in fragments {
      switch fragment {
      case .twitchEmote:
        pending.append(fragment)
      case .text(let text):
        var cursor = text.startIndex
        for match in text.matches(of: Self.nonWhitespaceRegex) {
          guard remainingBits > 0 else { break }
          let token = String(text[match.range])
          guard let cheer = cheermoteCatalog.match(token: token), cheer.bits <= remainingBits else {
            continue
          }

          if cursor < match.range.lowerBound {
            pending.append(.text(String(text[cursor..<match.range.lowerBound])))
          }
          flush(&pending, emoteCatalog: emoteCatalog, into: &state)
          remainingBits -= cheer.bits
          state.segments.append(
            .cheermote(
              ChatCheermoteOccurrence(
                definition: cheer.emoteDefinition,
                bits: cheer.bits,
                colorHex: cheer.tier.colorHex,
                rawText: token
              )
            )
          )
          cursor = match.range.upperBound
        }

        if cursor < text.endIndex {
          pending.append(.text(String(text[cursor...])))
        }
      }
    }

    flush(&pending, emoteCatalog: emoteCatalog, into: &state)
  }

  private func flush(
    _ pending: inout [EmoteSourceFragment],
    emoteCatalog: ChannelEmoteCatalog,
    into state: inout ParseState
  ) {
    guard !pending.isEmpty else { return }
    appendEmoteFragments(pending, emoteCatalog: emoteCatalog, into: &state)
    pending.removeAll(keepingCapacity: true)
  }

  private func appendEmoteFragments(
    _ fragments: [EmoteSourceFragment],
    emoteCatalog: ChannelEmoteCatalog,
    into state: inout ParseState
  ) {
    let parsed = emoteParser.parse(fragments: fragments, catalog: emoteCatalog)
    for segment in parsed.segments {
      switch segment {
      case .emote(let occurrence):
        state.segments.append(.emote(occurrence))
      case .text(let value):
        parseTextSegment(value, into: &state)
      }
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

    return EmoteMessageParser.twitchDefinition(name: name, id: id)
  }

  private func parseTextSegment(_ text: String, into state: inout ParseState) {
    let detectedLinks = detectLinks(in: text)
    guard !detectedLinks.isEmpty else {
      parseMentions(in: text[...], into: &state)
      return
    }

    var cursor = text.startIndex
    for match in detectedLinks where match.range.lowerBound >= cursor {
      if cursor < match.range.lowerBound {
        parseMentions(in: text[cursor..<match.range.lowerBound], into: &state)
      }
      state.segments.append(.link(text: String(text[match.range]), url: match.url))
      state.links.append(match.url)
      cursor = match.range.upperBound
    }

    if cursor < text.endIndex {
      parseMentions(in: text[cursor...], into: &state)
    }
  }

  private func parseMentions(in text: Substring, into state: inout ParseState) {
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

  private func collectInlineDefinitions(from segments: [ChatMessageSegment]) -> [EmoteDefinition] {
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

  private func detectLinks(in text: String) -> [(range: Range<String.Index>, url: URL)] {
    guard text.contains(".") || text.contains("://"),
      let detector = Self.linkDetector
    else { return [] }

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
