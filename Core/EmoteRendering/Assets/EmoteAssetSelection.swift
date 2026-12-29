import Emotes

struct EmoteAssetSelection: Equatable {
  let key: EmoteRenderKey
  let variant: EmoteAssetVariant

  var requestedPixelHeight: Int { key.decodedPixelHeight }

  init?(
    definition: EmoteDefinition,
    pixelHeight: Int,
    usesHighestScale: Bool = false,
    theme: EmoteTheme = .dark
  ) {
    let requiredHeight = max(pixelHeight, 1)

    guard
      let variant = usesHighestScale
        ? definition.variants(for: theme).last
        : definition.variant(forPixelHeight: requiredHeight, theme: theme)
    else { return nil }

    self.variant = variant
    key = EmoteRenderKey(
      asset: EmoteAssetKey(emoteID: definition.id, variantURL: variant.url),
      decodedPixelHeight: usesHighestScale
        ? variant.pixelHeight : min(requiredHeight, variant.pixelHeight)
    )
  }
}
