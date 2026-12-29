import Foundation

struct EmoteLiveSubscription: Hashable, Sendable {
  let eventType: String
  let objectID: String
  let channelID: String?
}
