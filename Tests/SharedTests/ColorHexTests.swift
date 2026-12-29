import Foundation
import Shared
import SwiftUI
import Testing
import UIKit

@Suite
struct ColorHexTests {
  @Test(
    "Invalid hex strings return nil",
    arguments: ["", "#", "#FF", "#FFFFF", "#1234567", "#GGGGGG", "not-a-color"]
  )
  func invalidHexStrings(input: String) {
    #expect(Color(hex: input) == nil)
    #expect(Color.readableColor(hex: input, colorScheme: .dark) == nil)
  }

  @Test(
    "Valid hex notations parse to identical sRGB color",
    arguments: ["#F0A", "F0A", "#FF00AA", "ff00aa", "#FF00AAFF", "  #FF00AA  "]
  )
  func validHexNotations(input: String) throws {
    let color = try #require(Color(hex: input))
    let components = try #require(srgbComponents(of: color))

    #expect(abs(components.red - 1.0) < 0.01)
    #expect(abs(components.green - 0.0) < 0.01)
    #expect(abs(components.blue - (170.0 / 255.0)) < 0.01)
  }

  @Test(
    "Dark mode lightens unreadable dark colors to meet luminance floor",
    arguments: ["#000000", "#0000FF", "#191970", "#8B0000", "#222222"]
  )
  func darkModeLightensDarkColors(hex: String) throws {
    let adjusted = try #require(Color.readableColor(hex: hex, colorScheme: .dark))
    let luminance = try #require(relativeLuminance(of: adjusted))

    #expect(luminance >= 0.20)
  }

  @Test(
    "Light mode darkens unreadable bright colors below luminance ceiling",
    arguments: ["#FFFFFF", "#FFFF00", "#00FF00", "#00FFFF", "#E6E6FA"]
  )
  func lightModeDarkensBrightColors(hex: String) throws {
    let adjusted = try #require(Color.readableColor(hex: hex, colorScheme: .light))
    let luminance = try #require(relativeLuminance(of: adjusted))

    #expect(luminance <= 0.19)
  }

  @Test("Already readable colors are preserved unchanged")
  func readableColorsPreserved() throws {
    let original = try #require(Color(hex: "#FF69B4"))
    let adjustedDark = try #require(Color.readableColor(hex: "#FF69B4", colorScheme: .dark))

    let origRGB = try #require(srgbComponents(of: original))
    let adjRGB = try #require(srgbComponents(of: adjustedDark))

    #expect(abs(origRGB.red - adjRGB.red) < 0.001)
    #expect(abs(origRGB.green - adjRGB.green) < 0.001)
    #expect(abs(origRGB.blue - adjRGB.blue) < 0.001)
  }

  private func srgbComponents(
    of color: Color
  ) -> (red: Double, green: Double, blue: Double)? {
    var red: CGFloat = 0
    var green: CGFloat = 0
    var blue: CGFloat = 0
    var alpha: CGFloat = 0
    guard UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha) else {
      return nil
    }
    return (Double(red), Double(green), Double(blue))
  }

  private func relativeLuminance(of color: Color) -> Double? {
    guard let rgb = srgbComponents(of: color) else { return nil }
    func linearize(_ value: Double) -> Double {
      value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }
    return 0.2126 * linearize(rgb.red)
      + 0.7152 * linearize(rgb.green)
      + 0.0722 * linearize(rgb.blue)
  }
}
