import Foundation
import SwiftUI

extension Color {
  private struct RGBAComponents {
    let red: Double
    let green: Double
    let blue: Double
    let alpha: Double
  }

  /// Creates an sRGB color from RGB, RGBA, RRGGBB, or RRGGBBAA hexadecimal notation.
  public init?(hex value: String) {
    guard let components = Self.parseHexComponents(value) else { return nil }

    self.init(
      .sRGB,
      red: components.red,
      green: components.green,
      blue: components.blue,
      opacity: components.alpha
    )
  }

  /// Creates a contrast-adjusted sRGB color from a hex string for text readability.
  public static func readableColor(hex: String, colorScheme: ColorScheme) -> Color? {
    guard let components = parseHexComponents(hex) else { return nil }

    let adjusted = adjustedForReadability(components, colorScheme: colorScheme)
    return Color(
      .sRGB,
      red: adjusted.red,
      green: adjusted.green,
      blue: adjusted.blue,
      opacity: adjusted.alpha
    )
  }

  private static func parseHexComponents(_ value: String) -> RGBAComponents? {
    let value = value.trimmingCharacters(in: .whitespacesAndNewlines)
    let hex = value.hasPrefix("#") ? String(value.dropFirst()) : value

    guard
      hex.utf8.allSatisfy({
        (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0)
      }), let number = UInt64(hex, radix: 16)
    else { return nil }

    let red: UInt64
    let green: UInt64
    let blue: UInt64
    let alpha: UInt64

    switch hex.count {
    case 3:
      red = ((number >> 8) & 0xf) * 17
      green = ((number >> 4) & 0xf) * 17
      blue = (number & 0xf) * 17
      alpha = 255
    case 4:
      red = ((number >> 12) & 0xf) * 17
      green = ((number >> 8) & 0xf) * 17
      blue = ((number >> 4) & 0xf) * 17
      alpha = (number & 0xf) * 17
    case 6:
      red = (number >> 16) & 0xff
      green = (number >> 8) & 0xff
      blue = number & 0xff
      alpha = 255
    case 8:
      red = (number >> 24) & 0xff
      green = (number >> 16) & 0xff
      blue = (number >> 8) & 0xff
      alpha = number & 0xff
    default:
      return nil
    }

    return RGBAComponents(
      red: Double(red) / 255,
      green: Double(green) / 255,
      blue: Double(blue) / 255,
      alpha: Double(alpha) / 255
    )
  }

  private static func adjustedForReadability(
    _ components: RGBAComponents,
    colorScheme: ColorScheme
  ) -> RGBAComponents {
    let currentLuminance = relativeLuminance(components)
    let minDarkModeLuminance = 0.21
    let maxLightModeLuminance = 0.18

    switch colorScheme {
    case .dark where currentLuminance < minDarkModeLuminance:
      return adjustLightness(
        components, targetLuminance: minDarkModeLuminance, lighten: true
      )
    case .light where currentLuminance > maxLightModeLuminance:
      return adjustLightness(
        components, targetLuminance: maxLightModeLuminance, lighten: false
      )
    default:
      return components
    }
  }

  private static func adjustLightness(
    _ components: RGBAComponents,
    targetLuminance: Double,
    lighten: Bool
  ) -> RGBAComponents {
    let (hue, saturation, lightness) = rgbToHSL(components)
    var low = lighten ? lightness : 0.0
    var high = lighten ? 1.0 : lightness
    var best = components

    for _ in 0..<10 {
      let mid = (low + high) / 2
      let candidate = hslToRGB(
        hue: hue, saturation: saturation, lightness: mid, alpha: components.alpha
      )
      let luminance = relativeLuminance(candidate)
      best = candidate

      if lighten {
        if luminance < targetLuminance {
          low = mid
        } else {
          high = mid
        }
      } else {
        if luminance > targetLuminance {
          high = mid
        } else {
          low = mid
        }
      }
    }

    return best
  }

  private static func relativeLuminance(_ components: RGBAComponents) -> Double {
    0.2126 * linearizedChannel(components.red)
      + 0.7152 * linearizedChannel(components.green)
      + 0.0722 * linearizedChannel(components.blue)
  }

  private static func linearizedChannel(_ channel: Double) -> Double {
    channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
  }

  private static func rgbToHSL(_ components: RGBAComponents) -> (Double, Double, Double) {
    let maxChannel = max(components.red, components.green, components.blue)
    let minChannel = min(components.red, components.green, components.blue)
    let lightness = (maxChannel + minChannel) / 2
    let delta = maxChannel - minChannel

    guard delta > 0 else { return (0, 0, lightness) }

    let saturation =
      lightness > 0.5
      ? delta / (2 - maxChannel - minChannel)
      : delta / (maxChannel + minChannel)

    let hue: Double
    if maxChannel == components.red {
      hue =
        ((components.green - components.blue) / delta
          + (components.green < components.blue ? 6 : 0)) / 6
    } else if maxChannel == components.green {
      hue = ((components.blue - components.red) / delta + 2) / 6
    } else {
      hue = ((components.red - components.green) / delta + 4) / 6
    }

    return (hue, saturation, lightness)
  }

  private static func hslToRGB(
    hue: Double,
    saturation: Double,
    lightness: Double,
    alpha: Double
  ) -> RGBAComponents {
    guard saturation > 0 else {
      return RGBAComponents(red: lightness, green: lightness, blue: lightness, alpha: alpha)
    }

    let upperBound =
      lightness < 0.5
      ? lightness * (1 + saturation)
      : lightness + saturation - lightness * saturation
    let lowerBound = 2 * lightness - upperBound

    return RGBAComponents(
      red: hueToRGB(lowerBound: lowerBound, upperBound: upperBound, channelHue: hue + 1.0 / 3.0),
      green: hueToRGB(lowerBound: lowerBound, upperBound: upperBound, channelHue: hue),
      blue: hueToRGB(lowerBound: lowerBound, upperBound: upperBound, channelHue: hue - 1.0 / 3.0),
      alpha: alpha
    )
  }

  private static func hueToRGB(
    lowerBound: Double,
    upperBound: Double,
    channelHue: Double
  ) -> Double {
    var value = channelHue
    if value < 0 { value += 1 }
    if value > 1 { value -= 1 }
    if value < 1.0 / 6.0 { return lowerBound + (upperBound - lowerBound) * 6 * value }
    if value < 1.0 / 2.0 { return upperBound }
    if value < 2.0 / 3.0 {
      return lowerBound + (upperBound - lowerBound) * (2.0 / 3.0 - value) * 6
    }
    return lowerBound
  }
}
