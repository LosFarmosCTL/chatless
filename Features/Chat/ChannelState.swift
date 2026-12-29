import Emotes
import Observation
import Twitch
import TwitchSession

@MainActor
@Observable public final class ChannelState {
  public let channelID: String

  public internal(set) var connectionStatus: ChatComponentStatus = .idle
  public internal(set) var roomSettings = ChatRoomSettings()
  public internal(set) var privilege: ChatPrivilege = .unknown
  public internal(set) var sendEligibility: ChatSendEligibility = .eligible
  public private(set) var subscriptionStatuses: [ChannelSubscriptionKind: EventSubscriptionStatus] =
    [:]

  public internal(set) var isLive = false
  public internal(set) var streamTitle = ""

  let feed: ChatFeedStore
  let composer = ChatComposerState()

  @ObservationIgnored var streamRevision = 0

  init(channelID: String) {
    self.channelID = channelID
    self.feed = ChatFeedStore(channelID: channelID)
  }

  public func subscriptionStatus(for kind: ChannelSubscriptionKind) -> EventSubscriptionStatus {
    subscriptionStatuses[kind] ?? .idle
  }

  func setSubscriptionStatus(_ status: EventSubscriptionStatus, for kind: ChannelSubscriptionKind) {
    subscriptionStatuses[kind] = status == .idle ? nil : status
  }

  func resetSubscriptionStatuses() {
    subscriptionStatuses.removeAll()
  }

  func resetChatState() {
    connectionStatus = .idle
    roomSettings = ChatRoomSettings()
    privilege = .unknown
    sendEligibility = .eligible
  }

  func apply(_ snapshot: ChannelChatCoordinator.ChannelSnapshot) {
    roomSettings = snapshot.roomSettings
    privilege = snapshot.privilege
    sendEligibility = snapshot.sendEligibility
  }

  func receive(_ message: IncomingChatMessage) {
    feed.receive(message)
  }

  func apply(_ update: EmoteCatalogUpdate) {
    feed.apply(update)
  }

  func apply(_ cheermotes: ChannelCheermoteCatalog) {
    feed.apply(cheermotes)
  }
}
