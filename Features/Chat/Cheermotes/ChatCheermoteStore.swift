import Foundation
import Shared
import Twitch
import TwitchSession

private struct CachedCheermoteSnapshot: Codable, Sendable {
  let channelID: String
  let cheermotes: [ChatCheermote]
  let fetchedAt: Date
}

@MainActor
final class ChatCheermoteStore {
  private struct InFlightTask {
    let token: UUID
    let task: Task<Void, Never>
  }

  var onUpdate: ((ChannelCheermoteCatalog) -> Void)?

  private let snapshots = JSONSnapshotStore(
    subdirectory: "ChatCheermotes",
    byteLimit: 8 * 1_024 * 1_024
  )
  private var context: TwitchClientStore.Context?
  private var savedChannelIDs: Set<String> = []
  private var catalogs: [String: ChannelCheermoteCatalog] = [:]
  private var fetchedAt: [String: Date] = [:]
  private var retryAfter: [String: Date] = [:]
  private var diskCheckedChannels: Set<String> = []
  private var inFlight: [String: InFlightTask] = [:]

  private static let cacheTTL: TimeInterval = 6 * 60 * 60
  private static let failureCooldown: TimeInterval = 60

  isolated deinit {
    cancelAllTasks()
  }

  func catalog(for channelID: String) -> ChannelCheermoteCatalog {
    catalogs[channelID] ?? ChannelCheermoteCatalog(channelID: channelID)
  }

  func syncChannels(_ ids: Set<String>) {
    savedChannelIDs = ids

    for id in Set(inFlight.keys).subtracting(ids) {
      inFlight.removeValue(forKey: id)?.task.cancel()
    }
    let staleKeys = Set(catalogs.keys)
      .union(fetchedAt.keys)
      .union(retryAfter.keys)
      .union(diskCheckedChannels)
      .subtracting(ids)
    for id in staleKeys {
      catalogs[id] = nil
      fetchedAt[id] = nil
      retryAfter[id] = nil
      diskCheckedChannels.remove(id)
    }

    for id in ids {
      ensureLoaded(for: id)
    }
  }

  func apply(context: TwitchClientStore.Context?) {
    guard self.context?.id != context?.id else { return }

    cancelAllTasks()
    retryAfter.removeAll()
    self.context = context

    guard context != nil else { return }

    for id in savedChannelIDs {
      ensureLoaded(for: id)
    }
  }

  private func ensureLoaded(for channelID: String) {
    guard inFlight[channelID] == nil else { return }
    if context == nil, diskCheckedChannels.contains(channelID) {
      return
    }
    if let cooldown = retryAfter[channelID], Date.now < cooldown {
      return
    }
    if let lastFetched = fetchedAt[channelID],
      Date.now.timeIntervalSince(lastFetched) < Self.cacheTTL,
      catalogs[channelID] != nil
    {
      return
    }

    let currentContext = context
    let token = UUID()
    let task = Task { [weak self] in
      defer {
        if self?.inFlight[channelID]?.token == token {
          self?.inFlight[channelID] = nil
        }
      }
      await self?.loadCheermotes(for: channelID, context: currentContext)
    }
    inFlight[channelID] = InFlightTask(token: token, task: task)
  }

  private func loadCheermotes(
    for channelID: String,
    context currentContext: TwitchClientStore.Context?
  ) async {
    let filename =
      "cheermotes-\(JSONSnapshotDirectory.sanitizedFilenameComponent(channelID)).json"

    if !diskCheckedChannels.contains(channelID), catalogs[channelID] == nil {
      let cached = await snapshots.load(CachedCheermoteSnapshot.self, filename: filename)
      guard !Task.isCancelled else { return }
      diskCheckedChannels.insert(channelID)
      if let cached {
        install(cached.cheermotes, for: channelID, fetchedAt: cached.fetchedAt)
        if Date.now.timeIntervalSince(cached.fetchedAt) < Self.cacheTTL {
          return
        }
      }
    }

    guard let currentContext, context?.id == currentContext.id else { return }

    do {
      let cheermotes = try await currentContext.client.helix(
        for: .getCheermotes(broadcasterID: channelID)
      ).value
      guard !Task.isCancelled, context?.id == currentContext.id else { return }

      let mapped = cheermotes.map(ChatCheermote.init(cheermote:))
      let now = Date.now
      retryAfter[channelID] = nil
      install(mapped, for: channelID, fetchedAt: now)
      await snapshots.save(
        CachedCheermoteSnapshot(channelID: channelID, cheermotes: mapped, fetchedAt: now),
        filename: filename
      )
    } catch {
      guard !Task.isCancelled else { return }
      retryAfter[channelID] = Date.now.addingTimeInterval(Self.failureCooldown)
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

  private func cancelAllTasks() {
    for entry in inFlight.values { entry.task.cancel() }
    inFlight.removeAll()
  }
}
