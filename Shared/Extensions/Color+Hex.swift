import Foundation
import SwiftUI
import UIKit

extension Color {
  /// Creates an sRGB color from RGB, RGBA, RRGGBB, or RRGGBBAA hexadecimal notation.
  public init?(hex value: String) {
    guard let uiColor = Self.parseHexUIColor(value) else { return nil }
    self.init(uiColor: uiColor)
  }

  /// Creates a contrast-adjusted sRGB color from a hex string for text readability.
  public static func readableColor(hex: String, colorScheme: ColorScheme) -> Color? {
    guard let uiColor = parseHexUIColor(hex) else { return nil }
    return Color(uiColor: adjustedForReadability(uiColor, colorScheme: colorScheme))
  }

  private static func parseHexUIColor(_ value: String) -> UIColor? {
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

    return UIColor(
      red: CGFloat(red) / 255,
      green: CGFloat(green) / 255,
      blue: CGFloat(blue) / 255,
      alpha: CGFloat(alpha) / 255
    )
  }

  private static func adjustedForReadability(
    _ color: UIColor,
    colorScheme: ColorScheme
  ) -> UIColor {
    let currentLuminance = relativeLuminance(color)
    let minDarkModeLuminance = 0.21
    let maxLightModeLuminance = 0.18

    switch colorScheme {
    case .dark where currentLuminance < minDarkModeLuminance:
      return adjustHSB(color, targetLuminance: minDarkModeLuminance, lighten: true)
    case .light where currentLuminance > maxLightModeLuminance:
      return adjustHSB(color, targetLuminance: maxLightModeLuminance, lighten: false)
    default:
      return color
    }
  }

  private static func adjustHSB(
    _ color: UIColor,
    targetLuminance: Double,
    lighten: Bool
  ) -> UIColor {
    var hue: CGFloat = 0
    var saturation: CGFloat = 0
    var brightness: CGFloat = 0
    var alpha: CGFloat = 0
    guard color.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha) else {
      return color
    }

    var low = lighten ? Double(brightness) : 0.0
    var high = lighten ? 2.0 : Double(brightness)
    var best = color

    for _ in 0..<10 {
      let mid = (low + high) / 2
      let candidate =
        if mid <= 1.0 {
          UIColor(hue: hue, saturation: saturation, brightness: CGFloat(mid), alpha: alpha)
        } else {
          UIColor(
            hue: hue,
            saturation: saturation * CGFloat(2.0 - mid),
            brightness: 1.0,
            alpha: alpha
          )
        }
      let luminance = relativeLuminance(candidate)
      best = candidate

      if lighten {
        if luminance < targetLuminance { low = mid } else { high = mid }
      } else {
        if luminance > targetLuminance { high = mid } else { low = mid }
      }
    }

    return best
  }

  private static func relativeLuminance(_ color: UIColor) -> Double {
    var red: CGFloat = 0
    var green: CGFloat = 0
    var blue: CGFloat = 0
    var alpha: CGFloat = 0
    guard color.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return 0 }

    return 0.2126 * linearizedChannel(Double(red))
      + 0.7152 * linearizedChannel(Double(green))
      + 0.0722 * linearizedChannel(Double(blue))
  }

  private static func linearizedChannel(_ channel: Double) -> Double {
    channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
  }
}
