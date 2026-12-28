# Liquid Glass & System Chrome

On iOS 26+, system navigation bars, tab bars, toolbars, sheets, and search fields provide Liquid Glass automatically. Audit first by **removing** custom chrome before adding new effects.

## 1. Liquid Glass Audit Checklist

| Old Workaround | Modern iOS 26+ API (`import SwiftUI`) | Notes & Gotchas |
|---|---|---|
| Custom `.background(.bar)`, frosted `VisualEffectView` strips, fake top/bottom blur overlays, or opaque sheet backgrounds recreating system chrome | Remove them; let system bars/sheets provide Liquid Glass | Keep `.bar` or opaque backgrounds only for intentional content contrast or branded surfaces—never layer independent glass over glass. |
| `.buttonStyle(.borderedProminent)` or custom pill backgrounds for floating chrome actions | `.buttonStyle(.glass)` / `.buttonStyle(.glass(.regular.tint(.blue)))` / `.buttonStyle(.glassProminent)` + `.buttonBorderShape(.capsule / .circle / .roundedRectangle)` + `.buttonSizing(_:)` | Preserves system press states, accessibility, and semantic roles. Note: `GlassButtonStyle.init(_ glass:)` is **26.1**, whereas `.buttonStyle(.glass(_:))` is **26.0**. |
| Pre-enclosed SF Symbols (`xmark.circle.fill`, `plus.circle.fill`) inside glass/circular buttons | Use bare glyphs (`xmark`, `plus`) when the control already draws a glass circle/capsule | Visual heuristic (not a deprecation): avoids double-enclosed concentric rings. Keep enclosed symbols outside glass containers when semantically meaningful. |
| Custom `.background(.ultraThinMaterial, in: Capsule())` floating clusters | `.glassEffect(_ glass: Glass = .regular, in shape: some Shape = DefaultGlassEffectShape())` inside `GlassEffectContainer(spacing:)` | Finalize content and `.padding()` **before** `.glassEffect(...)`. Use `.regular.interactive()` only for actually interactive surfaces (`Glass.regular`, `.clear`, `.identity`, `.tint(_:)`, `.interactive(_:)`). |
| Custom `matchedGeometryEffect` hacks to morph floating glass controls | `GlassEffectContainer` + `.glassEffectID(_ id:, in: namespace)` + `.glassEffectUnion(id:namespace:)` + `.glassEffectTransition(_:)` | Note distinct parameter labels: `glassEffectID(_:in:)` vs `glassEffectUnion(id:namespace:)`. `id` must be `Hashable & Sendable`. |
| Hardcoded `cornerRadius - padding` math for nested cards/buttons | `ConcentricRectangle()` / `ConcentricRectangle(corners:isUniform:)` | Automatically tracks the enclosing container/screen corner geometry. |
| Stretching hero artwork with negative padding or manual safe-area offsets | `.backgroundExtensionEffect()` / `.backgroundExtensionEffect(isEnabled:)` | Visually extends background imagery beneath adjacent chrome/sidebars while keeping readable content within safe bounds. |

### Example: Coordinated Floating Glass Controls

```swift
@Namespace private var glassNamespace

GlassEffectContainer(spacing: 12) {
    HStack(spacing: 12) {
        Button("Add", systemImage: "plus", action: add)
            .buttonStyle(.glassProminent)
            .glassEffectID("add", in: glassNamespace)

        if showSecondary {
            Button("Filter", systemImage: "line.3.horizontal.decrease", action: filter)
                .buttonStyle(.glass)
                .glassEffectID("filter", in: glassNamespace)
        }
    }
}
```

## 2. Bars, Scroll Edges, Toolbars & Search

| Old Workaround | Modern iOS 26+ API (`import SwiftUI`) | Notes & Gotchas |
|---|---|---|
| `.overlay(alignment: .bottom)` (obscures last row) or `.safeAreaInset` + custom blur gradient for docked action bars | `.safeAreaBar(edge:alignment:spacing:content:)` | Automatically reserves scroll inset AND coordinates with the system scroll edge effect. Keep `.safeAreaInset` for fixed non-bar content. |
| Manual top/bottom linear gradient masks over `ScrollView` | `.scrollEdgeEffectStyle(_ style: ScrollEdgeEffectStyle?, for edges: Edge.Set)` (`.automatic`, `.soft`, `.hard`) / `.scrollEdgeEffectHidden(_:for:)` | Only hide edge effects if your layout provides equivalent visual separation. |
| Custom `HStack` inside a single `ToolbarItem` to force grouping or separate pills | `ToolbarSpacer(.fixed, placement:)` / `ToolbarSpacer(.flexible, placement:)` | `.fixed` separates distinct glass pill groups; `.flexible` pushes items apart. |
| Trying to strip glass pill chrome from an avatar/badge toolbar item with `.buttonStyle(.plain)` | `.sharedBackgroundVisibility(.hidden)` on `ToolbarContent` / `CustomizableToolbarContent` | Isolates a self-contained element (e.g., user avatar) from the shared toolbar glass capsule. |
| Custom faux search buttons or duplicate search bars in toolbars | `DefaultToolbarItem(kind: .search, placement:)` + `.searchToolbarBehavior(.minimize / .automatic)` | Relocates/collapses the system `.searchable` control cleanly. For dedicated search tabs, use `Tab(role: .search)`. |
| Custom `ToolbarItem(placement: .principal)` `VStack` just to show title + subtitle | `.navigationSubtitle(_:)` | Native iOS 26 subtitle support in navigation bars. |
| Spacer rows or negative padding to adjust `List` section spacing | `.listSectionMargins(_ edges: Edge.Set = .all, _ length: CGFloat?)` | Clean native section margin control. |
| Custom floating mini-player overlays colliding with the tab bar | `.tabBarMinimizeBehavior(.onScrollDown / .onScrollUp / .never / .automatic)` + `.tabViewBottomAccessory { ... }` + `@Environment(\.tabViewBottomAccessoryPlacement)` | **Point-release trap:** plain `.tabViewBottomAccessory { ... }` is **iOS 26.0**, while `.tabViewBottomAccessory(isEnabled:content:)` is **iOS 26.1**! On a 26.0 floor, conditionally attach the plain modifier or gate the `isEnabled:` overload. |

> **Accessibility check:** Always verify Liquid Glass surfaces under light/dark imagery, Increase Contrast, Reduce Transparency, Reduce Motion, and Dynamic Type sizes.
>
> For **iOS 27 toolbar additions** (`ToolbarOverflowMenu`, `.visibilityPriority`, `.topBarPinnedTrailing`, `.toolbarMinimizationBehavior(_:for:)`, `ToolbarPlacement.statusBar`), see `references/ios-27-adoptions.md`. For UIKit `UIGlassEffect` / `UIGlassContainerEffect`, see `references/frameworks-and-uikit.md`.
