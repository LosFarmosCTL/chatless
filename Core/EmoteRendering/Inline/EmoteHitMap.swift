import Emotes
import Foundation

@MainActor
final class EmoteHitMap {
  private let storage = InlineHitMap<EmoteDefinition>()

  func replaceRegionsIfNeeded(_ newRegions: [EmoteHitRegion]) {
    storage.replaceRegions(
      newRegions.map { InlineHitRegion(value: $0.definition, rect: $0.rect) }
    )
  }

  func exactEmote(at point: CGPoint) -> EmoteDefinition? {
    storage.exactValue(at: point)
  }

  func emote(at point: CGPoint) -> EmoteDefinition? {
    storage.value(at: point, padding: 6)
  }
}
