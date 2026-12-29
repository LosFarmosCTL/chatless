import Foundation

public struct EmoteOccurrence: Hashable, Sendable {
  public let base: EmoteDefinition
  public let overlays: [EmoteDefinition]

  public init(base: EmoteDefinition, overlays: [EmoteDefinition] = []) {
    self.base = base
    self.overlays = overlays
  }

  public var definitions: [EmoteDefinition] { [base] + overlays }
}

public enum EmoteSourceFragment: Hashable, Sendable {
  case text(String)
  case twitchEmote(name: String, id: String)
}
