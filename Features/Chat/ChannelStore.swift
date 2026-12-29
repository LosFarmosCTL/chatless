import Emotes
import Foundation
import Observation
import Twitch
import TwitchSession

@MainActor
@Observable public final class ChannelStore {
  public private(set) var isAuthenticated = false
  public private(set) var writerStatus: ChatComponentStatus = .idle
  public private(set) var isChatShutdown = false

  private var channels: [String: ChannelState] = [:]

  @ObservationIgnored private(set) var savedChannelIDs: Set<String> = []
  @ObservationIgnored private var resolvedChannels: [String: ChatChannel] = [:]

  @ObservationIgnored private(set) var context: TwitchClientStore.Context?
  @ObservationIgnored private let catalogs: EmoteCatalogStore
  @ObservationIgnored let badges = ChatBadgeStore()
  @ObservationIgnored private let cheermotes = ChatCheermoteStore()
  @ObservationIgnored let sharedChatChannels = SharedChatChannelStore()
  @ObservationIgnored private let chat: ChannelChatCoordinator?
  @ObservationIgnored private let events = ChannelEventSubscriptions()

  @ObservationIgnored var refreshTokens: [String: UUID] = [:]
  @ObservationIgnored var refreshTask: Task<Void, Never>?
  @ObservationIgnored var pendingRefreshes:
    [String: (state: ChannelState, revision: Int, titleOnly: Bool)] = [:]

  public convenience init(twitchClient: TwitchClient? = nil) {
    self.init(catalogs: EmoteCatalogStore(), twitchClient: twitchClient)
  }

  public init(catalogs: EmoteCatalogStore, twitchClient: TwitchClient? = nil) {
    self.catalogs = catalogs
    self.chat = twitchClient.map(ChannelChatCoordinator.init(client:))

    catalogs.onUpdate = { [weak self] update in
      self?.channels[update.catalog.channelID]?.apply(update)
    }

    cheermotes.onUpdate = { [weak self] cheermotes in
      self?.channels[cheermotes.channelID]?.apply(cheermotes)
    }

    chat?.onMessage = { [weak self] message in
      if let sharedOrigin = message.sharedOrigin {
        self?.badges.ensureSourceChannelLoaded(channelID: sharedOrigin.channelID)
        if sharedOrigin.channelDisplayName == nil, sharedOrigin.channelLogin == nil {
          self?.sharedChatChannels.ensureLoaded(channelID: sharedOrigin.channelID)
        }
      }
      self?.channels[message.channelID]?.receive(message)
    }

    chat?.onStatus = { [weak self] channelID, status in
      self?.channels[channelID]?.connectionStatus = status
    }

    chat?.onWriterState = { [weak self] writerStatus, isShutdown in
      self?.writerStatus = writerStatus
      self?.isChatShutdown = isShutdown
    }

    chat?.onChannelState = { [weak self] channelID, snapshot in
      self?.channels[channelID]?.apply(snapshot)
    }

    events.onStatus = { [weak self] key, status in
      self?.receiveSubscriptionStatus(status, for: key)
    }

    events.onStreamOnline = { [weak self] channelID in
      self?.receiveStreamOnline(in: channelID)
    }

    events.onStreamOffline = { [weak self] channelID in
      self?.receiveStreamOffline(in: channelID)
    }
  }

  isolated deinit {
    events.stop()
    refreshTask?.cancel()
  }

  public func state(for id: String) -> ChannelState? {
    channels[id]
  }

  @discardableResult
  public func channel(for id: String) -> ChannelState {
    if let existing = channels[id] {
      return existing
    }

    let state = ChannelState(channelID: id)
    channels[id] = state
    state.apply(catalogs.update(for: id))
    state.apply(cheermotes.catalog(for: id))
    if let snapshot = chat?.snapshot(for: id) {
      state.apply(snapshot)
    }

    return state
  }

  public func syncChannels(_ ids: Set<String>) {
    let addedIDs = ids.subtracting(savedChannelIDs)
    savedChannelIDs = ids

    for id in Set(channels.keys).subtracting(ids) {
      resolvedChannels[id] = nil
      refreshTokens[id] = nil
      pendingRefreshes[id] = nil

      if let state = channels.removeValue(forKey: id) {
        state.resetChatState()
        state.resetSubscriptionStatuses()
      }
    }

    for id in Set(resolvedChannels.keys).subtracting(ids) {
      resolvedChannels[id] = nil
    }

    for id in ids { channel(for: id) }

    catalogs.syncChannels(ids)
    badges.syncChannels(ids, retainedSourceIDs: retainedSharedChatSourceIDs())
    cheermotes.syncChannels(ids)
    events.syncChannels(to: ids, context: context)
    chat?.sync(to: resolvedChannels)

    for id in addedIDs { scheduleRefresh(for: id) }
  }

  public func applyResolvedChannels(_ fresh: [ChatChannel]) {
    for channel in fresh where savedChannelIDs.contains(channel.id) {
      resolvedChannels[channel.id] = channel
    }

    chat?.sync(to: resolvedChannels)
  }

  public func seedChannel(_ channel: Twitch.Channel) {
    if state(for: channel.id) == nil {
      let state = self.channel(for: channel.id)
      state.isLive = channel.isLive
      state.streamTitle = channel.title
    }

    resolvedChannels[channel.id] = ChatChannel(id: channel.id, login: channel.login)
    chat?.sync(to: resolvedChannels)
  }

  public func apply(context: TwitchClientStore.Context?) {
    guard self.context?.id != context?.id else {
      return
    }

    refreshTask?.cancel()
    refreshTask = nil
    pendingRefreshes.removeAll()
    refreshTokens.removeAll()

    self.context = context
    self.isAuthenticated = context != nil

    // Anonymous chat and its history are independent of authenticated EventSub/Helix.
    for state in channels.values {
      state.resetSubscriptionStatuses()
      state.composer.dismissFeedback()
    }

    let retainedSources = retainedSharedChatSourceIDs()
    events.syncChannels(to: savedChannelIDs, context: context)
    badges.apply(context: context, retainedSourceIDs: retainedSources)
    cheermotes.apply(context: context)
    sharedChatChannels.apply(context: context)

    for sourceID in retainedSharedChatUnresolvedChannelIDs() {
      sharedChatChannels.ensureLoaded(channelID: sourceID)
    }

    for id in savedChannelIDs { scheduleRefresh(for: id) }
  }

  private func retainedSharedChatSourceIDs() -> Set<String> {
    var ids: Set<String> = []
    for state in channels.values {
      for message in state.feed.messages {
        if let sourceID = message.source.sharedOrigin?.channelID, !sourceID.isEmpty {
          ids.insert(sourceID)
        }
      }
    }
    return ids
  }

  private func retainedSharedChatUnresolvedChannelIDs() -> Set<String> {
    var ids: Set<String> = []
    for state in channels.values {
      for message in state.feed.messages {
        if let origin = message.source.sharedOrigin,
          !origin.channelID.isEmpty,
          origin.channelDisplayName == nil,
          origin.channelLogin == nil
        {
          ids.insert(origin.channelID)
        }
      }
    }
    return ids
  }

  public func setSceneActive(_ active: Bool) {
    catalogs.setSceneActive(active)
  }

  public func refreshEmotes() {
    catalogs.refresh()
  }

  public func retryMessages(in channelID: String) {
    chat?.retry(channelID: channelID)
  }

  public func trackSendEligibility(in channelID: String) {
    chat?.trackSendEligibility(in: channelID)
  }

  @discardableResult
  public func sendMessage(
    _ text: String,
    in channelID: String,
    replyTo messageID: String? = nil
  ) async throws -> ChatSendOutcome {
    guard let client = context?.client else { throw TwitchAPIService.Error.notAuthenticated }
    guard let channel = resolvedChannels[channelID] else {
      return try await client.sendMessage(text, in: .id(channelID), replyTo: messageID)
    }

    return try await client.sendMessage(text, in: channel, replyTo: messageID)
  }

  public func retrySubscription(_ kind: ChannelSubscriptionKind, in channelID: String) {
    events.retryFailed(in: channelID, kind: kind)
  }

  public func retryStreamEvents(in channelID: String) {
    retrySubscription(.streamOnline, in: channelID)
    retrySubscription(.streamOffline, in: channelID)
  }
}
