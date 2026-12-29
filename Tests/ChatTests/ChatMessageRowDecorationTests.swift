import Emotes
import SwiftUI
import Testing

@testable import Chat

@Suite
struct ChatMessageRowDecorationTests {
  private let parser = ChatMessageParser()

  @Test(
    "Row accent priority orders reply target, self-mention, highlight, then first-time chatter"
  )
  func rowAccentPriorityOrder() {
    let source = makeSource(isFirstMessage: true, highlight: .highlightedMessage, bits: 100)
    let message = makeChatMessage(source)

    let replyTarget = ChatMessageRowDecoration(
      message: message,
      isMentioningCurrentUser: true,
      isReplyTarget: true
    )
    let selfMention = ChatMessageRowDecoration(
      message: message,
      isMentioningCurrentUser: true,
      isReplyTarget: false
    )
    let highlightedAndFirst = ChatMessageRowDecoration(
      message: message,
      isMentioningCurrentUser: false,
      isReplyTarget: false
    )

    #expect(replyTarget.accentColor == .accentColor)
    #expect(selfMention.accentColor == .red)
    #expect(highlightedAndFirst.accentColor == .purple)
  }

  @Test("Returning chatter shows callout without tinting row background")
  func returningChatterHasNoRowTint() {
    let message = makeChatMessage(makeSource(isReturningChatter: true))
    let decoration = ChatMessageRowDecoration(
      message: message,
      isMentioningCurrentUser: false,
      isReplyTarget: false
    )

    #expect(decoration.callouts.map(\.id) == ["returning-chatter"])
    #expect(decoration.accentColor == nil)
    #expect(decoration.backgroundColor == .clear)
  }

  @Test("Accessibility text formats action messages without colon and includes callouts")
  func accessibilityTextFormatsActions() {
    let actionMessage = makeChatMessage(
      makeSource(rawText: "waves", isAction: true, isFirstMessage: true)
    )
    let decoration = ChatMessageRowDecoration(
      message: actionMessage,
      isMentioningCurrentUser: false,
      isReplyTarget: false
    )

    let spoken = decoration.accessibilityText(for: actionMessage)
    #expect(spoken.contains("Tester waves"))
    #expect(!spoken.contains("Tester: waves"))
  }

  private func makeChatMessage(_ source: IncomingChatMessage) -> ChatMessage {
    ChatMessage(
      source: source,
      catalog: ChannelEmoteCatalog(channelID: "channel-1", isReady: true),
      parser: parser
    )
  }

  private func makeSource(
    rawText: String = "hello",
    isAction: Bool = false,
    isFirstMessage: Bool = false,
    isReturningChatter: Bool = false,
    highlight: ChatMessageHighlight? = nil,
    bits: Int? = nil
  ) -> IncomingChatMessage {
    IncomingChatMessage(
      id: "msg-1",
      channelID: "channel-1",
      authorID: "user-1",
      authorLogin: "tester",
      authorDisplayName: "Tester",
      authorColorHex: nil,
      badges: [],
      sentAt: nil,
      rawText: rawText,
      isAction: isAction,
      twitchEmotes: [],
      reply: nil,
      isFirstMessage: isFirstMessage,
      isReturningChatter: isReturningChatter,
      highlight: highlight,
      powerUp: nil,
      bits: bits,
      sharedOrigin: nil
    )
  }
}
