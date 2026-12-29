import Foundation
import Shared
import Twitch
import TwitchSession

@MainActor
final class ChatBadgeStore {
  private enum Scope: Hashable {
    case global
    case channel(String)
  }

  private let cache = KeyedResourceCache<Scope, [ChatBadgeKey: ChatBadgeDefinition]>()

  func apply(context: TwitchClientStore.Context?) {
    cache.setLoader(
      context.map { context in
        { scope in
          let sets =
            switch scope {
            case .global:
              try await context.client.helix(for: .getGlobalBadges()).value
            case .channel(let channelID):
              try await context.client.helix(for: .getChannelBadges(of: channelID)).value
            }

          let definitions = sets.flatMap { set in
            set.badges.map { ChatBadgeDefinition(setID: set.setID, badge: $0) }
          }
          return Dictionary(
            definitions.map { ($0.key, $0) },
            uniquingKeysWith: { _, last in last }
          )
        }
      }
    )
  }

  func ensureLoaded(channelID: String) {
    guard !channelID.isEmpty else { return }

    cache.ensureLoaded(for: .global)
    cache.ensureLoaded(for: .channel(channelID))
  }

  func resolveBadges(_ badges: [ChatBadge], in channelID: String) -> [ResolvedChatBadge] {
    guard !badges.isEmpty else { return [] }

    let globalMap = cache.value(for: .global) ?? [:]
    let channelMap = cache.value(for: .channel(channelID)) ?? [:]

    return badges.compactMap { badge in
      let key = ChatBadgeKey(setID: badge.setID, version: badge.version)
      guard let definition = channelMap[key] ?? globalMap[key] else { return nil }
      return ResolvedChatBadge(definition: definition, info: badge.info)
    }
  }
}
