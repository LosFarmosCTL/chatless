import Emotes
import Foundation
import Twitch

struct ChatCheermoteTier: Codable, Hashable, Sendable {
  let id: String
  let minBits: Int
  let colorHex: String
  let darkVariants: [EmoteAssetVariant]
  let lightVariants: [EmoteAssetVariant]

  init(
    id: String,
    minBits: Int,
    colorHex: String,
    darkVariants: [EmoteAssetVariant],
    lightVariants: [EmoteAssetVariant]
  ) {
    self.id = id
    self.minBits = minBits
    self.colorHex = colorHex
    self.darkVariants = darkVariants
    self.lightVariants = lightVariants
  }

  init(tier: Twitch.CheermoteTier) {
    self.id = tier.id
    self.minBits = tier.minBits
    self.colorHex = tier.color
    self.darkVariants = Self.variants(from: tier.images.dark)
    self.lightVariants = Self.variants(from: tier.images.light)
  }

  func emoteDefinition(prefix: String) -> EmoteDefinition {
    EmoteDefinition(
      id: EmoteID(provider: .twitch, value: "cheermote:\(prefix.lowercased()):\(id)"),
      name: prefix,
      kind: .cheermote,
      variants: darkVariants,
      lightVariants: lightVariants.isEmpty ? nil : lightVariants
    )
  }

  private static func variants(from imageSet: Twitch.CheermoteImageSet) -> [EmoteAssetVariant] {
    let animated = scaleVariants(from: imageSet.animated)
    return animated.isEmpty ? scaleVariants(from: imageSet.staticImages) : animated
  }

  private static func scaleVariants(
    from scales: Twitch.CheermoteImageScaleSet
  ) -> [EmoteAssetVariant] {
    [
      (scales.url1x, 28),
      (scales.url1_5x, 42),
      (scales.url2x, 56),
      (scales.url3x, 84),
      (scales.url4x, 112),
    ].compactMap { rawURL, size in
      URL(string: rawURL).map {
        EmoteAssetVariant(url: $0, pixelWidth: size, pixelHeight: size)
      }
    }
  }
}

struct ChatCheermote: Codable, Hashable, Sendable {
  let prefix: String
  let tiers: [ChatCheermoteTier]

  var lowercasedPrefix: String { prefix.lowercased() }

  init(prefix: String, tiers: [ChatCheermoteTier]) {
    self.prefix = prefix
    self.tiers = tiers.sorted { $0.minBits < $1.minBits }
  }

  init(cheermote: Twitch.Cheermote) {
    self.init(
      prefix: cheermote.prefix,
      tiers: cheermote.tiers.map(ChatCheermoteTier.init(tier:))
    )
  }

  func tier(for bits: Int) -> ChatCheermoteTier? {
    tiers.last { $0.minBits <= bits } ?? tiers.first
  }
}

struct ChatCheermoteMatch: Hashable, Sendable {
  let cheermote: ChatCheermote
  let tier: ChatCheermoteTier
  let bits: Int

  var emoteDefinition: EmoteDefinition {
    tier.emoteDefinition(prefix: cheermote.prefix)
  }
}

struct ChannelCheermoteCatalog: Equatable, Sendable {
  let channelID: String
  let cheermotesByPrefix: [String: ChatCheermote]
  let isComplete: Bool

  init(
    channelID: String,
    cheermotes: [ChatCheermote] = [],
    isComplete: Bool = false
  ) {
    self.channelID = channelID
    self.cheermotesByPrefix = Dictionary(
      cheermotes.map { ($0.lowercasedPrefix, $0) },
      uniquingKeysWith: { first, _ in first }
    )
    self.isComplete = isComplete
  }

  var isEmpty: Bool { cheermotesByPrefix.isEmpty }

  func resolve(prefix: String, bits: Int) -> ChatCheermoteMatch? {
    guard bits > 0,
      let cheermote = cheermotesByPrefix[prefix.lowercased()],
      let tier = cheermote.tier(for: bits)
    else { return nil }

    return ChatCheermoteMatch(cheermote: cheermote, tier: tier, bits: bits)
  }

  func match(token: String) -> ChatCheermoteMatch? {
    guard !cheermotesByPrefix.isEmpty,
      let digitStart = token.lastIndex(where: { !$0.isASCII || !$0.isNumber })
    else { return nil }

    let prefixEnd = token.index(after: digitStart)
    guard prefixEnd < token.endIndex else { return nil }

    let prefix = String(token[..<prefixEnd])
    let digits = String(token[prefixEnd...])

    guard digits.first != "0", let bits = Int(digits), bits > 0 else { return nil }

    return resolve(prefix: prefix, bits: bits)
  }
}
