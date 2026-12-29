import Emotes
import Observation

@MainActor
@Observable final class ChatFeedStore {
  private(set) var messages: [ChatMessage] = []
  private(set) var catalog: ChannelEmoteCatalog
  private(set) var cheermotes: ChannelCheermoteCatalog
  @ObservationIgnored private let parser = ChatMessageParser()
  @ObservationIgnored private var messageIDs: Set<String> = []
  @ObservationIgnored private var reparseTask: Task<Void, Never>?
  @ObservationIgnored private var needsFullReparse = false

  private static let historyLimit = 1_000

  init(channelID: String) {
    catalog = ChannelEmoteCatalog(channelID: channelID)
    cheermotes = ChannelCheermoteCatalog(channelID: channelID)
  }

  isolated deinit {
    reparseTask?.cancel()
  }

  func receive(_ source: IncomingChatMessage) {
    guard source.channelID == catalog.channelID, messageIDs.insert(source.id).inserted else {
      return
    }

    messages.append(makeMessage(source))

    if messages.count > Self.historyLimit {
      messageIDs.remove(messages.removeFirst().id)
    }
  }

  func apply(_ update: EmoteCatalogUpdate) {
    guard update.catalog.channelID == catalog.channelID else { return }

    let previous = catalog
    catalog = update.catalog

    guard
      update.reason == .reconciliation || previous.definitionsByName != catalog.definitionsByName
        || previous.isComplete != catalog.isComplete
    else { return }

    scheduleReparse(full: update.reason == .reconciliation)
  }

  func apply(_ cheermoteCatalog: ChannelCheermoteCatalog) {
    guard cheermoteCatalog.channelID == catalog.channelID else { return }

    let previous = cheermotes
    cheermotes = cheermoteCatalog

    guard
      previous.cheermotesByPrefix != cheermoteCatalog.cheermotesByPrefix
        || previous.isComplete != cheermoteCatalog.isComplete
    else { return }

    scheduleReparse()
  }

  private func scheduleReparse(full: Bool = false) {
    needsFullReparse = needsFullReparse || full
    reparseTask?.cancel()
    reparseTask = nil

    let sources = messages.compactMap { message -> IncomingChatMessage? in
      (needsFullReparse || message.hasProvisionalEmotes || message.hasProvisionalCheermotes)
        ? message.source : nil
    }
    guard !sources.isEmpty else {
      needsFullReparse = false
      return
    }

    let currentCatalog = catalog
    let currentCheermotes = cheermotes
    reparseTask = Task { [weak self] in
      let reparsed = await ChatMessageParser.parseBatch(
        sources: sources,
        emoteCatalog: currentCatalog,
        cheermoteCatalog: currentCheermotes
      )

      guard let self, !Task.isCancelled else { return }

      let byID = Dictionary(uniqueKeysWithValues: reparsed.map { ($0.id, $0) })
      for index in messages.indices {
        if let replacement = byID[messages[index].id], messages[index] != replacement {
          messages[index] = replacement
        }
      }
      reparseTask = nil
      needsFullReparse = false
    }
  }

  private func makeMessage(_ source: IncomingChatMessage) -> ChatMessage {
    ChatMessage(source: source, catalog: catalog, cheermotes: cheermotes, parser: parser)
  }
}
