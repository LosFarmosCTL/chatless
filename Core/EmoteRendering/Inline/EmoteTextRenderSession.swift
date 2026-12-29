import CoreGraphics
import Emotes
import Foundation
import Observation
import Shared

@MainActor
@Observable public final class EmoteTextRenderSession {
  private var isVisible = false
  private let owner = UUID()
  private let hitMap = InlineHitMap<EmoteDefinition>()
  @ObservationIgnored private var definitions: [EmoteDefinition] = []
  @ObservationIgnored private var pixelHeight = 0
  @ObservationIgnored private var theme: EmoteTheme = .dark
  @ObservationIgnored private var activeConsumer: EmoteConsumerRegistry.Consumer?
  @ObservationIgnored private weak var coordinator: EmotePlaybackCoordinator?
  @ObservationIgnored private var assets: [EmoteRenderKey: EmoteAssetRecord] = [:]
  @ObservationIgnored private var keysByDefinition: [EmoteDefinition: EmoteRenderKey] = [:]
  @ObservationIgnored private var layout = EmoteTextLayout(states: [:])

  public init() {}

  public func snapshot(
    definitions: [EmoteDefinition],
    emoteHeight: CGFloat,
    pixelHeight: Int,
    coordinator: EmotePlaybackCoordinator
  ) -> EmoteTextRenderSnapshot {
    let theme = coordinator.theme
    if self.definitions != definitions || self.pixelHeight != pixelHeight
      || self.theme != theme
      || self.coordinator !== coordinator
    {
      prepare(
        definitions,
        pixelHeight: pixelHeight,
        theme: theme,
        coordinator: coordinator
      )
    }

    // Reading each asset's observable state subscribes this row to its own assets.
    let next = EmoteTextLayout(
      states: assets.mapValues {
        isVisible ? $0.state.layoutState : layout.states[$0.selection.key] ?? .slot(aspectRatio: 1)
      })
    coordinator.recordPresentation(layoutChanged: layout != next)
    layout = next

    return EmoteTextRenderSnapshot(
      assets: isVisible ? assets : [:], keysByDefinition: keysByDefinition, layout: layout,
      emoteHeight: emoteHeight, hitMap: hitMap)
  }

  private func prepare(
    _ definitions: [EmoteDefinition],
    pixelHeight: Int,
    theme: EmoteTheme,
    coordinator: EmotePlaybackCoordinator
  ) {
    self.definitions = definitions
    self.pixelHeight = pixelHeight
    self.theme = theme
    self.coordinator = coordinator
    assets.removeAll(keepingCapacity: true)
    keysByDefinition.removeAll(keepingCapacity: true)

    for definition in definitions {
      guard
        let selection = EmoteAssetSelection(
          definition: definition,
          pixelHeight: pixelHeight,
          theme: theme
        )
      else { continue }

      keysByDefinition[definition] = selection.key
      assets[selection.key] = coordinator.asset(for: selection)
    }

    if isVisible, let activeConsumer {
      coordinator.consumers.set(activeConsumer, assets: Array(assets.values), owner: owner)
    }
  }

  public func setVisible(
    _ visible: Bool, messageID: String, scope: UUID, coordinator: EmotePlaybackCoordinator
  ) {
    isVisible = visible
    let consumer = EmoteConsumerRegistry.Consumer.row(scope: scope, message: messageID)
    activeConsumer = visible ? consumer : nil
    coordinator.consumers.set(
      consumer, assets: visible ? Array(assets.values) : nil,
      owner: owner)
  }

  public func exactEmote(at location: CGPoint) -> EmoteDefinition? {
    hitMap.exactValue(at: location)
  }

  public func emote(at location: CGPoint) -> EmoteDefinition? {
    hitMap.value(at: location, padding: 6)
  }
}
