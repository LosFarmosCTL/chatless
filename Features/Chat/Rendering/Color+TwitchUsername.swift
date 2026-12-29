import Shared
import SwiftUI

extension Color {
  private static let twitchDefaultHexPalette = [
    "#FF0000", "#0000FF", "#008000", "#B22222", "#FF7F50",
    "#9ACD32", "#FF4500", "#2E8B57", "#DAA520", "#D2691E",
    "#5F9EA0", "#1E90FF", "#FF69B4", "#8A2BE2", "#00FF7F",
  ]

  static func chatUsernameColor(
    hex: String?,
    fallbackSeed: String,
    colorScheme: ColorScheme
  ) -> Color {
    if let hex, let readable = readableColor(hex: hex, colorScheme: colorScheme) {
      return readable
    }

    return readableColor(
      hex: twitchDefaultHex(for: fallbackSeed),
      colorScheme: colorScheme
    ) ?? .secondary
  }

  private static func twitchDefaultHex(for seed: String) -> String {
    let normalized = seed.lowercased()
    var hash: UInt64 = 14_695_981_039_346_656_037

    for byte in normalized.utf8 {
      hash ^= UInt64(byte)
      hash &*= 1_099_511_628_211
    }

    let index = Int(hash % UInt64(twitchDefaultHexPalette.count))
    return twitchDefaultHexPalette[index]
  }
}
