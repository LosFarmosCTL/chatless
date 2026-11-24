import Foundation
import Observation
import Twitch

@MainActor
@Observable public final class TwitchAPIService {
  public enum Error: LocalizedError {
    case notAuthenticated

    public var errorDescription: String? {
      switch self {
      case .notAuthenticated:
        return "No authenticated Twitch client is available."
      }
    }
  }

  private let twitchClientStore: TwitchClientStore
  public init(twitchClientStore: TwitchClientStore) {
    self.twitchClientStore = twitchClientStore
  }

  public func withClient<Response>(
    _ request: (TwitchClient) async throws -> Response
  ) async throws -> Response {
    guard let client = twitchClientStore.context?.client else {
      throw Error.notAuthenticated
    }

    return try await request(client)
  }

  @discardableResult
  public func request<R: Sendable>(_ endpoint: HelixEndpoint<R>) async throws -> R {
    guard let client = twitchClientStore.context?.client else { throw Error.notAuthenticated }

    return try await client.helix(for: endpoint).value
  }
}
