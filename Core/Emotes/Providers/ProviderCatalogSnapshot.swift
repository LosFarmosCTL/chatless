import Foundation

struct ProviderCatalogSnapshot: Sendable {
  let key: EmoteCatalogKey
  let definitions: [EmoteDefinition]
  let fetchedAt: Date
  let liveSubscriptions: [EmoteLiveSubscription]

  init(
    key: EmoteCatalogKey,
    definitions: [EmoteDefinition],
    fetchedAt: Date,
    liveSubscriptions: [EmoteLiveSubscription] = []
  ) {
    self.key = key
    self.definitions = definitions
    self.fetchedAt = fetchedAt
    self.liveSubscriptions = liveSubscriptions
  }
}
