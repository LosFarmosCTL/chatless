import SwiftUI

extension View {
  func followsChatBottom(when latestEntryID: String?) -> some View {
    modifier(ChatBottomFollowingModifier(latestEntryID: latestEntryID))
  }
}

private struct ChatBottomFollowingModifier: ViewModifier {
  @State private var isFollowingBottom = true
  @State private var isUserScrolling = false
  @State private var scrollPosition = ScrollPosition(edge: .bottom)

  let latestEntryID: String?

  func body(content: Content) -> some View {
    content
      .defaultScrollAnchor(.bottom)
      .defaultScrollAnchor(isFollowingBottom ? .bottom : nil, for: .sizeChanges)
      .scrollPosition($scrollPosition)
      .onScrollPhaseChange { oldPhase, newPhase, context in
        isUserScrolling =
          newPhase == .tracking || newPhase == .interacting || newPhase == .decelerating

        if newPhase == .idle,
          oldPhase == .tracking || oldPhase == .interacting || oldPhase == .decelerating
        {
          let atBottom = Self.isAtBottom(context.geometry)
          isFollowingBottom = atBottom
          if atBottom {
            scrollPosition.scrollTo(edge: .bottom)
          }
        }
      }
      .onScrollGeometryChange(for: Bool.self) { geometry in
        Self.isAtBottom(geometry)
      } action: { _, atBottom in
        if atBottom {
          isFollowingBottom = true
        } else if isUserScrolling {
          isFollowingBottom = false
        }
      }
      .onChange(of: latestEntryID) { oldID, newID in
        guard newID != nil, !isUserScrolling, isFollowingBottom || oldID == nil else { return }

        scrollPosition.scrollTo(edge: .bottom)
      }
  }

  private static func isAtBottom(_ geometry: ScrollGeometry) -> Bool {
    let maxOffsetY = max(
      -geometry.contentInsets.top,
      geometry.contentSize.height + geometry.contentInsets.bottom
        - geometry.containerSize.height
    )
    return (maxOffsetY - geometry.contentOffset.y) <= 16
  }
}
