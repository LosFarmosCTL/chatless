import Foundation
import Observation
import Twitch
import TwitchSession

struct SharedChatChannelInfo: Codable, Hashable, Sendable {
  let id: String
  let login: String
  let displayName: String
  let profileImageURL: URL?

  var preferredName: String {
    displayName.isEmpty ? login : displayName
  }
}

@MainActor
@Observable private final class SharedChatChannelEntry {
  var info: SharedChatChannelInfo?
}

@MainActor
final class SharedChatChannelStore {
  private struct InFlightTask {
    let token: UUID
    let task: Task<Void, Never>
  }

  private var context: TwitchClientStore.Context?
  private var entries: [String: SharedChatChannelEntry] = [:]
  private var retryAfter: [String: Date] = [:]
  private var inFlight: [String: InFlightTask] = [:]

  private static let failureCooldown: TimeInterval = 60

  isolated deinit {
    cancelAllTasks()
  }

  func apply(context: TwitchClientStore.Context?) {
    guard self.context?.id != context?.id else { return }

    cancelAllTasks()
    retryAfter.removeAll()
    self.context = context
  }

  func seedChannelInfo(_ users: [Twitch.User]) {
    for user in users {
      let info = SharedChatChannelInfo(
        id: user.id,
        login: user.login,
        displayName: user.displayName,
        profileImageURL: URL(string: user.profileImageURL)
      )
      retryAfter[user.id] = nil
      let entry = entry(for: user.id)
      if entry.info != info {
        entry.info = info
      }
    }
  }

  func channel(for channelID: String) -> SharedChatChannelInfo? {
    entry(for: channelID).info
  }

  func ensureLoaded(channelID: String) {
    guard !channelID.isEmpty,
      entries[channelID]?.info == nil,
      inFlight[channelID] == nil,
      let currentContext = context
    else { return }

    if let cooldown = retryAfter[channelID], Date.now < cooldown {
      return
    }

    let token = UUID()
    let task = Task { [weak self] in
      defer {
        if self?.inFlight[channelID]?.token == token {
          self?.inFlight[channelID] = nil
        }
      }

      do {
        let users = try await currentContext.client.helix(
          for: .getUsers(userIDs: [channelID])
        ).value
        guard !Task.isCancelled, self?.context?.id == currentContext.id else { return }
        if users.isEmpty {
          self?.retryAfter[channelID] = Date.now.addingTimeInterval(Self.failureCooldown)
        } else {
          self?.seedChannelInfo(users)
        }
      } catch {
        guard !Task.isCancelled else { return }
        self?.retryAfter[channelID] = Date.now.addingTimeInterval(Self.failureCooldown)
      }
    }
    inFlight[channelID] = InFlightTask(token: token, task: task)
  }

  private func entry(for channelID: String) -> SharedChatChannelEntry {
    if let existing = entries[channelID] {
      return existing
    }
    let created = SharedChatChannelEntry()
    entries[channelID] = created
    return created
  }

  private func cancelAllTasks() {
    for entry in inFlight.values { entry.task.cancel() }
    inFlight.removeAll()
  }
}
