import Foundation
import Testing
import Twitch

@testable import Chat

@Suite
struct ChatCheermoteCatalogTests {
  private let catalog = makeSampleCheermoteCatalog()

  @Test(
    "Valid cheermote tokens resolve case-insensitively to highest qualifying tier",
    arguments: [
      ("Cheer1", "Cheer", 1, "1"),
      ("cheer100", "Cheer", 100, "100"),
      ("CHEER999", "Cheer", 999, "100"),
      ("Cheer1000", "Cheer", 1_000, "1000"),
      ("4Head500", "4Head", 500, "100"),
    ]
  )
  func validTokensResolveTier(
    token: String,
    expectedPrefix: String,
    expectedBits: Int,
    expectedTierID: String
  ) throws {
    let match = try #require(catalog.match(token: token))

    #expect(match.cheermote.prefix == expectedPrefix)
    #expect(match.bits == expectedBits)
    #expect(match.tier.id == expectedTierID)
  }

  @Test(
    "Invalid or unknown cheermote tokens do not match",
    arguments: [
      "Cheer", "Cheer0", "Cheer01", "Cheer0100", "100", "Cheer100!", "Unknown100", "Cheer-5",
    ]
  )
  func invalidTokensRejected(token: String) {
    #expect(catalog.match(token: token) == nil)
  }
}

func makeSampleCheermoteCatalog(channelID: String = "channel-1") -> ChannelCheermoteCatalog {
  let scaleSet = Twitch.CheermoteImageScaleSet(
    url1x: "https://example.com/1.gif",
    url1_5x: "https://example.com/1.5.gif",
    url2x: "https://example.com/2.gif",
    url3x: "https://example.com/3.gif",
    url4x: "https://example.com/4.gif"
  )
  let images = Twitch.CheermoteImages(
    dark: .init(animated: scaleSet, staticImages: scaleSet),
    light: .init(animated: scaleSet, staticImages: scaleSet)
  )

  func tier(id: String, minBits: Int, color: String) -> ChatCheermoteTier {
    ChatCheermoteTier(
      tier: Twitch.CheermoteTier(
        minBits: minBits,
        id: id,
        color: color,
        images: images,
        canCheer: true,
        showInBitsCard: true
      )
    )
  }

  let tiers = [
    tier(id: "1000", minBits: 1_000, color: "#1DB2A5"),
    tier(id: "1", minBits: 1, color: "#979797"),
    tier(id: "100", minBits: 100, color: "#9C3EE8"),
  ]

  return ChannelCheermoteCatalog(
    channelID: channelID,
    cheermotes: [
      ChatCheermote(prefix: "Cheer", tiers: tiers),
      ChatCheermote(prefix: "4Head", tiers: tiers),
    ],
    isComplete: true
  )
}
