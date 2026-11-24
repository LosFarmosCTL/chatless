import Twitch

@MainActor
final class ChannelChatCoordinator {
  var onMessage: (IncomingChatMessage) -> Void = { _ in }
  var onStatus: (String, ChatComponentStatus) -> Void = { _, _ in }

  private let client: TwitchClient
  private var desired: [String: ChatChannel] = [:]
  private var observationTask: Task<Void, Never>?
  private var syncTask: Task<Void, Never>?
  private var started = false

  init(client: TwitchClient) {
    self.client = client
  }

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

    if !started {
      startObservers()
    }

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

  private func startObservers() {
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
  }
}
