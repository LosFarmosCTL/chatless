import Auth
import Foundation
import Observation
import Twitch

@MainActor
@Observable public final class TwitchClientStore {
  public struct Context {
    public let id: UUID
    public let client: TwitchClient
    public let userID: String
  }

  public let client = TwitchClient(
    chat: .init(reader: .irc(.anonymous), writer: .helix)
  )

  public private(set) var context: Context?

  @ObservationIgnored private var generation = UUID()
  @ObservationIgnored private var transitionTask: Task<Void, Never>?

  public init() {}

  public func activate(account: ActiveAccount) async {
    let generation = UUID()
    self.generation = generation
    context = nil

    let credentials = TwitchCredentials(
      accessToken: account.accessToken,
      clientID: account.clientID,
      userID: account.profile.id,
      userLogin: account.profile.login
    )

    await enqueueTransition(
      generation: generation,
      credentials: credentials,
      userID: account.profile.id
    )
  }

  public func deactivate() async {
    let generation = UUID()
    self.generation = generation
    context = nil

    await enqueueTransition(
      generation: generation,
      credentials: nil,
      userID: nil
    )
  }

  private func enqueueTransition(
    generation: UUID,
    credentials: TwitchCredentials?,
    userID: String?
  ) async {
    let previous = transitionTask
    let task = Task {
      await previous?.value
      guard self.generation == generation else { return }

      if let credentials {
        await client.switchCredentials(to: credentials, chatBehavior: .preserveChannels)
      } else {
        await client.clearCredentials(chatBehavior: .preserveChannels)
      }

      guard self.generation == generation else { return }

      if let userID {
        context = Context(id: UUID(), client: client, userID: userID)
      }
    }

    transitionTask = task
    await task.value
  }
}
