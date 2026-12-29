import Foundation
import Shared
import Twitch
import TwitchSession

@MainActor
final class ChatCheermoteStore {
  var onUpdate: ((ChannelCheermoteCatalog) -> Void)? {
    didSet {
      cache.onLoad = onUpdate.map { callback in
        { _, catalog in callback(catalog) }
      }
    }
  }

  private let cache = KeyedResourceCache<String, ChannelCheermoteCatalog>()

  func catalog(for channelID: String) -> ChannelCheermoteCatalog {
    cache.value(for: channelID) ?? ChannelCheermoteCatalog(channelID: channelID)
  }

  func apply(context: TwitchClientStore.Context?) {
    cache.setLoader(
      context.map { context in
        { channelID in
          let cheermotes = try await context.client.helix(
            for: .getCheermotes(broadcasterID: channelID)
          ).value
          return ChannelCheermoteCatalog(
            channelID: channelID,
            cheermotes: cheermotes.map(ChatCheermote.init(cheermote:)),
            isComplete: true
          )
        }
      }
    )
  }

  func ensureLoaded(channelID: String) {
    guard !channelID.isEmpty else { return }

    cache.ensureLoaded(for: channelID)
  }
}
