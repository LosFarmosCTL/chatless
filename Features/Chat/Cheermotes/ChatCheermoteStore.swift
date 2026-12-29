import Foundation
import Shared
import Twitch
import TwitchSession

@MainActor
final class ChatCheermoteStore {
  var onUpdate: ((ChannelCheermoteCatalog) -> Void)?

  private var context: TwitchClientStore.Context?
  private var requestedChannelIDs: Set<String> = []
  private var catalogs: [String: ChannelCheermoteCatalog] = [:]
  private let loads = KeyedLoadCoordinator<String>()

  func catalog(for channelID: String) -> ChannelCheermoteCatalog {
    catalogs[channelID] ?? ChannelCheermoteCatalog(channelID: channelID)
  }

  func apply(context: TwitchClientStore.Context?) {
    guard self.context?.id != context?.id else { return }

    loads.reset()
    self.context = context

    guard context != nil else { return }

    for id in requestedChannelIDs {
      ensureLoaded(channelID: id)
    }
  }

  func ensureLoaded(channelID: String) {
    guard !channelID.isEmpty else { return }

    requestedChannelIDs.insert(channelID)
    guard catalogs[channelID]?.isComplete != true, let currentContext = context else { return }

    loads.start(for: channelID) { [weak self] in
      await self?.loadCheermotes(for: channelID, context: currentContext) ?? true
    }
  }

  private func loadCheermotes(
    for channelID: String,
    context currentContext: TwitchClientStore.Context
  ) async -> Bool {
    do {
      let cheermotes = try await currentContext.client.helix(
        for: .getCheermotes(broadcasterID: channelID)
      ).value
      guard !Task.isCancelled, context?.id == currentContext.id else { return true }

      let catalog = ChannelCheermoteCatalog(
        channelID: channelID,
        cheermotes: cheermotes.map(ChatCheermote.init(cheermote:)),
        isComplete: true
      )
      if catalogs[channelID] != catalog {
        catalogs[channelID] = catalog
        onUpdate?(catalog)
      }
      return true
    } catch {
      return false
    }
  }
}
