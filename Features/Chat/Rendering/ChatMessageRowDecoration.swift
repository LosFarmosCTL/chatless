import SwiftUI

struct ChatMessageRowDecoration {
  struct CalloutItem: Identifiable {
    let id: String
    let systemImage: String
    let label: LocalizedStringResource
    let tint: Color
  }

  let accentColor: Color?
  let backgroundColor: Color
  let callouts: [CalloutItem]

  init(
    message: ChatMessage,
    isMentioningCurrentUser: Bool,
    isReplyTarget: Bool = false
  ) {
    let source = message.source
    self.callouts = Self.makeCallouts(source: source)

    let styling = Self.resolveRowStyling(
      source: source,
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
          tint: effectAccentColor(for: source.powerUp)
        )
      )
    }
    if let bits = source.bits, bits > 0 {
      items.append(
        CalloutItem(
          id: "bits",
          systemImage: "diamond.fill",
          label: "\(bits) Bits",
          tint: .purple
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
        tint: .pink
      )
    }
    if source.isReturningChatter {
      return CalloutItem(
        id: "returning-chatter",
        systemImage: "arrow.uturn.backward.circle",
        label: "Returning Chatter",
        tint: .teal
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
        tint: .purple
      )
    case .subOnlyBypass:
      CalloutItem(
        id: "sub-only-bypass",
        systemImage: "star.circle",
        label: "Sent via Channel Points",
        tint: .indigo
      )
    case .customReward:
      CalloutItem(
        id: "custom-reward",
        systemImage: "gift",
        label: "Channel Points Redemption",
        tint: .indigo
      )
    case nil:
      nil
    }
  }

  private static func resolveRowStyling(
    source: IncomingChatMessage,
    isMentioningCurrentUser: Bool,
    isReplyTarget: Bool
  ) -> (accent: Color?, background: Color) {
    if isReplyTarget {
      return (.accentColor, .accentColor.opacity(0.12))
    }
    if isMentioningCurrentUser {
      return (.red, .red.opacity(0.11))
    }
    if source.highlight == .highlightedMessage {
      return (.purple, .purple.opacity(0.12))
    }
    if case .messageEffect = source.powerUp {
      let color = effectAccentColor(for: source.powerUp)
      return (color, color.opacity(0.11))
    }
    if source.highlight != nil {
      return (.indigo, .indigo.opacity(0.08))
    }
    if source.isFirstMessage {
      return (.pink, .pink.opacity(0.09))
    }
    if (source.bits ?? 0) > 0 {
      return (.purple, .purple.opacity(0.07))
    }
    return (nil, .clear)
  }

  private static func effectAccentColor(for powerUp: ChatMessagePowerUp?) -> Color {
    guard case .messageEffect(let animationID) = powerUp else { return .purple }

    switch animationID {
    case "simmer":
      return .orange
    case "rainbow-eclipse":
      return .pink
    case "cosmic-abyss":
      return .indigo
    default:
      return .purple
    }
  }
}
