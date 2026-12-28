---
name: ios-modern-apis
description: Build, review, and modernize iOS 26+ Swift/SwiftUI apps using current iOS 18, iOS 26, and iOS 27 Apple platform APIs. Use whenever writing new iOS views or features, auditing existing Swift/SwiftUI/UIKit/Foundation/SwiftData/WebKit/AuthenticationServices code for outdated workarounds (GeometryReader hacks, UIViewRepresentable WKWebView, NSObject/#selector NotificationCenter, custom frosted chrome, os_signpost, hardcoded sheet heights, legacy tabItem/alerts), adopting Liquid Glass, or gating iOS 27+ features behind #available(iOS 27.0, *) with an iOS 26 fallback.
---

# Modern iOS APIs (iOS 26+ Baseline, iOS 27+ Opt-In)

Replace obsolete workarounds—especially **non-deprecated idioms that compile without warnings**—with native iOS 18/26/27 APIs. Keep migrations purposeful; never strip a legitimate API (`GeometryReader` for a synchronous drawing surface, `UIViewRepresentable` for an unsupported delegate, `ScrollViewReader` for a stable one-shot jump) just to chase novelty.

## Target Policy

1. **iOS 26.0+ deployment floor.** Use iOS 18 and iOS 26.0 APIs directly. Do **not** add pre-iOS 26 `#available` branches or legacy fallbacks.
2. **iOS 27.0+ behind `#available(iOS 27.0, *)` with a working iOS 26 fallback.** Adopt iOS 27 APIs when they meaningfully improve UX or remove brittle glue. Keep data/actions outside the branch, use a separate `@available(iOS 27.0, *)` view type when storing 27-only property wrappers/macros (e.g., sectioned `@Query`), and explicitly call out the fallback path for testing.
3. **Respect point-release gates.** Never assume `26.1`, `26.2`, `26.4`, `27.1`, `27.2`, or `27.3` APIs work unguarded under a `26.0` or `27.0` floor (see `references/ios-27-adoptions.md`).
4. **Verify signatures against the local SDK.** Before writing unfamiliar or newly introduced APIs, confirm exact names, parameter labels, and availability with `scripts/sdk-search.sh` (or `xcrun swift-symbolgraph-extract` for Objective-C/Clang-only frameworks like `BackgroundTasks` and `UIUpdateLink`/`UIGlassEffect`).

## Audit & SDK Verification Workflow

1. Scan target Swift files against the red-flag table below and read only the matching `references/*.md` files.
2. Verify unfamiliar symbols, parameter labels, or availability floors in the local Xcode SDK via [`scripts/sdk-search.sh`](scripts/sdk-search.sh):
   ```bash
   scripts/sdk-search.sh -m SwiftUI toolbarMinimizationBehavior
   scripts/sdk-search.sh -m Foundation -a 26 MainActorMessage
   scripts/sdk-search.sh -m SwiftData -a 27
   ```
3. Keep every iOS 27+ adoption behind `#available(iOS 27.0, *)` (or exact point-release gate `27.1`/`27.2`/`27.3`), verify both branches compile against the iOS 26.0 deployment target, and call out the fallback path for testing.

## Red-Flag Trigger Table

When you see or are about to write any pattern below, read the linked reference before proceeding:

| Code Smell / Old Workaround | Modern Replacement to Check | Reference |
|---|---|---|
| `GeometryReader` + `PreferenceKey` for size, scroll offset, or row visibility | `.onScrollGeometryChange`, `.onScrollVisibilityChange`, `.onGeometryChange`, `.visualEffect`, `.containerRelativeFrame`, `Layout` | [scroll-and-layout.md](references/scroll-and-layout.md) |
| `.onGeometryChange` for scroll offset, or feeding measured size back into the measured view's own `.frame` | `.onScrollGeometryChange` for scroll; `.presentationSizing(.fitted)` for popovers/iPad sheets (`.onGeometryChange` → `.presentationDetents([.height(...)])` is fine for compact iPhone sheets); `Layout` for placement | [scroll-and-layout.md](references/scroll-and-layout.md) |
| `ScrollViewReader` for continuous position/snapping, chat-bottom hacks, `showsIndicators: false`, `Section(header:)`/`(footer:)` | `ScrollPosition`, `.defaultScrollAnchor(_:for:)`, `.scrollTargetBehavior`, `.contentMargins`, `.scrollIndicators(.hidden)`, `Section("Title") {}` / trailing `header:`/`footer:` | [scroll-and-layout.md](references/scroll-and-layout.md) |
| Custom `.background(.bar)` / blur strips, fake top/bottom fades, `.borderedProminent` chrome, `.circle.fill` in glass buttons | Native Liquid Glass, `.buttonStyle(.glass)` / `.glassProminent`, `.glassEffect`, `GlassEffectContainer`, `.safeAreaBar`, `ToolbarSpacer`, `DefaultToolbarItem(kind: .search)`, `ConcentricRectangle` | [liquid-glass-and-chrome.md](references/liquid-glass-and-chrome.md) |
| Geometry-measured iPad/popover sheet heights, `.tabItem`, manual hero overlays, generic `"Done"`/`"X"` dismiss buttons | `.presentationSizing`, `Tab`/`TabSection`/`Tab(role: .search)`, `.matchedTransitionSource` + `.navigationTransition(.zoom/.crossFade)`, `Button(role: .close/.confirm)` | [navigation-sheets-and-roles.md](references/navigation-sheets-and-roles.md) |
| `UITextView` wrapper for rich text, `UIViewRepresentable` + `WKWebView`, `ASWebAuthenticationSession` delegate/context glue | `TextEditor` (`AttributedString` + `AttributedTextSelection`), `WebView`/`WebPage`, `@Environment(\.webAuthenticationSession)` with typed `Callback` | [text-web-and-auth.md](references/text-web-and-auth.md) |
| `NSObject` + `@objc` + `#selector` `NotificationCenter`, `withObservationTracking` loops, manual `AnimatablePair`, `os_signpost`/`print`, manual calendar math | `NotificationCenter.MainActorMessage` / `AsyncMessage`, `Observations`, `@Animatable`, `Logger` + `OSSignposter`, `Calendar.RecurrenceRule`, SwiftData `#Unique`/`#Index`/inheritance | [system-observation-and-data.md](references/system-observation-and-data.md) |
| Custom drag-to-reorder outside `List`, custom swipe-action gestures, bespoke HTTP `URLSession` image cache, manual toolbar overflow | iOS 27 `.reorderable()`/`.reorderContainer`, `.swipeActionsContainer()`, `AsyncImage(request:)`, `ToolbarOverflowMenu`, `toolbarMinimizationBehavior(_:for:)` (`#available(iOS 27.0, *)` + 26 fallback) | [ios-27-adoptions.md](references/ios-27-adoptions.md) |
| Manual `UIKit` trait sync, `CADisplayLink`/timers for UI updates, bespoke paywalls/tips/geocoding/alarms/LLM scraping | `UITraitBridgedEnvironmentKey`, `UIHostingSceneDelegate`, `UIUpdateLink`, `FoundationModels`, `TipKit`, `StoreKit`, `Charts`, `PhotosUI`, `MapKit`, `CoreLocation`, `AlarmKit`, `Translation`, `AppIntents` | [frameworks-and-uikit.md](references/frameworks-and-uikit.md) |

## Optional Apple Xcode Companion Skills

This skill is self-contained. If Apple's Xcode-exported skills are also installed (`xcrun agent skills export`), consult them for deep runtime/compiler internals not duplicated here:
- **`swiftui-specialist`** — view identity, `@Observable` invalidation tuning, and the full 166-entry `soft-deprecated-apis.md` signature table.
- **`swiftui-whats-new-27`** — SDK 27 `@State` macro definite-initialization errors and `ContentBuilder` unification fixes (note: verify toolbar minimization spelling as `toolbarMinimizationBehavior(_:for:)` via `scripts/sdk-search.sh`).
- **`foundation-models-specialist`** / **`app-intents-whats-new-27`** — deep domain workflows when building extensive Apple Intelligence or App Intents integrations.
