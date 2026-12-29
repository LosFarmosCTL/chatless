import SwiftUI

struct ChatMessageRowDecoration {
  struct CalloutItem: Identifiable {
    let id: String
    let systemImage: String
    let label: LocalizedStringResource
    let tint: Color
    let rowAccent: (opacity: Double, priority: Int)?
  }

  let accentColor: Color?
  let backgroundColor: Color
  let callouts: [CalloutItem]

  init(
    message: ChatMessage,
    isMentioningCurrentUser: Bool,
    isReplyTarget: Bool = false
  ) {
    let callouts = Self.makeCallouts(source: message.source)
    self.callouts = callouts

    let styling = Self.resolveRowStyling(
      callouts: callouts,
      isMentioningCurrentUser: isMentioningCurrentUser,
      isReplyTarget: isReplyTarget
    )
    self.accentColor = styling.accent
    self.backgroundColor = styling.background
  }

  func accessibilityText(for message: ChatMessage) -> String {
    var parts: [String] = []

    if let reply = message.source.reply, !reply.parentAuthorName.isEmpty {
      parts.append(String(localized: "Replying to \(reply.parentAuthorName)."))
    }
    for item in callouts {
      parts.append(String(localized: item.label) + ".")
    }
    if message.source.sharedOrigin != nil {
      parts.append(String(localized: "Shared chat."))
    }

    let body =
      message.source.isAction
      ? "\(message.fullAuthorName) \(message.source.rawText)"
      : "\(message.fullAuthorName): \(message.source.rawText)"
    parts.append(body)

    return parts.joined(separator: " ")
  }

  private static func makeCallouts(source: IncomingChatMessage) -> [CalloutItem] {
    var items: [CalloutItem] = []

    if let chatter = chatterStatusCallout(source) {
      items.append(chatter)
    }
    if let highlight = highlightCallout(source.highlight) {
      items.append(highlight)
    }
    if case .messageEffect = source.powerUp {
      items.append(
        CalloutItem(
          id: "message-effect",
          systemImage: "wand.and.stars",
          label: "Message Effect",
          tint: effectAccentColor(for: source.powerUp),
          rowAccent: (opacity: 0.11, priority: 4)
        )
      )
    }
    if let bits = source.bits, bits > 0 {
      items.append(
        CalloutItem(
          id: "bits",
          systemImage: "diamond.fill",
          label: "\(bits) Bits",
          tint: .purple,
          rowAccent: (opacity: 0.07, priority: 1)
        )
      )
    }

    return items
  }

  private static func chatterStatusCallout(_ source: IncomingChatMessage) -> CalloutItem? {
    if source.isFirstMessage {
      return CalloutItem(
        id: "first-message",
        systemImage: "sparkles",
        label: "First Time Chatter",
        tint: .pink,
        rowAccent: (opacity: 0.09, priority: 2)
      )
    }
    if source.isReturningChatter {
      return CalloutItem(
        id: "returning-chatter",
        systemImage: "arrow.uturn.backward.circle",
        label: "Returning Chatter",
        tint: .teal,
        rowAccent: nil
      )
    }
    return nil
  }

  private static func highlightCallout(_ highlight: ChatMessageHighlight?) -> CalloutItem? {
    switch highlight {
    case .highlightedMessage:
      CalloutItem(
        id: "highlighted",
        systemImage: "sparkle",
        label: "Highlighted Message",
        tint: .purple,
        rowAccent: (opacity: 0.12, priority: 5)
      )
    case .subOnlyBypass:
      CalloutItem(
        id: "sub-only-bypass",
        systemImage: "star.circle",
        label: "Sent via Channel Points",
        tint: .indigo,
        rowAccent: (opacity: 0.08, priority: 3)
      )
    case .customReward:
      CalloutItem(
        id: "custom-reward",
        systemImage: "gift",
        label: "Channel Points Redemption",
        tint: .indigo,
        rowAccent: (opacity: 0.08, priority: 3)
      )
    case nil:
      nil
    }
  }

  private static func resolveRowStyling(
    callouts: [CalloutItem],
    isMentioningCurrentUser: Bool,
    isReplyTarget: Bool
  ) -> (accent: Color?, background: Color) {
    if isReplyTarget {
      return (.accentColor, .accentColor.opacity(0.12))
    }
    if isMentioningCurrentUser {
      return (.red, .red.opacity(0.11))
    }
    if let best =
      callouts
      .compactMap({ item in item.rowAccent.map { (tint: item.tint, $0.opacity, $0.priority) } })
      .max(by: { $0.2 < $1.2 })
    {
      return (best.tint, best.tint.opacity(best.1))
    }
    return (nil, .clear)
  }

  private static func effectAccentColor(for powerUp: ChatMessagePowerUp?) -> Color {
    guard case .messageEffect(let animationID) = powerUp else { return .purple }

    return switch animationID {
    case "simmer": .orange
    case "rainbow-eclipse": .pink
    case "cosmic-abyss": .indigo
    default: .purple
    }
  }
}
