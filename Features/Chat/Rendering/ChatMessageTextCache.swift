import EmoteRendering
import Emotes
import Shared
import SwiftUI

@MainActor
final class ChatMessageTextCache {
  struct Style: Equatable {
    let emoteHeight: CGFloat
    let badgeSize: CGFloat
    let showTimestamps: Bool
    let displayScale: CGFloat
    let colorScheme: ColorScheme
    let currentUserLogin: String?
    let locale: Locale
    let timeZone: TimeZone
  }

  private struct Key: Equatable {
    let message: ChatMessage
    let badges: [ResolvedChatBadge]
    let sharedAvatarURL: URL?
    let layout: EmoteTextLayout
    let style: Style
  }

  private var cachedKey: Key?
  private var cachedText = Text(verbatim: "")

  func text(
    message: ChatMessage,
    badges: [ResolvedChatBadge],
    sharedAvatarURL: URL?,
    emotes: EmoteTextRenderSnapshot,
    style: Style
  ) -> Text {
    let key = Key(
      message: message,
      badges: badges,
      sharedAvatarURL: sharedAvatarURL,
      layout: emotes.layout,
      style: style
    )

    guard cachedKey != key else { return cachedText }

    cachedKey = key

    let authorColor =
      message.authorColorHex.flatMap {
        Color.readableColor(hex: $0, colorScheme: style.colorScheme)
      } ?? .secondary

    var result = prefixText(for: key, authorColor: authorColor)

    for segment in message.content.segments {
      let next = segmentText(
        segment,
        message: message,
        emotes: emotes,
        authorColor: authorColor,
        style: style
      )
      result = Text("\(result)\(next)")
    }

    cachedText = result
    return result
  }

  private func prefixText(for key: Key, authorColor: Color) -> Text {
    var result = Text(verbatim: "")

    if key.style.showTimestamps, let timestamp = key.message.source.sentAt {
      let format = Date.FormatStyle(
        date: .omitted,
        time: .shortened,
        locale: key.style.locale,
        timeZone: key.style.timeZone
      )
      var time = AttributedString(timestamp.formatted(format) + " ")
      time.font = .caption.monospacedDigit()
      time.foregroundColor = .secondary
      result = Text(time)
    }

    if key.message.source.sharedOrigin != nil {
      let placeholder = Image(
        size: CGSize(width: key.style.badgeSize, height: key.style.badgeSize),
        label: Text("Shared Chat")
      ) { _ in }
      let avatarText = Text(placeholder)
        .customAttribute(ChatSharedAvatarTextAttribute(url: key.sharedAvatarURL))
      let separator = Text(verbatim: key.badges.isEmpty ? " " : "\u{2009}")
      result = Text("\(result)\(avatarText)")
      result = Text("\(result)\(separator)")
    }

    if !key.badges.isEmpty {
      for (index, badge) in key.badges.enumerated() {
        let placeholder = Image(
          size: CGSize(width: key.style.badgeSize, height: key.style.badgeSize),
          label: Text(badge.definition.title)
        ) { _ in }
        let badgeURL = badge.definition.imageURL(for: key.style.displayScale)
        let badgeText = Text(placeholder)
          .customAttribute(ChatBadgeTextAttribute(badge: badge, url: badgeURL))
        let separator = Text(verbatim: index + 1 < key.badges.count ? "\u{2009}" : " ")
        result = Text("\(result)\(badgeText)")
        result = Text("\(result)\(separator)")
      }
    }

    let author = authorAttributedString(for: key.message, color: authorColor)
    return Text("\(result)\(Text(author))")
  }

  private func authorAttributedString(
    for message: ChatMessage,
    color: Color
  ) -> AttributedString {
    var display = AttributedString(message.author)
    display.font = .body.bold()
    display.foregroundColor = color

    if let suffix = message.localizedLoginSuffix {
      var localized = AttributedString(suffix)
      localized.font = .body
      localized.foregroundColor = color.opacity(0.75)
      display += localized
    }

    let separatorText = message.source.isAction ? " " : ": "
    var separator = AttributedString(separatorText)
    separator.font = .body.bold()
    separator.foregroundColor = color

    return display + separator
  }

  private func segmentText(
    _ segment: ChatMessageSegment,
    message: ChatMessage,
    emotes: EmoteTextRenderSnapshot,
    authorColor: Color,
    style: Style
  ) -> Text {
    let isAction = message.source.isAction

    switch segment {
    case .text(let value):
      if isAction {
        return Text(value).italic().foregroundStyle(authorColor)
      }
      return Text(value)

    case .emote(let occurrence):
      return emotes.text(for: occurrence)

    case .cheermote(let cheermote):
      let artwork = emotes.text(for: EmoteOccurrence(base: cheermote.definition))
      let bitColor =
        Color.readableColor(hex: cheermote.colorHex, colorScheme: style.colorScheme)
        ?? .purple
      let count = Text(verbatim: "\(cheermote.bits)")
        .bold()
        .foregroundStyle(bitColor)
      return Text("\(artwork)\(count)")

    case .mention(let value):
      let isCurrentUser =
        style.currentUserLogin.map { value.dropFirst().lowercased() == $0 } ?? false
      let styled = Text(value).bold()
      if isCurrentUser {
        return isAction ? styled.italic().foregroundStyle(.tint) : styled.foregroundStyle(.tint)
      }
      if isAction {
        return styled.italic().foregroundStyle(authorColor)
      }
      return styled

    case .link(let value, let url):
      let base = Text(value)
        .foregroundStyle(.tint)
        .underline()
      let styled = isAction ? base.italic() : base
      return styled.customAttribute(ChatLinkTextAttribute(url: url))
    }
  }
}
