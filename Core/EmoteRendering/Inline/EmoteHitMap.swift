import Emotes
import Foundation

@MainActor
final class EmoteHitMap {
  private let storage = InlineHitMap<EmoteDefinition>()

  func replaceRegionsIfNeeded(_ newRegions: [InlineHitRegion<EmoteDefinition>]) {
    storage.replaceRegions(newRegions)
  }

  func exactEmote(at point: CGPoint) -> EmoteDefinition? {
    storage.exactValue(at: point)
  }

  func emote(at point: CGPoint) -> EmoteDefinition? {
    storage.value(at: point, padding: 6)
  }
}
