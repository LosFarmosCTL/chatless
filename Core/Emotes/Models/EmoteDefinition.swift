import Foundation

public enum EmoteTheme: String, Hashable, Sendable {
  case dark
  case light
}

public enum EmoteKind: String, Hashable, Sendable {
  case emote
  case cheermote
}

public struct EmoteDefinition: Hashable, Identifiable, Sendable {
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
