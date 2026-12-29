import Foundation
import Shared
import Twitch
import TwitchSession

@MainActor
final class ChatCheermoteStore {
  var onUpdate: ((ChannelCheermoteCatalog) -> Void)?

  private var context: TwitchClientStore.Context?
  private var savedChannelIDs: Set<String> = []
  private var catalogs: [String: ChannelCheermoteCatalog] = [:]
  private var fetchedAt: [String: Date] = [:]
  private let loads = KeyedLoadCoordinator<String>()

  private static let cacheTTL: TimeInterval = 6 * 60 * 60

  func catalog(for channelID: String) -> ChannelCheermoteCatalog {
    catalogs[channelID] ?? ChannelCheermoteCatalog(channelID: channelID)
  }

  func syncChannels(_ ids: Set<String>) {
    savedChannelIDs = ids
    loads.prune(keeping: ids)

    let staleKeys = Set(catalogs.keys)
      .union(fetchedAt.keys)
      .subtracting(ids)
    for id in staleKeys {
      catalogs[id] = nil
      fetchedAt[id] = nil
    }

    for id in ids {
      ensureLoaded(for: id)
    }
  }

  func apply(context: TwitchClientStore.Context?) {
    guard self.context?.id != context?.id else { return }

    loads.reset()
    self.context = context

    guard context != nil else { return }

    for id in savedChannelIDs {
      ensureLoaded(for: id)
    }
  }

  private func ensureLoaded(for channelID: String) {
    guard let currentContext = context else { return }
    if let lastFetched = fetchedAt[channelID],
      Date.now.timeIntervalSince(lastFetched) < Self.cacheTTL,
      catalogs[channelID] != nil
    {
      return
    }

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

      install(cheermotes.map(ChatCheermote.init(cheermote:)), for: channelID, fetchedAt: .now)
      return true
    } catch {
      return false
    }
  }

  private func install(
    _ cheermotes: [ChatCheermote],
    for channelID: String,
    fetchedAt: Date
  ) {
    self.fetchedAt[channelID] = fetchedAt
    let catalog = ChannelCheermoteCatalog(
      channelID: channelID,
      cheermotes: cheermotes,
      isComplete: true
    )

    if catalogs[channelID]?.cheermotesByPrefix != catalog.cheermotesByPrefix
      || catalogs[channelID]?.isComplete != catalog.isComplete
    {
      catalogs[channelID] = catalog
      onUpdate?(catalog)
    }
  }
}
