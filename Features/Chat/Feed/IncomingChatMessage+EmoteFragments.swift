import Emotes

extension IncomingChatMessage {
  var emoteFragments: [EmoteSourceFragment] {
    var fragments: [EmoteSourceFragment] = []
    var cursor = rawText.startIndex

    for emote in twitchEmotes {
      guard let range = emote.range.stringRange(in: rawText), range.lowerBound >= cursor else {
        continue
      }

      if cursor < range.lowerBound {
        fragments.append(.text(String(rawText[cursor..<range.lowerBound])))
      }

      fragments.append(.twitchEmote(name: emote.name, id: emote.id))
      cursor = range.upperBound
    }

    if cursor < rawText.endIndex {
      fragments.append(.text(String(rawText[cursor...])))
    }

    return fragments
  }
}
