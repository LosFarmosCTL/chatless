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
    isReplyTarget: Bool = false,
    sharedChannelName: String?
  ) {
    let source = message.source
    self.callouts = Self.makeCallouts(source: source, sharedChannelName: sharedChannelName)

    let styling = Self.resolveRowStyling(
      source: source,
      isMentioningCurrentUser: isMentioningCurrentUser,
      isReplyTarget: isReplyTarget
    )
    self.accentColor = styling.accent
    self.backgroundColor = styling.background
  }

  private static func makeCallouts(
    source: IncomingChatMessage,
    sharedChannelName: String?
  ) -> [CalloutItem] {
    var items: [CalloutItem] = []

    if let shared = sharedChatCallout(source.sharedOrigin, channelName: sharedChannelName) {
      items.append(shared)
    }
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

  private static func sharedChatCallout(
    _ sharedOrigin: ChatSharedOrigin?,
    channelName: String?
  ) -> CalloutItem? {
    guard let sharedOrigin else { return nil }

    let resolvedName = [sharedOrigin.channelDisplayName, sharedOrigin.channelLogin, channelName]
      .compactMap { $0 }
      .first { !$0.isEmpty }

    let label: LocalizedStringResource =
      switch (resolvedName, sharedOrigin.isSourceOnly) {
      case (let name?, true):
        "Shared Chat · \(name) · Source Only"
      case (let name?, false):
        "Shared Chat · \(name)"
      case (nil, true):
        "Shared Chat · Source Only"
      case (nil, false):
        "Shared Chat"
      }

    return CalloutItem(
      id: "shared-chat",
      systemImage: "bubble.left.and.bubble.right",
      label: label,
      tint: .secondary
    )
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
    if source.sharedOrigin != nil {
      return (.secondary.opacity(0.45), .clear)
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
