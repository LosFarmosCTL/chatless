# Navigation, Sheets, Tabs & Semantic Roles

All iOS 18 and 26.0 APIs below work unguarded on an iOS 26.0 floor. Gate iOS 27.0 additions behind `#available(iOS 27.0, *)` with the listed iOS 26 fallback.

## 1. Sheets & Presentations

| Old Workaround | Modern API (`import SwiftUI`) | Floor | Notes & Gotchas |
|---|---|---|---|
| `GeometryReader` + `PreferenceKey` height loops for popovers / regular-width sheets | `.presentationSizing(.fitted)` / `.fitted(horizontal:vertical:)` / `.form` / `.page` on presented content | 18.0 | Sizes popovers and regular-width/iPad sheets automatically without measurement plumbing. On **iPhone (compact width)**, bottom sheets still require `.presentationDetents([.height(...)])`—measuring inner content via `.onGeometryChange` to feed `.presentationDetents([.height(...)])` is fine as long as you do **not** feed the measured height back into the measured view's own `.frame`. Also keep `.presentationDetents` for user-resizable stops (`.medium`, `.large`). Note that scrolling children may not have a useful ideal height—test compact and regular widths. |
| Custom dirty-state drag interceptors or manual dismissal blocking alone | **iOS 27.0:** `.dismissalConfirmationDialog(_:shouldPresent:actions:message:)` | 27.0 | **iOS 26 fallback:** `.interactiveDismissDisabled(hasUnsavedChanges)` + an explicit cancel button that triggers `.confirmationDialog(...)` (does not intercept swipe gestures directly). |
| Custom popover/sheet alignment math on wide layouts | **iOS 27.0:** `.presentationPlacement(.automatic / .leading / .center / .trailing)` | 27.0 | **iOS 26 fallback:** default sheet positioning with `.presentationSizing(...)` or an anchored `.popover`. |

## 2. Navigation & Transitions

| Old Workaround | Modern API (`import SwiftUI`) | Floor | Notes & Gotchas |
|---|---|---|---|
| Custom `ZStack` hero overlays + `matchedGeometryEffect` faking zoom navigation | `.matchedTransitionSource(id:in:)` on `View` (18.0) or `ToolbarContent` / `CustomizableToolbarContent` (26.0) + `.navigationTransition(.zoom(sourceID:in:))` on destination | 18.0 / 26.0 | Attach toolbar source to the `ToolbarItem`, not its inner label. Match stable data IDs in a shared `@Namespace`; avoid duplicate source IDs or removing the source before dismissal. |
| Separate `Bool` + optional state with forced unwrap for programmatic push | `.navigationDestination(item: Binding<D?>) { value in ... }` | 17.0 | Register outside lazy row builders (`LazyVStack` / `List`). |
| Custom opacity fade transition faking cross-fade push | **iOS 27.0:** `.navigationTransition(.crossFade)` (`CrossFadeNavigationTransition`) and `AnyNavigationTransition(_:)` | 27.0 | **iOS 26 fallback:** standard push transition (or `.zoom` only with a real source view and stable ID). Always respect `accessibilityReduceMotion` (note: `accessibilityPrefersCrossFadeTransitions` is **iOS 26.4**). |

## 3. Semantic Button Roles, Empty States & Typed Tabs

| Old Workaround | Modern API (`import SwiftUI`) | Floor | Notes & Gotchas |
|---|---|---|---|
| Generic `"X"` / `"Done"` / `"OK"` toolbar buttons with hardcoded icons/labels | `Button(role: .close, action:)` / `Button(role: .confirm, action:)` (and `.cancel`, `.destructive`) | 26.0 | iOS 26 adds `.close` (dismiss without implying cancellation), `.confirm` (accept/commit), and the label-free `Button(role:action:)` initializer supplying standard localized system labels/glyphs. Keep explicit labels for domain-specific verbs. |
| Hand-rolled "No results" empty states for search | `ContentUnavailableView.search` / `ContentUnavailableView.search(text: query)` | 17.0 | Show only when a search is active and yields zero results—not before the user searches. |
| Soft-deprecated `.tabItem { ... }` + `.tag(...)` | `Tab("Title", systemImage: "...", value: ...) { ... }`, `TabSection("Group") { ... }`, `Tab(role: .search) { ... }` | 18.0 | Unifies selection types across tabs/sections and supplies native iOS 26 Liquid Glass search-tab placement automatically. |
| Hardcoding sidebar/tab bar switches or segmented workarounds | **iOS 27.0:** `TabRole.prominent`, `TabContent.defaultSectionExpansion(_:)`, `.defaultTabBarPlacement(_:)`, `@Environment(\.isTabViewSidebarAvailable)`, `.pickerStyle(.tabs)` | 27.0 | **iOS 26 fallback:** standard `Tab` / `TabSection`, standard adaptive placement, and `.pickerStyle(.segmented)` / `.menu` for local choices. |

## 4. Optional-Item Alerts & Confirmation Dialogs

| Old Workaround | Modern API (`import SwiftUI`) | Floor / SDK Nuance | Notes & Gotchas |
|---|---|---|---|
| Paired `isPresented: Bool` + `pendingItem: Item?` (or soft-deprecated `alert(item:content:)` returning `Alert`) | `.alert(_ titleKey:, item: Binding<T?>, actions: (T) -> A, message: (T) -> M)` and `.confirmationDialog(_ titleKey:, item: Binding<T?>, titleVisibility:, actions: (T) -> A, message: (T) -> M)` | **SDK 27.3 back-deployed to 15.0/16.0** | No `Identifiable` requirement; SwiftUI clears the binding on dismiss. Because Xcode 27.3 exports these via `@export(implementation)`, they compile unguarded for an iOS 26.0 target—**but** older Xcode 26 SDKs lack the declarations. If you need source compatibility with Xcode 26 or follow a strict iOS 27 policy, gate with `#available(iOS 27.0, *)` and fall back to `isPresented:` (derived from `item != nil`) + `presenting: item`. |
| Mapping `Error?` to `Bool` + message string manually | `.alert(error: Binding<E?>, actions: (E) -> A, message: (E) -> M)` | `LocalizedError`: 15.0 (SDK 27.3 back-deployed) / Any `Error`: **27.0** | Gate general `Error` bindings behind `#available(iOS 27.0, *)`; on iOS 26 use a `LocalizedError` wrapper or explicit `isPresented:` + `presenting:`. |

### Conservative Cross-Version Confirmation Dialog Pattern

```swift
private var isConfirming: Binding<Bool> {
    Binding(get: { pendingItem != nil }, set: { if !$0 { pendingItem = nil } })
}

if #available(iOS 27.0, *) {
    trigger.confirmationDialog("Delete item?", item: $pendingItem) { item in
        Button("Delete", role: .destructive) { delete(item) }
    }
} else {
    trigger.confirmationDialog("Delete item?", isPresented: isConfirming, presenting: pendingItem) { item in
        Button("Delete", role: .destructive) { delete(item) }
    }
}
```
