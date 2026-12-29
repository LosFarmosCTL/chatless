import Foundation
import Observation
import Shared
import Twitch
import TwitchSession

private struct CachedBadgeSnapshot: Codable, Sendable {
  let scopeKey: String
  let definitions: [ChatBadgeDefinition]
  let fetchedAt: Date
}

@MainActor
@Observable private final class BadgeSetBox {
  var definitions: [ChatBadgeKey: ChatBadgeDefinition] = [:]
}

@MainActor
final class ChatBadgeStore {
  private struct InFlightTask {
    let token: UUID
    let task: Task<Void, Never>
  }

  private let snapshots = JSONSnapshotStore(
    subdirectory: "ChatBadges",
    byteLimit: 8 * 1_024 * 1_024
  )
  private var context: TwitchClientStore.Context?
  private var savedChannelIDs: Set<String> = []
  private var sourceChannelIDs: Set<String> = []

  private let globalBox = BadgeSetBox()
  private var globalFetchedAt: Date?
  private var globalRetryAfter: Date?
  private var diskCheckedGlobal = false
  private var channelBoxes: [String: BadgeSetBox] = [:]
  private var channelFetchedAt: [String: Date] = [:]
  private var channelRetryAfter: [String: Date] = [:]
  private var diskCheckedChannels: Set<String> = []

  private var inFlightGlobal: InFlightTask?
  private var inFlightChannels: [String: InFlightTask] = [:]

  private static let cacheTTL: TimeInterval = 6 * 60 * 60
  private static let failureCooldown: TimeInterval = 60

  isolated deinit {
    cancelAllTasks()
  }

  func syncChannels(_ ids: Set<String>, retainedSourceIDs: Set<String> = []) {
    savedChannelIDs = ids
    sourceChannelIDs = retainedSourceIDs

    let retained = ids.union(sourceChannelIDs)
    for id in Set(inFlightChannels.keys).subtracting(retained) {
      inFlightChannels.removeValue(forKey: id)?.task.cancel()
    }
    let staleKeys = Set(channelBoxes.keys)
      .union(channelFetchedAt.keys)
      .union(channelRetryAfter.keys)
      .union(diskCheckedChannels)
      .subtracting(retained)
    for id in staleKeys {
      channelBoxes[id] = nil
      channelFetchedAt[id] = nil
      channelRetryAfter[id] = nil
      diskCheckedChannels.remove(id)
    }

    ensureGlobalLoaded()

    for id in ids {
      ensureChannelLoaded(for: id)
    }
  }

  func apply(context: TwitchClientStore.Context?, retainedSourceIDs: Set<String> = []) {
    guard self.context?.id != context?.id else { return }

    cancelAllTasks()
    sourceChannelIDs = retainedSourceIDs
    globalRetryAfter = nil
    channelRetryAfter.removeAll()
    self.context = context

    guard context != nil else { return }

    ensureGlobalLoaded()

    for id in savedChannelIDs.union(sourceChannelIDs) {
      ensureChannelLoaded(for: id)
    }
  }

  func ensureSourceChannelLoaded(channelID: String) {
    guard !channelID.isEmpty else { return }

    sourceChannelIDs.insert(channelID)
    ensureChannelLoaded(for: channelID)
  }

  func resolveBadges(_ badges: [ChatBadge], in channelID: String) -> [ResolvedChatBadge] {
    guard !badges.isEmpty else { return [] }

    let globalMap = globalBox.definitions
    let channelMap = box(for: channelID).definitions

    return badges.compactMap { badge in
      let key = ChatBadgeKey(setID: badge.setID, version: badge.version)
      guard let definition = channelMap[key] ?? globalMap[key] else { return nil }
      return ResolvedChatBadge(definition: definition, info: badge.info)
    }
  }

  private func box(for channelID: String) -> BadgeSetBox {
    if let existing = channelBoxes[channelID] {
      return existing
    }
    let created = BadgeSetBox()
    channelBoxes[channelID] = created
    return created
  }

  private func ensureGlobalLoaded() {
    guard inFlightGlobal == nil, !isCoolingDown(globalRetryAfter) else { return }
    if context == nil, diskCheckedGlobal {
      return
    }
    if let fetchedAt = globalFetchedAt,
      Date.now.timeIntervalSince(fetchedAt) < Self.cacheTTL,
      !globalBox.definitions.isEmpty
    {
      return
    }

    let currentContext = context
    let token = UUID()
    let task = Task { [weak self] in
      defer {
        if self?.inFlightGlobal?.token == token {
          self?.inFlightGlobal = nil
        }
      }
      await self?.loadGlobal(context: currentContext)
    }
    inFlightGlobal = InFlightTask(token: token, task: task)
  }

  private func loadGlobal(context currentContext: TwitchClientStore.Context?) async {
    if !diskCheckedGlobal, globalBox.definitions.isEmpty {
      let cached = await snapshots.load(CachedBadgeSnapshot.self, filename: "badges-global.json")
      guard !Task.isCancelled else { return }
      diskCheckedGlobal = true
      if let cached {
        installGlobal(cached.definitions, fetchedAt: cached.fetchedAt)
        if Date.now.timeIntervalSince(cached.fetchedAt) < Self.cacheTTL {
          return
        }
      }
    }

    guard let currentContext, context?.id == currentContext.id else { return }

    do {
      let sets = try await currentContext.client.helix(for: .getGlobalBadges()).value
      guard !Task.isCancelled, context?.id == currentContext.id else { return }

      let definitions = Self.flatten(sets)
      let now = Date.now
      globalRetryAfter = nil
      installGlobal(definitions, fetchedAt: now)
      await snapshots.save(
        CachedBadgeSnapshot(scopeKey: "global", definitions: definitions, fetchedAt: now),
        filename: "badges-global.json"
      )
    } catch {
      guard !Task.isCancelled else { return }
      globalRetryAfter = Date.now.addingTimeInterval(Self.failureCooldown)
    }
  }

  private func ensureChannelLoaded(for channelID: String) {
    guard inFlightChannels[channelID] == nil, !isCoolingDown(channelRetryAfter[channelID]) else {
      return
    }
    if context == nil, diskCheckedChannels.contains(channelID) {
      return
    }
    if let fetchedAt = channelFetchedAt[channelID],
      Date.now.timeIntervalSince(fetchedAt) < Self.cacheTTL
    {
      return
    }

    let currentContext = context
    let token = UUID()
    let task = Task { [weak self] in
      defer {
        if self?.inFlightChannels[channelID]?.token == token {
          self?.inFlightChannels[channelID] = nil
        }
      }
      await self?.loadChannel(for: channelID, context: currentContext)
    }
    inFlightChannels[channelID] = InFlightTask(token: token, task: task)
  }

  private func loadChannel(
    for channelID: String,
    context currentContext: TwitchClientStore.Context?
  ) async {
    let filename =
      "badges-channel-\(JSONSnapshotDirectory.sanitizedFilenameComponent(channelID)).json"

    if !diskCheckedChannels.contains(channelID), channelFetchedAt[channelID] == nil {
      let cached = await snapshots.load(CachedBadgeSnapshot.self, filename: filename)
      guard !Task.isCancelled else { return }
      diskCheckedChannels.insert(channelID)
      if let cached {
        installChannel(cached.definitions, for: channelID, fetchedAt: cached.fetchedAt)
        if Date.now.timeIntervalSince(cached.fetchedAt) < Self.cacheTTL {
          return
        }
      }
    }

    guard let currentContext, context?.id == currentContext.id else { return }

    do {
      let sets = try await currentContext.client.helix(
        for: .getChannelBadges(of: channelID)
      ).value
      guard !Task.isCancelled, context?.id == currentContext.id else { return }

      let definitions = Self.flatten(sets)
      let now = Date.now
      channelRetryAfter[channelID] = nil
      installChannel(definitions, for: channelID, fetchedAt: now)
      await snapshots.save(
        CachedBadgeSnapshot(
          scopeKey: "channel-\(channelID)", definitions: definitions, fetchedAt: now
        ),
        filename: filename
      )
    } catch {
      guard !Task.isCancelled else { return }
      channelRetryAfter[channelID] = Date.now.addingTimeInterval(Self.failureCooldown)
    }
  }

  private func isCoolingDown(_ retryAfter: Date?) -> Bool {
    if let retryAfter, Date.now < retryAfter {
      return true
    }
    return false
  }

  private func installGlobal(_ definitions: [ChatBadgeDefinition], fetchedAt: Date) {
    let map = Dictionary(
      definitions.map { ($0.key, $0) },
      uniquingKeysWith: { _, last in last }
    )
    globalFetchedAt = fetchedAt
    if globalBox.definitions != map {
      globalBox.definitions = map
    }
  }

  private func installChannel(
    _ definitions: [ChatBadgeDefinition],
    for channelID: String,
    fetchedAt: Date
  ) {
    let map = Dictionary(
      definitions.map { ($0.key, $0) },
      uniquingKeysWith: { _, last in last }
    )
    channelFetchedAt[channelID] = fetchedAt
    let targetBox = box(for: channelID)
    if targetBox.definitions != map {
      targetBox.definitions = map
    }
  }

  private func cancelAllTasks() {
    inFlightGlobal?.task.cancel()
    inFlightGlobal = nil
    for entry in inFlightChannels.values { entry.task.cancel() }
    inFlightChannels.removeAll()
  }

  private static func flatten(_ sets: [Twitch.BadgeSet]) -> [ChatBadgeDefinition] {
    sets.flatMap { set in
      set.badges.map { ChatBadgeDefinition(setID: set.setID, badge: $0) }
    }
  }
}
