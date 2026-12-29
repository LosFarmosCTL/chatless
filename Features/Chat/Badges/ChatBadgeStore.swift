import Foundation
import Observation
import Shared
import Twitch
import TwitchSession

@MainActor
@Observable private final class BadgeSetBox {
  var definitions: [ChatBadgeKey: ChatBadgeDefinition] = [:]
}

@MainActor
final class ChatBadgeStore {
  private enum LoadKey: Hashable {
    case global
    case channel(String)
  }

  private var context: TwitchClientStore.Context?
  private var savedChannelIDs: Set<String> = []
  private var sourceChannelIDs: Set<String> = []

  private let globalBox = BadgeSetBox()
  private var globalFetchedAt: Date?
  private var channelBoxes: [String: BadgeSetBox] = [:]
  private var channelFetchedAt: [String: Date] = [:]
  private let loads = KeyedLoadCoordinator<LoadKey>()

  private static let cacheTTL: TimeInterval = 6 * 60 * 60

  func syncChannels(_ ids: Set<String>, retainedSourceIDs: Set<String> = []) {
    savedChannelIDs = ids
    sourceChannelIDs = retainedSourceIDs

    let retained = ids.union(sourceChannelIDs)
    loads.prune(keeping: Set(retained.map(LoadKey.channel)).union([.global]))

    let staleKeys = Set(channelBoxes.keys)
      .union(channelFetchedAt.keys)
      .subtracting(retained)
    for id in staleKeys {
      channelBoxes[id] = nil
      channelFetchedAt[id] = nil
    }

    ensureGlobalLoaded()

    for id in ids {
      ensureChannelLoaded(for: id)
    }
  }

  func apply(context: TwitchClientStore.Context?, retainedSourceIDs: Set<String> = []) {
    guard self.context?.id != context?.id else { return }

    loads.reset()
    sourceChannelIDs = retainedSourceIDs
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
    guard let currentContext = context else { return }
    if let fetchedAt = globalFetchedAt,
      Date.now.timeIntervalSince(fetchedAt) < Self.cacheTTL,
      !globalBox.definitions.isEmpty
    {
      return
    }

    loads.start(for: .global) { [weak self] in
      await self?.loadGlobal(context: currentContext) ?? true
    }
  }

  private func loadGlobal(context currentContext: TwitchClientStore.Context) async -> Bool {
    do {
      let sets = try await currentContext.client.helix(for: .getGlobalBadges()).value
      guard !Task.isCancelled, context?.id == currentContext.id else { return true }

      installGlobal(Self.flatten(sets), fetchedAt: .now)
      return true
    } catch {
      return false
    }
  }

  private func ensureChannelLoaded(for channelID: String) {
    guard let currentContext = context else { return }
    if let fetchedAt = channelFetchedAt[channelID],
      Date.now.timeIntervalSince(fetchedAt) < Self.cacheTTL
    {
      return
    }

    loads.start(for: .channel(channelID)) { [weak self] in
      await self?.loadChannel(for: channelID, context: currentContext) ?? true
    }
  }

  private func loadChannel(
    for channelID: String,
    context currentContext: TwitchClientStore.Context
  ) async -> Bool {
    do {
      let sets = try await currentContext.client.helix(
        for: .getChannelBadges(of: channelID)
      ).value
      guard !Task.isCancelled, context?.id == currentContext.id else { return true }

      installChannel(Self.flatten(sets), for: channelID, fetchedAt: .now)
      return true
    } catch {
      return false
    }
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

  private static func flatten(_ sets: [Twitch.BadgeSet]) -> [ChatBadgeDefinition] {
    sets.flatMap { set in
      set.badges.map { ChatBadgeDefinition(setID: set.setID, badge: $0) }
    }
  }
}
