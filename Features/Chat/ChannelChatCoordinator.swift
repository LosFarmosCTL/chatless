import Twitch

@MainActor
final class ChannelChatCoordinator {
  struct ChannelSnapshot {
    let roomSettings: ChatRoomSettings
    let privilege: ChatPrivilege
    let sendEligibility: ChatSendEligibility
  }

  var onMessage: (IncomingChatMessage) -> Void = { _ in }
  var onStatus: (String, ChatComponentStatus) -> Void = { _, _ in }
  var onWriterState: (ChatComponentStatus, Bool) -> Void = { _, _ in }
  var onChannelState: (String, ChannelSnapshot) -> Void = { _, _ in }

  private let client: TwitchClient
  private var desired: [String: ChatChannel] = [:]
  private var latestState: ChatState?
  private var observationTask: Task<Void, Never>?
  private var syncTask: Task<Void, Never>?
  private var started = false

  init(client: TwitchClient) { self.client = client }

  isolated deinit {
    observationTask?.cancel()
    syncTask?.cancel()
  }

  func sync(to channels: [String: ChatChannel]) {
    let previous = desired
    desired = channels

    let toPart = previous.values.filter { channels[$0.id] != $0 }
    let toJoin = channels.values.filter { previous[$0.id] != $0 }
    guard !toPart.isEmpty || !toJoin.isEmpty else { return }

    ensureObserversStarted()

    enqueue { [weak self] in
      for channel in toPart {
        guard !Task.isCancelled else { return }
        await self?.client.part(from: channel)
      }

      for channel in toJoin {
        guard !Task.isCancelled else { return }
        await self?.requestJoin(channel)
      }
    }
  }

  func retry(channelID: String) {
    guard started, let channel = desired[channelID] else { return }

    enqueue { [weak self] in
      await self?.requestJoin(channel)
    }
  }

  func trackSendEligibility(in channelID: String) {
    ensureObserversStarted()

    enqueue { [client] in
      _ = await client.sendEligibility(in: channelID)
    }
  }

  func snapshot(for channelID: String) -> ChannelSnapshot? {
    guard let latestState else { return nil }
    return snapshot(for: channelID, in: latestState)
  }

  private func ensureObserversStarted() {
    guard !started else { return }

    started = true

    // Register observers at the front of the queue so initial room state and early messages arrive.
    enqueue { [weak self, client] in
      let events = await client.messageStream()
      let states = await client.chatStateUpdates()
      guard !Task.isCancelled else { return }

      self?.observationTask = Task { [weak self] in
        await withTaskGroup(of: Void.self) { group in
          group.addTask { @MainActor [weak self] in
            for await event in events {
              guard !Task.isCancelled, let self else { return }
              self.handle(event)
            }
          }

          group.addTask { @MainActor [weak self] in
            for await state in states {
              guard !Task.isCancelled, let self else { return }
              self.handle(state)
            }
          }
        }
      }
    }
  }

  private func enqueue(_ work: @escaping @MainActor () async -> Void) {
    let previous = syncTask
    syncTask = Task {
      await previous?.value
      guard !Task.isCancelled else { return }
      await work()
    }
  }

  private func requestJoin(_ channel: ChatChannel) async {
    guard desired[channel.id] == channel else { return }

    do {
      try await client.requestJoin(to: channel)
    } catch {
      guard desired[channel.id] == channel else { return }
      onStatus(channel.id, .failed(error.localizedDescription))
    }
  }

  private func handle(_ event: ChatEvent) {
    guard desired[event.channel.id] == event.channel,
      case .message(let message) = event.payload
    else { return }

    onMessage(IncomingChatMessage(event: event, message: message))
  }

  private func handle(_ state: ChatState) {
    latestState = state
    onWriterState(state.writer, state.isShutdown)

    for id in desired.keys {
      if let managed = state.channels[id], managed.channel == desired[id] {
        onStatus(id, managed.status)
      } else if state.isShutdown {
        onStatus(id, .idle)
      } else if case .failed = state.reader {
        onStatus(id, state.reader)
      } else if case .unavailable = state.reader {
        onStatus(id, state.reader)
      }
    }

    for id in Set(desired.keys).union(state.sendEligibility.keys) {
      onChannelState(id, snapshot(for: id, in: state))
    }
  }

  private func snapshot(for id: String, in state: ChatState) -> ChannelSnapshot {
    if let managed = state.channels[id], managed.channel == desired[id] {
      return ChannelSnapshot(
        roomSettings: managed.settings,
        privilege: managed.privilege,
        sendEligibility: managed.sending
      )
    }

    let eligibility: ChatSendEligibility =
      if let tracked = state.sendEligibility[id] {
        tracked
      } else if state.isShutdown {
        .unavailable("Managed chat is shut down.")
      } else if state.userID == nil {
        .unavailable("A user access token is required.")
      } else {
        .eligible
      }

    return ChannelSnapshot(
      roomSettings: ChatRoomSettings(),
      privilege: .unknown,
      sendEligibility: eligibility
    )
  }
}
