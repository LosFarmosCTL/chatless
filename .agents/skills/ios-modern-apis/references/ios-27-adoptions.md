# iOS 27 Adoptions & Point-Release Gates

Use `#available(iOS 27.0, *)` when an iOS 27 API genuinely improves UX or removes brittle custom code, and always ship a tested, functional iOS 26 fallback.

## Gating Rules

1. **Ordinary modifiers/views:** Branch with `if #available(iOS 27.0, *) { ... } else { ... }` at a view-builder boundary. Keep shared state and action closures outside the branch.
2. **Stored 27-only property wrappers/macros or conformances** (e.g., sectioned `@Query`, `Document`): Extract an `@available(iOS 27.0, *)` struct and call it from the `#available` branch.
3. **Never gate inside a `@ToolbarContentBuilder` when branch return types mismatch**—branch around the modified view instead.
4. **Never lump point releases under `26.0` or `27.0`:** Check the point-release matrix at the bottom of this file.

## 1. Reordering Outside `List`

Replaces custom `DragGesture` reordering and hacky `onDrop` index math in `ScrollView` / `LazyVStack` / `LazyVGrid`.

- **iOS 27.0 API (`import SwiftUI`):**
  - `.reorderable()` / `.reorderable(collectionID:)` on `ForEach` (`DynamicViewContent`)
  - `.reorderContainer(for: Item.self, isEnabled: true) { difference in ... }` on an ancestor view (`ReorderDifference<ItemID, CollectionID>` has `.sources: [ItemID]` and `.destination` with `.collectionID` and `.position`: `.before(ItemID)` | `.end`)
  - Overloads exist for explicit `itemID: KeyPath` and multi-collection `in: CollectionID.Type`.
  - **No built-in `apply(difference)` helper exists in the SDK**—apply moves by removing `sources` by stable ID, resolving `.before(targetID)` in the remaining array, and inserting/appending.
- **iOS 26 fallback:** `List` with `.onMove { items.move(fromOffsets: $0, toOffset: $1) }`. For grids where reordering is essential, keep an explicit transfer/drop implementation or move controls.

## 2. Swipe Actions Outside `List` & Presentation Callbacks

Replaces custom horizontal `DragGesture` rows in `ScrollView` / `LazyVStack`.

- **iOS 27.0 API (`import SwiftUI`):**
  - `.swipeActionsContainer()` on the enclosing container (`ScrollView` / stack)
  - `.swipeActions(edge:allowsFullSwipe:content:onPresentationChanged:)` on each row (adds `(Bool) -> Void` visibility callback; keep full-swipe first action safe or set `allowsFullSwipe: false`).
- **iOS 26 fallback:** `List` with standard `.swipeActions(edge:allowsFullSwipe:content:)`, or visible action buttons / `.contextMenu` on custom rows (no exact 26 presentation callback).

## 3. Multi-Selection Drag Containers, Typed Clipboard & Input Kinds

- **iOS 27.0 APIs (`import SwiftUI`):**
  - `.dragContainer(for:in:_:)` + `.draggable(containerItemID:containerNamespace:)` + `.dragContainerSelection(_:containerNamespace:)` + `.onDragSessionUpdated(_:)` + `.dragConfiguration(_:)` + `.onDropSessionUpdated(_:)` + `.dropConfiguration(_:)` (note: `dropDestination(for:isEnabled:action:)` with `DropSession` is **iOS 26.0**).
  - Typed clipboard: `.copyable(_:)`, `.cuttable(for:action:)`, `.pasteDestination(for:action:validator:)`.
  - Input filtering: `GestureInputKinds` (`.directTouch`, `.indirectTouch`, `.pencil`, `.pointer`, `.all`) on `TapGesture(count:inputKinds:)`, `DragGesture(minimumDistance:coordinateSpace:inputKinds:)`, `.onTapGesture(count:coordinateSpace:inputKinds:perform:)`, `.onLongPressGesture(..., inputKinds:...)`.
- **iOS 26 fallback:** iOS 16 `.draggable(_:)` + iOS 26 `.dropDestination(for:isEnabled:action:)`, explicit Copy/Paste buttons, and unfiltered gestures (or UIKit recognizer if Pencil-vs-touch filtering is critical).

## 4. `AsyncImage` HTTP Caching & Custom `URLSession`

Replaces thin `URLSession` image loaders that only existed to honor HTTP caching or inject a custom `URLSession`.

- **iOS 27.0 API (`import SwiftUI`):**
  - `AsyncImage(request: URLRequest, scale: 1)` (**non-optional** `URLRequest`!)
  - `AsyncImage(request: URLRequest?, scale: 1, content:placeholder:)` and `AsyncImage(request: URLRequest?, scale: 1, transaction:content:)` (accept **optional** `URLRequest?`)
  - `.asyncImageURLSession(_ urlSession: URLSession)` on an ancestor view.
  - **Caveat:** Honors standard HTTP cache headers/policy only—does not provide offline persistence, downsampling, or a decoded bitmap memory cache.
- **iOS 26 fallback:** `AsyncImage(url:)` for simple public images; keep a dedicated cached loader if custom auth headers, offline storage, or downsampling are required (never silently drop headers on iOS 26).

## 5. Adaptive Toolbars, Overflow & Minimization

> **Verified SDK Spelling Warning:** The real iOS 27.0 modifier is **`toolbarMinimizationBehavior(_:for:)`** (type `ToolbarMinimizationBehavior`). The spelling `toolbarMinimizeBehavior` shown in WWDC26 slides and Apple's exported skill fails to compile!

- **iOS 27.0 APIs (`import SwiftUI`):**
  - `ToolbarOverflowMenu { ... }` (in `.toolbar`) or `.toolbarOverflowMenu { ... }` (view modifier)
  - `.visibilityPriority(.high / .low / .automatic / .init(higherThan:) / .init(lowerThan:))` on `ToolbarContent`
  - `ToolbarItemPlacement.topBarPinnedTrailing` (keeps one essential action pinned out of overflow)
  - `.contentMarginsRemoved(_:)` on `ToolbarContent`
  - `.toolbarMinimizationBehavior(_:for:)` (`.onScrollDown`, `.onScrollUp`, `.never`, `.automatic`), `.toolbarMinimizationSafeAreaAdjustment(_:for:)`, `.toolbarMinimizationRestoration(_:for:)` (`.atScrollEdge`)
  - `ToolbarPlacement.statusBar` with `.toolbarVisibility(_:for:)` / `.toolbarColorScheme(_:for:)` (replaces soft-deprecated `.statusBarHidden(_:)`).
- **iOS 26 fallback:** Standard `.topBarTrailing` item + explicit `Menu` for overflow, standard toolbar chrome (`.tabBarMinimizeBehavior` applies only to tab bars), and `.statusBarHidden(_:)` where hiding the status bar is required.

### Compiler-Verified iOS 27 + iOS 26 Fallback Skeleton

```swift
if #available(iOS 27.0, *) {
    ScrollView {
        LazyVStack {
            ForEach(rows) { row in
                RowView(row: row)
                    .swipeActions { Button("Pin") { pin(row) } } onPresentationChanged: { _ in }
            }
            .reorderable()
        }
        .reorderContainer(for: Row.self) { diff in
            applyReorder(diff)
        }
        .swipeActionsContainer()
    }
    .toolbar {
        ToolbarItem(placement: .topBarPinnedTrailing) { Button(role: .confirm, action: save) }
            .visibilityPriority(.high)
        ToolbarOverflowMenu { Button("Export", action: export) }
    }
    .toolbarMinimizationBehavior(.onScrollDown, for: .navigationBar)
} else {
    List {
        ForEach(rows) { row in
            RowView(row: row)
                .swipeActions { Button("Pin") { pin(row) } }
        }
        .onMove { rows.move(fromOffsets: $0, toOffset: $1) }
    }
    .toolbar {
        ToolbarItem(placement: .topBarTrailing) { Button(role: .confirm, action: save) }
        ToolbarItem(placement: .topBarTrailing) {
            Menu("More", systemImage: "ellipsis") { Button("Export", action: export) }
        }
    }
}
```

## 6. Other Notable iOS 27.0 SwiftUI Additions

- **Resource-saving hint:** `@Environment(\.systemPrefersReducedResourceUsage)` (UIKit: `UITraitCollection.systemPrefersReducedResourceUsage` & `UIApplication.SystemPrefersReducedResourceUsageDidChangeMessage`). *iOS 26 fallback:* check `ProcessInfo.isLowPowerModeEnabled` / thermal state per app policy.
- **Snapshot-based documents:** `Document` (`ReadableDocument` + `WritableDocument` + `DocumentReader`/`DocumentWriter` with `@concurrent` read/write and `Subprogress`), superseding soft-deprecated `FileDocument` / `ReferenceFileDocument`. *iOS 26 fallback:* keep `FileDocument` / `ReferenceFileDocument` with a shared file format.
- **Background processing scene modifier:** `Scene.backgroundTask(.processingTask("id")) { ... }`. *iOS 26 fallback:* `BGTaskScheduler.shared.register(...)`.
- **Scene accessories:** `SceneAccessoryContent`, `.sceneAccessory { ... }`, `.onAvailabilityChange(perform:)`, `ExternalNonInteractiveAccessory`. *iOS 26 fallback:* keep controls in-app.
- **SDK 27 source-compatibility heads-up (not an OS gate):** Xcode 27 converts `@State` to a macro (definite initialization / custom `init` conflicts) and unifies `ContentBuilder = ViewBuilder` (occasional type-inference ambiguity). These are compile-time source issues; an `#available` branch will not fix them. If Apple's `swiftui-whats-new-27` skill is installed, consult its `state-macro.md` and `content-builder.md` (or Apple TN3211).

## 7. Point-Release Gate Matrix (Do Not Mis-Gate!)

| Minimum OS | APIs Requiring an Explicit Point-Release `#available` Check |
|---|---|
| **iOS 26.1** | `View.tabViewBottomAccessory(isEnabled:content:)`, `GlassButtonStyle.init(_ glass:)`, `URLRequest.allowsUltraConstrainedNetworkAccess`, `AlarmPresentation.Alert.init(title:secondaryButton:secondaryButtonBehavior:)` (without `stopButton`) |
| **iOS 26.2** | `@Environment(\.credentialDataManager)`, `ASCredentialDataManager` |
| **iOS 26.4** | `View.task(name:executorPreference:...)`, `ToolbarContent.hidden(_:)`, `EnvironmentValues.accessibilityPrefersCrossFadeTransitions` / `.accessibilityReduceHighlightingEffects`, `WebPage.NavigationPreferences.securityRestrictionMode`, `Calendar.RecurrenceRule.recurrences` (`ClosedRange` / `PartialRange*`), `Data.Base64EncodingOptions.base64URLAlphabet` / `.omitPaddingCharacter`, `SystemLanguageModel.tokenCount(for:)`, `TranslationSession.Strategy` & attributed `translate(_:)` |
| **iOS 27.1** | `ArrangementView`, `GeometryProxy.reservedRegions`, `.onHingeChange`, `CameraCaptureAccessory`, `ToolbarContent.axisBehavior`, `.toolbarVerticalBehavior`, `.toolbarVerticalCompressionBehavior`, `UIOverlayArrangement`, `UISplitArrangement` |
| **iOS 27.2** | `.toolbarTitleAlignment(_:)`, `UITraitNavigationTitleAlignment`, `photosReferenceImageViewer(..., adjustedImage:...)`, `FoundationModels.DataEntryRepresentable` |
| **iOS 27.3** | `.scrollGestureAxisLock(_:)`, `.toolbarContainerBehavior(_:)`, `PhotosPicker(..., selectionRange:)` & `.photosPickerTitle`/`.photosPickerPrompt`/`.photosPickerOnPrimaryAction`, `StoreKit` multi-seat sheets, `@AppIntent(.tool)` / `GenerableEntity` / `CardSnippet`, `DeliveredVerificationCodesManager.presentAccountsToSetUp` |
