import CoreGraphics

public struct InlineHitRegion<Value: Equatable>: Equatable {
  public let value: Value
  public let rect: CGRect

  public init(value: Value, rect: CGRect) {
    self.value = value
    self.rect = rect
  }
}

@MainActor
public final class InlineHitMap<Value: Equatable> {
  private var regions: [InlineHitRegion<Value>] = []

  public init() {}

  public func replaceRegions(_ newRegions: [InlineHitRegion<Value>]) {
    guard regions != newRegions else { return }

    regions = newRegions
  }

  public func exactValue(
    at point: CGPoint,
    where predicate: (Value) -> Bool = { _ in true }
  ) -> Value? {
    regions.first { predicate($0.value) && $0.rect.contains(point) }?.value
  }

  public func paddedValue(
    at point: CGPoint,
    padding: CGFloat = 5,
    where predicate: (Value) -> Bool = { _ in true }
  ) -> Value? {
    let nearby = regions.filter {
      predicate($0.value) && $0.rect.insetBy(dx: -padding, dy: -padding).contains(point)
    }
    return nearby.min {
      squaredDistance(from: point, to: $0.rect) < squaredDistance(from: point, to: $1.rect)
    }?.value
  }

  public func value(at point: CGPoint, padding: CGFloat = 5) -> Value? {
    exactValue(at: point) ?? paddedValue(at: point, padding: padding)
  }

  private func squaredDistance(from point: CGPoint, to rect: CGRect) -> CGFloat {
    let deltaX = point.x - rect.midX
    let deltaY = point.y - rect.midY
    return deltaX * deltaX + deltaY * deltaY
  }
}
