import SwiftUI

private struct FittedSheetModifier: ViewModifier {
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @State private var contentHeight: CGFloat?

  func body(content: Content) -> some View {
    ScrollView {
      content
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { geometry in
          geometry.size.height
        } action: { newHeight in
          guard newHeight > 0 else { return }
          contentHeight = newHeight
        }
    }
    .scrollBounceBehavior(.basedOnSize)
    .presentationDetents(detents)
    .presentationSizing(.fitted)
  }

  private var detents: Set<PresentationDetent> {
    guard horizontalSizeClass == .compact else { return [.large] }
    guard let contentHeight else { return [.medium] }
    return [.height(contentHeight), .large]
  }
}

extension View {
  public func fittedSheet() -> some View {
    modifier(FittedSheetModifier())
  }
}
