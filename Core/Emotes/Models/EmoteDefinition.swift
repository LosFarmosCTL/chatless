import Foundation

public enum EmoteTheme: String, Codable, Hashable, Sendable {
  case dark
  case light
}

public enum EmoteKind: String, Codable, Hashable, Sendable {
  case emote
  case cheermote
}

public struct EmoteDefinition: Codable, Hashable, Identifiable, Sendable {
  public let id: EmoteID
  public let name: String
  public let kind: EmoteKind
  public let variants: [EmoteAssetVariant]
  public let lightVariants: [EmoteAssetVariant]?
  public let isZeroWidth: Bool

  public init(
    id: EmoteID,
    name: String,
    kind: EmoteKind = .emote,
    variants: [EmoteAssetVariant],
    lightVariants: [EmoteAssetVariant]? = nil,
    isZeroWidth: Bool = false
  ) {
    self.id = id
    self.name = name
    self.kind = kind
    self.variants = Self.sorted(variants)
    self.lightVariants = lightVariants.map(Self.sorted)
    self.isZeroWidth = isZeroWidth
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    id = try container.decode(EmoteID.self, forKey: .id)
    name = try container.decode(String.self, forKey: .name)
    kind = try container.decodeIfPresent(EmoteKind.self, forKey: .kind) ?? .emote
    variants = Self.sorted(try container.decode([EmoteAssetVariant].self, forKey: .variants))
    lightVariants = try container.decodeIfPresent(
      [EmoteAssetVariant].self, forKey: .lightVariants
    ).map(Self.sorted)
    isZeroWidth = try container.decode(Bool.self, forKey: .isZeroWidth)
  }

  public func variants(for theme: EmoteTheme) -> [EmoteAssetVariant] {
    if theme == .light, let lightVariants, !lightVariants.isEmpty {
      return lightVariants
    }

    return variants
  }

  public func variant(
    forPixelHeight requiredPixelHeight: Int,
    theme: EmoteTheme = .dark
  ) -> EmoteAssetVariant? {
    let available = variants(for: theme)
    return available.first { $0.pixelHeight >= requiredPixelHeight } ?? available.last
  }

  private static func sorted(_ variants: [EmoteAssetVariant]) -> [EmoteAssetVariant] {
    variants.sorted {
      if $0.pixelHeight == $1.pixelHeight {
        return $0.pixelWidth < $1.pixelWidth
      }

      return $0.pixelHeight < $1.pixelHeight
    }
  }
}
