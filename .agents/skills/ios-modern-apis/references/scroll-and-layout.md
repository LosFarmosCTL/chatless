# Scroll, Geometry & Layout

Replace `GeometryReader` + `PreferenceKey` plumbing with narrow, purpose-built SwiftUI observers and layout protocols. All APIs below are available unguarded on iOS 26.0+ unless marked with a higher floor.

## 1. Choosing the Smallest Geometry / Scroll Signal

| Old Workaround | Modern API (`import SwiftUI`) | Floor | Notes & Gotchas |
|---|---|---|---|
| `GeometryReader` + `.onAppear` for impressions / autoplay | `.onScrollVisibilityChange(threshold: 0.5) { isVisible in ... }` | 18.0 | `.onAppear` fires during lazy prefetch. Deduplicate analytics and stop work on disappear. |
| Tracking visible row IDs via child `PreferenceKey` | `.scrollTargetLayout()` on stack + `.onScrollTargetVisibilityChange(idType: ID.self, threshold: 0.5) { ids in ... }` on `ScrollView` | 18.0 | Use stable data IDs that survive reorders. |
| `GeometryReader` in scroll content reading `frame(in: .named(...))` | `.onScrollGeometryChange(for: T.self, of: { geo in ... }, action: { old, new in ... })` | 18.0 | Attach directly to the `ScrollView`. Project to a small `Equatable` value (`Bool`, bucket, header height)—never publish raw pixel offsets to `@Observable` or `Environment`. Pull-past-top check: `geo.contentOffset.y + geo.contentInsets.top < 0`. |
| Detecting drag vs deceleration via `DragGesture` / `UIScrollViewDelegate` | `.onScrollPhaseChange { oldPhase, newPhase in ... }` (or 3-arg overload with `ScrollPhaseChangeContext`) | 18.0 | Distinguishes `.idle`, `.tracking`, `.interacting`, `.decelerating`, `.animating`. |
| Background `GeometryReader` + `PreferenceKey` to measure a single view | `.onGeometryChange(for: T.self, of: { proxy in ... }, action: { newValue in ... })` (16.0) / `{ old, new in ... }` (18.0) | 16.0 / 18.0 | `T` must conform to `Equatable & Sendable`. **Never** write the measured size back into the measured view's own `.frame` (causes layout feedback loops). Use `.onScrollGeometryChange` for scroll offsets and `.presentationSizing(.fitted)` for popovers and regular-width/iPad sheets. On **iPhone (compact width)**, bottom sheets still require `.presentationDetents([.height(...)])`—measuring inner content via `.onGeometryChange` to feed `.presentationDetents([.height(...)])` is fine as long as the measured height is **not** written back into the measured view's own `.frame`. |
| `GeometryReader` solely to drive parallax, scale, blur, or rotation | `.visualEffect { content, proxy in ... }` or `.scrollTransition(_:axis:transition:)` | 17.0 | Runs without a state update round-trip. |
| `GeometryReader` solely to size a view to a fraction/column count of the viewport | `.containerRelativeFrame(_:alignment:)` / `.containerRelativeFrame(_:count:span:spacing:alignment:)` | 17.0 | Sizes relative to the nearest eligible container (`ScrollView`, window, navigation column), not an arbitrary parent `VStack`. |
| Measuring sibling frames with `PreferenceKey` to align or wrap items | `Layout` (`sizeThatFits` / `placeSubviews`) and `AnyLayout` | 16.0 | `AnyLayout` switches layout containers at runtime while preserving child view identity. |

**When `GeometryReader` is still valid:** Keep `GeometryReader` when content synchronously needs proposed bounds on first pass (e.g., a custom `Canvas`/drawing surface) and keep `PreferenceKey` when aggregating values across distinct sibling subtrees.

### Example: Inset-Aware Threshold + Programmatic Scroll

```swift
struct FeedView: View {
    @State private var position = ScrollPosition(edge: .top)
    @State private var pastHeader = false

    var body: some View {
        ScrollView {
            LazyVStack {
                ForEach(items) { item in ItemRow(item: item) }
            }
            .scrollTargetLayout()
        }
        .scrollPosition($position)
        .defaultScrollAnchor(.center, for: .alignment)
        .onScrollGeometryChange(for: Bool.self) { geo in
            geo.contentOffset.y + geo.contentInsets.top > 160
        } action: { _, isPast in
            pastHeader = isPast
        }
        .overlay(alignment: .bottomTrailing) {
            if pastHeader {
                Button("Top", systemImage: "arrow.up") {
                    position.scrollTo(edge: .top)
                }
                .buttonStyle(.glass)
            }
        }
    }
}
```

## 2. Scroll Position, Anchoring, Snapping & Margins

| Old Workaround | Modern API (`import SwiftUI`) | Floor | Notes & Gotchas |
|---|---|---|---|
| `ScrollViewReader` for continuous tracking or edge/point scrolling | `@State var position = ScrollPosition(...)` + `.scrollPosition($position, anchor:)` | 18.0 | Supports `scrollTo(id:anchor:)`, `scrollTo(edge:)`, `scrollTo(point:)`, `scrollTo(x:y:)`, and `position.isPositionedByUser`. Simple ID binding `.scrollPosition(id:anchor:)` is 17.0. Keep `ScrollViewReader` if an existing one-shot `scrollTo` is clean and stable. |
| Flipping chat lists upside down or guessing initial bottom scroll | `.defaultScrollAnchor(_ anchor: UnitPoint?, for role: ScrollAnchorRole)` | 18.0 | Roles: `.initialOffset` (start position), `.sizeChanges` (anchor during resize/keyboard), `.alignment` (position when content is smaller than viewport). Using role-less `.defaultScrollAnchor(.bottom)` also shifts resize behavior; specify the role explicitly. |
| Custom `DragGesture` snapping or `UIScrollView` swizzling | `.scrollTargetBehavior(.paging)` or `.scrollTargetBehavior(.viewAligned(limitBehavior:anchor:))` + `.scrollTargetLayout()` | 17.0 / 26.0 | The `anchor: UnitPoint?` overloads on `.viewAligned` are **iOS 26.0**. |
| Hidden spacer rows or manual insets conflicting with scroll indicators | `.contentMargins(_:_:for:)` (`.scrollContent` / `.scrollIndicators`), `.safeAreaPadding(_:_:)`, `.safeAreaInset(edge:alignment:spacing:content:)` | 15.0 / 17.0 | Use `.contentMargins` to inset content independently from indicators, `.safeAreaPadding` to shrink safe area, and `.safeAreaInset` (or iOS 26 `.safeAreaBar`) for overlay chrome. |
| Soft-deprecated `ScrollView(..., showsIndicators: false)` | `ScrollView(...) { ... }.scrollIndicators(.hidden)` | 16.0 | `.scrollIndicators(_:axes:)` supersedes the `showsIndicators:` initializer parameter and works consistently on `ScrollView`, `List`, and `TextEditor`. |

## 3. Custom Containers & Environment Boilerplate

| Old Workaround | Modern API (`import SwiftUI`) | Floor | Notes |
|---|---|---|---|
| Reflecting on `TupleView` or mirroring children in an array to build custom containers | `ForEach(subviews: content) { subview in ... }`, `ForEach(sections: content) { section in ... }`, `Group(subviews:)`, `Group(sections:)`, `ContainerValues` + `.containerValue(_:_:)` | 18.0 | Inspects real SwiftUI subviews/sections cleanly and passes per-child metadata via `ContainerValues`. |
| Boilerplate `EnvironmentKey` / `TransactionKey` / `ContainerValues` key structs | `@Entry var myValue: MyType = defaultValue` | Toolchain macro | Works in `EnvironmentValues`, `Transaction`, `ContainerValues`, and `FocusedValues`. Use stable defaults. |
| Soft-deprecated `Section(header: Text("Title")) { ... }` / `Section(footer: ...) { ... }` | `Section("Title") { ... }` or `Section { ... } header: { ... } footer: { ... }` | 15.0 | Prefer the string/localized title shorthand or trailing `header:` / `footer:` view-builder closures over the legacy pre-builder `header:`/`footer:` initializers. |

## 4. iOS 27+ & Point-Release Layout Additions

Guard these explicitly—do **not** assume a `26.0` or `27.0` floor covers point releases:

- **iOS 27.0:** `.ignoresSafeArea(_ regions:edges:alignment:)` — adds alignment for decorative full-bleed backgrounds. *iOS 26 fallback:* 2-arg `.ignoresSafeArea(_:edges:)` with a separate `.frame(..., alignment:)`.
- **iOS 27.1:** `ArrangementView(primary:secondary:)` + `.arrangementViewStyle(_:)`, `.onHingeChange(isEnabled:_:)`, `GeometryProxy.reservedRegions(kind:options:layoutDirectionBehavior:)`. *iOS 26 fallback:* adaptive stacks, `NavigationSplitView`, and standard safe areas (never infer device hinge state from aspect ratio).
- **iOS 27.3:** `.scrollGestureAxisLock(_:)` (`.automatic`, `.directional`, `.disabled`). *iOS 26/27.0 fallback:* default scroll axis behavior.
