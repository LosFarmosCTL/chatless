import Emotes
import Foundation
import Testing
import Twitch
import TwitchIRC

@testable import Chat

@Suite
struct ChatMessageParserTests {
  private let parser = ChatMessageParser()
  private let cheermotes = makeSampleCheermoteCatalog()

  @Test("Cheermote matching strictly respects reported Bits budget")
  func cheermoteBudgetEnforced() {
    let source = makeMessage(rawText: "Cheer1 Cheer10000", bits: 1)
    let content = parser.parse(
      source: source,
      emoteCatalog: ChannelEmoteCatalog(channelID: "channel-1"),
      cheermoteCatalog: cheermotes
    )

    #expect(content.segments.count == 2)
    guard case .cheermote(let cheer) = content.segments[0] else {
      Issue.record("Expected Cheer1 to parse as a cheermote")
      return
    }
    #expect(cheer.bits == 1)
    #expect(content.segments[1] == .text(" Cheer10000"))
  }

  @Test("Paid cheermote wins over same-named third-party emote when Bits are present")
  func paidCheermoteWinsOverThirdPartyEmote() {
    let fakeCheer = makeThirdPartyEmote(name: "Cheer100")
    let catalog = ChannelEmoteCatalog(
      channelID: "channel-1",
      definitionsByName: ["Cheer100": fakeCheer],
      isReady: true
    )

    let paid = parser.parse(
      source: makeMessage(rawText: "Cheer100", bits: 100),
      emoteCatalog: catalog,
      cheermoteCatalog: cheermotes
    )
    let unpaid = parser.parse(
      source: makeMessage(rawText: "Cheer100", bits: nil),
      emoteCatalog: catalog,
      cheermoteCatalog: cheermotes
    )

    if case .cheermote(let cheer) = paid.segments.first {
      #expect(cheer.bits == 100)
    } else {
      Issue.record("Expected paid Cheer100 to resolve as cheermote")
    }

    #expect(unpaid.segments == [.emote(EmoteOccurrence(base: fakeCheer))])
  }

  @Test("Gigantified power-up enlarges last native Twitch emote rather than third-party emote")
  func gigantifiedSelectsTwitchEmote() throws {
    let kekw = makeThirdPartyEmote(name: "KEKW")
    let catalog = ChannelEmoteCatalog(
      channelID: "channel-1",
      definitionsByName: ["KEKW": kekw],
      isReady: true
    )
    let kappa = Twitch.ChatEmote(
      id: "25",
      name: "Kappa",
      range: try #require(MessageTextRange(unicodeScalarOffsets: 0..<5))
    )

    let content = parser.parse(
      source: makeMessage(
        rawText: "Kappa KEKW",
        twitchEmotes: [kappa],
        powerUp: .gigantifiedEmote
      ),
      emoteCatalog: catalog,
      cheermoteCatalog: ChannelCheermoteCatalog(channelID: "channel-1")
    )

    #expect(content.gigantifiedEmote?.name == "Kappa")
    #expect(content.gigantifiedEmote?.id == EmoteID(provider: .twitch, value: "25"))
    #expect(content.segments == [.text(" "), .emote(EmoteOccurrence(base: kekw))])
  }

  @Test("Zero-width third-party emote overlays preceding Twitch emote and removes gap")
  func zeroWidthOverlaysPrecedingEmote() throws {
    let hat = makeThirdPartyEmote(name: "cvHazmat", isZeroWidth: true)
    let catalog = ChannelEmoteCatalog(
      channelID: "channel-1",
      definitionsByName: ["cvHazmat": hat],
      isReady: true
    )
    let kappa = Twitch.ChatEmote(
      id: "25",
      name: "Kappa",
      range: try #require(MessageTextRange(unicodeScalarOffsets: 0..<5))
    )

    let content = parser.parse(
      source: makeMessage(rawText: "Kappa cvHazmat hi", twitchEmotes: [kappa]),
      emoteCatalog: catalog,
      cheermoteCatalog: ChannelCheermoteCatalog(channelID: "channel-1")
    )

    let expectedBase = EmoteDefinition.twitch(name: "Kappa", id: "25")
    #expect(
      content.segments == [
        .emote(EmoteOccurrence(base: expectedBase, overlays: [hat])),
        .text(" hi"),
      ]
    )
    #expect(content.inlineEmoteDefinitions == [expectedBase, hat])
  }

  @Test("Reply prefix is stripped from body while preserving parent mention")
  func replyPrefixStrippedPreservesMention() {
    let reply = ChatReplyContext(
      parentMessageID: "parent-1",
      parentUserLogin: "alice",
      parentDisplayName: "Alice",
      parentMessageBody: "hi"
    )

    let content = parser.parse(
      source: makeMessage(rawText: "@Alice hello back", reply: reply),
      emoteCatalog: ChannelEmoteCatalog(channelID: "channel-1"),
      cheermoteCatalog: ChannelCheermoteCatalog(channelID: "channel-1")
    )

    #expect(content.segments == [.text("hello back")])
    #expect(content.mentionedLogins == ["alice"])
  }

  @Test("Mentions preserve trailing punctuation and enforce 25-character login limit")
  func mentionsHandlePunctuationAndLimit() {
    let tooLong = "@" + String(repeating: "a", count: 26)
    let content = parser.parse(
      source: makeMessage(rawText: "hey @Alice, foo@bar \(tooLong)"),
      emoteCatalog: ChannelEmoteCatalog(channelID: "channel-1"),
      cheermoteCatalog: ChannelCheermoteCatalog(channelID: "channel-1")
    )

    #expect(
      content.segments == [
        .text("hey "),
        .mention("@Alice"),
        .text(", foo@bar \(tooLong)"),
      ]
    )
    #expect(content.mentionedLogins == ["alice"])
  }

  @Test("Links detect HTTP URLs, deduplicate them, and ignore non-HTTP schemes")
  func linksDetectAndDeduplicateHTTP() throws {
    let url = try #require(URL(string: "https://twitch.tv/chatless"))
    let content = parser.parse(
      source: makeMessage(
        rawText: "visit https://twitch.tv/chatless and https://twitch.tv/chatless or mailto:a@b.com"
      ),
      emoteCatalog: ChannelEmoteCatalog(channelID: "channel-1"),
      cheermoteCatalog: ChannelCheermoteCatalog(channelID: "channel-1")
    )

    #expect(content.links == [url])
    #expect(
      content.segments.contains(.link(text: "https://twitch.tv/chatless", url: url))
    )
  }

  @Test("Batch parsing off MainActor matches single-message parsing and preserves order")
  func batchParsingMatchesSingleMessage() async {
    let sources = [
      makeMessage(id: "1", rawText: "hello @bob https://example.com"),
      makeMessage(id: "2", rawText: "Cheer100 hype", bits: 100),
    ]
    let catalog = ChannelEmoteCatalog(channelID: "channel-1", isReady: true)

    let batch = await ChatMessageParser.parseBatch(
      sources: sources,
      emoteCatalog: catalog,
      cheermoteCatalog: cheermotes
    )

    let single = sources.map {
      ChatMessage(source: $0, catalog: catalog, cheermotes: cheermotes, parser: parser)
    }

    #expect(batch == single)
  }

  private func makeThirdPartyEmote(
    name: String,
    isZeroWidth: Bool = false
  ) -> EmoteDefinition {
    EmoteDefinition(
      id: EmoteID(provider: .sevenTV, value: name),
      name: name,
      variants: [
        EmoteAssetVariant(
          url: URL(string: "https://cdn.7tv.app/emote/\(name)/2x.webp")!,
          pixelWidth: 64,
          pixelHeight: 64
        )
      ],
      isZeroWidth: isZeroWidth
    )
  }

  private func makeMessage(
    id: String = "msg-1",
    rawText: String,
    twitchEmotes: [Twitch.ChatEmote] = [],
    reply: ChatReplyContext? = nil,
    powerUp: ChatMessagePowerUp? = nil,
    bits: Int? = nil
  ) -> IncomingChatMessage {
    IncomingChatMessage(
      id: id,
      channelID: "channel-1",
      authorID: "user-1",
      authorLogin: "tester",
      authorDisplayName: "Tester",
      authorColorHex: nil,
      badges: [],
      sentAt: nil,
      rawText: rawText,
      isAction: false,
      twitchEmotes: twitchEmotes,
      reply: reply,
      isFirstMessage: false,
      isReturningChatter: false,
      highlight: nil,
      powerUp: powerUp,
      bits: bits,
      sharedOrigin: nil
    )
  }
}
