import Foundation

struct EmoteCatalogKey: Hashable, Sendable {
  let provider: EmoteProvider
  let scope: EmoteCatalogScope

  func affects(_ channel: String) -> Bool {
    switch scope {
    case .global: true
    case .channel(let id): id == channel
    }
  }

  func channels(in savedChannels: Set<String>) -> Set<String> {
    switch scope {
    case .global: savedChannels
    case .channel(let id): [id]
    }
  }
}
