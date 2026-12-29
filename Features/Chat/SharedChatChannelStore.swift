import Foundation
import Observation
import Shared
import Twitch
import TwitchSession

@MainActor
@Observable private final class SharedChatChannelEntry {
  var avatarURL: URL?
  @ObservationIgnored var isLoaded = false
}

@MainActor
final class SharedChatChannelStore {
  private var context: TwitchClientStore.Context?
  private var requestedChannelIDs: Set<String> = []
  private var entries: [String: SharedChatChannelEntry] = [:]
  private let loads = KeyedLoadCoordinator<String>()

  func apply(context: TwitchClientStore.Context?) {
    guard self.context?.id != context?.id else { return }

    loads.reset()
    self.context = context

    guard context != nil else { return }

    for id in requestedChannelIDs {
      ensureLoaded(channelID: id)
    }
  }

  func seedChannelInfo(_ users: [Twitch.User]) {
    for user in users {
      let avatarURL = URL(string: user.profileImageURL)
      loads.clearCooldown(for: user.id)
      let entry = entry(for: user.id)
      entry.isLoaded = true
      if entry.avatarURL != avatarURL {
        entry.avatarURL = avatarURL
      }
    }
  }

  func avatarURL(for channelID: String) -> URL? {
    entry(for: channelID).avatarURL
  }

  func ensureLoaded(channelID: String) {
    guard !channelID.isEmpty else { return }

    requestedChannelIDs.insert(channelID)
    guard entries[channelID]?.isLoaded != true, let currentContext = context else { return }

    loads.start(for: channelID) { [weak self] in
      await self?.loadChannel(channelID, context: currentContext) ?? true
    }
  }

  private func loadChannel(
    _ channelID: String,
    context currentContext: TwitchClientStore.Context
  ) async -> Bool {
    do {
      let users = try await currentContext.client.helix(
        for: .getUsers(userIDs: [channelID])
      ).value
      guard !Task.isCancelled, context?.id == currentContext.id else { return true }
      guard !users.isEmpty else { return false }

      seedChannelInfo(users)
      return true
    } catch {
      return false
    }
  }

  private func entry(for channelID: String) -> SharedChatChannelEntry {
    if let existing = entries[channelID] {
      return existing
    }
    let created = SharedChatChannelEntry()
    entries[channelID] = created
    return created
  }
}
