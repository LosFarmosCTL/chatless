import CoreGraphics
import Shared
import Testing

@Suite
@MainActor
struct InlineHitMapTests {
  private enum Target: Equatable {
    case link
    case emote
    case badge
  }

  @Test("Exact hit wins over overlapping padded region on adjacent line")
  func exactHitWinsOverPadded() {
    let map = InlineHitMap<Target>()
    map.replaceRegions([
      InlineHitRegion(value: .link, rect: CGRect(x: 0, y: 0, width: 80, height: 18)),
      InlineHitRegion(value: .emote, rect: CGRect(x: 10, y: 20, width: 24, height: 24)),
    ])

    // Point lies inside the emote (y = 21), which is also within 5pt padding of the link above (y <= 23).
    let tap = CGPoint(x: 20, y: 21)

    #expect(map.exactValue(at: tap) == .emote)
  }

  @Test("Padded hit chooses closest center rather than first region")
  func paddedHitChoosesClosestCenter() {
    let map = InlineHitMap<Target>()
    map.replaceRegions([
      InlineHitRegion(value: .badge, rect: CGRect(x: 0, y: 0, width: 18, height: 18)),
      InlineHitRegion(value: .emote, rect: CGRect(x: 24, y: 0, width: 18, height: 18)),
    ])

    // Gap between x=18 and x=24: x=22 is within 5pt padding of both, but closer to emote (midX=33 vs 9).
    let tap = CGPoint(x: 22, y: 9)

    #expect(map.exactValue(at: tap) == nil)
    #expect(map.paddedValue(at: tap, padding: 5) == .emote)
  }

  @Test("Predicate excludes links from padded hit testing")
  func predicateExcludesLinksFromPadding() {
    let map = InlineHitMap<Target>()
    map.replaceRegions([
      InlineHitRegion(value: .link, rect: CGRect(x: 0, y: 0, width: 80, height: 18))
    ])

    let nearMiss = CGPoint(x: 40, y: 21)
    let nonLinkHit = map.paddedValue(at: nearMiss, padding: 5) { $0 != .link }

    #expect(nonLinkHit == nil)
    #expect(map.exactValue(at: CGPoint(x: 40, y: 10)) == .link)
  }
}
