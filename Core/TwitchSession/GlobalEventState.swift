import Foundation
import Observation
import Twitch

@MainActor
@Observable public final class GlobalEventState {
  public enum State: Equatable {
    case idle, connecting, connected
    case error(String)
  }

  public private(set) var state: State = .idle
  public private(set) var whispers: [UserWhisperMessageEvent] = []
  public private(set) var unreadWhispers: Int = 0

  @ObservationIgnored private var tasks: [Task<Void, Never>] = []
  @ObservationIgnored private var sessionID: UUID?

  public init() {}

  public func start(context: TwitchClientStore.Context) {
    self.stop()

    sessionID = context.id
    state = .connecting

    tasks = [
      Task { await self.consumeWhispers(context: context) }
    ]
  }

  public func stop() {
    for task in tasks { task.cancel() }
    tasks.removeAll()
    sessionID = nil
    state = .idle
    whispers = []
    unreadWhispers = 0
  }

  public func markWhispersRead() {
    unreadWhispers = 0
  }

  private func consumeWhispers(context: TwitchClientStore.Context) async {
    do {
      let stream = try await context.client.eventStream(
        for: .userWhisperMessage(userID: context.userID)
      )

      await MainActor.run { self.state = .connected }

      for try await notification in stream {
        guard sessionID == context.id else { return }
        await MainActor.run {
          self.whispers.append(notification.event)
          self.unreadWhispers += 1
        }
      }
    } catch {
      guard sessionID == context.id else { return }
      await MainActor.run { self.state = .error(String(describing: error)) }
    }
  }
}
