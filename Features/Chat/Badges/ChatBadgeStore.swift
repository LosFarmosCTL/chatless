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
  private var requestedChannelIDs: Set<String> = []
  private var loadedChannelIDs: Set<String> = []
  private var isGlobalLoaded = false

  private let globalBox = BadgeSetBox()
  private var channelBoxes: [String: BadgeSetBox] = [:]
  private let loads = KeyedLoadCoordinator<LoadKey>()

  func apply(context: TwitchClientStore.Context?) {
    guard self.context?.id != context?.id else { return }

    loads.reset()
    self.context = context

    guard context != nil else { return }

    ensureGlobalLoaded()

    for id in requestedChannelIDs {
      ensureLoaded(channelID: id)
    }
  }

  func ensureLoaded(channelID: String) {
    guard !channelID.isEmpty else { return }

    requestedChannelIDs.insert(channelID)
    ensureGlobalLoaded()

    guard !loadedChannelIDs.contains(channelID), let currentContext = context else { return }

    loads.start(for: .channel(channelID)) { [weak self] in
      await self?.loadChannel(for: channelID, context: currentContext) ?? true
    }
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
    guard !isGlobalLoaded, let currentContext = context else { return }

    loads.start(for: .global) { [weak self] in
      await self?.loadGlobal(context: currentContext) ?? true
    }
  }

  private func loadGlobal(context currentContext: TwitchClientStore.Context) async -> Bool {
    do {
      let sets = try await currentContext.client.helix(for: .getGlobalBadges()).value
      guard !Task.isCancelled, context?.id == currentContext.id else { return true }

      isGlobalLoaded = true
      let map = Self.badgeMap(from: sets)
      if globalBox.definitions != map {
        globalBox.definitions = map
      }
      return true
    } catch {
      return false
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

      loadedChannelIDs.insert(channelID)
      let map = Self.badgeMap(from: sets)
      let targetBox = box(for: channelID)
      if targetBox.definitions != map {
        targetBox.definitions = map
      }
      return true
    } catch {
      return false
    }
  }

  private static func badgeMap(from sets: [Twitch.BadgeSet]) -> [ChatBadgeKey: ChatBadgeDefinition]
  {
    let definitions = sets.flatMap { set in
      set.badges.map { ChatBadgeDefinition(setID: set.setID, badge: $0) }
    }
    return Dictionary(
      definitions.map { ($0.key, $0) },
      uniquingKeysWith: { _, last in last }
    )
  }
}
