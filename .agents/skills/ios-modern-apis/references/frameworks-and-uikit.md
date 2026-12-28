# UIKit Interop & Modern App Frameworks

Modern iOS 18 / 26 / 27 framework APIs that replace hand-rolled bridges, delegates, timers, and custom UI. Items marked **[Clang]** are Objective-C header imports (verify via `xcrun swift-symbolgraph-extract`, not `.swiftinterface`).

## 1. UIKit Interoperability (`import UIKit`, plus `import SwiftUI`)

| Old Workaround | Modern API | Floor | Notes & Gotchas |
|---|---|---|---|
| Mirroring values manually between `EnvironmentValues` and `UITraitCollection` | `UITraitBridgedEnvironmentKey` (`read(from:)` / `write(to:value:)`) | 17.0 | Single source of truth across SwiftUI and UIKit boundaries. |
| Manual `registerForTraitChanges` for styling inside update passes | Automatic trait tracking in `layoutSubviews` / `updateProperties()` | 18.0 / 26.0 | Keep `registerForTraitChanges` only for side effects outside tracked update methods. |
| Mixing `@Observable` model reads / styling into `layoutSubviews()` | `UIView` / `UIViewController.updateProperties()`, `setNeedsUpdateProperties()`, `updatePropertiesIfNeeded()` **[Clang]** | 26.0 | Automatically tracks `@Observable` reads in UIKit! Call `super`, invalidate via `setNeedsUpdateProperties()`, and reserve `layoutSubviews()` for geometry. |
| Embedding a full SwiftUI scene via manual `UIWindow` + `UIHostingController` plumbing | `UIHostingSceneDelegate` (`static var rootScene`) + `UISceneSessionActivationRequest(hostingDelegateClass:)` | 26.0 | Keep `UIHostingController` for a single embedded screen inside a UIKit hierarchy. |
| `Timer` or bare `CADisplayLink` for frame-paced UIKit animations | `UIUpdateLink(view:)` / `UIUpdateLink(windowScene:)` **[Clang]** | 18.0 | Explicit lifecycle and update policy (`requiresContinuousUpdates`, `preferredFrameRateRange`); avoids burning frames when idle. |
| Custom `UIVisualEffectView` blur workarounds for floating UIKit controls | `UIGlassEffect(style: .regular / .clear)` + `UIGlassContainerEffect` **[Clang]** | 26.0 | Apply to `UIVisualEffectView`; set `isInteractive` / `tintColor` as needed. |
| Legacy display links or manual scroll-hiding nav bars in UIKit | **iOS 27.0:** `UIWindowScene.displayLink(action:)`, `UINavigationItem.navigationBarMinimization` (`UIBarMinimization`), `UITraitSystemPrefersReducedResourceUsage` · **27.1:** `UIOverlayArrangement`, `UISplitArrangement` · **27.2:** `UITraitNavigationTitleAlignment` | 27.0–27.2 | **iOS 26 fallback:** `UIUpdateLink` / existing `CADisplayLink`, standard navigation chrome, and power/thermal state checks. |

## 2. High-Impact App Frameworks Retiring Older Adapters

### Foundation Models (`import FoundationModels`)
- **iOS 26.0:** `SystemLanguageModel.default` (check `.availability` & `.supportsLocale(_:)`), `LanguageModelSession(model:tools:instructions:)`, `@Generable` + `@Guide` for typed structured output (replaces regex/JSON scraping of raw LLM strings), typed `Tool` calling. Stream snapshots by **replacement**, never string concatenation; serialize requests per session; always provide a non-generative fallback when unavailable.
- **iOS 26.4:** `SystemLanguageModel.tokenCount(for:)` (gate on 26.4; bound inputs manually on 26.0).
- **iOS 27.0:** `LanguageModel`, `LanguageModelExecutor`, `LanguageModelCapabilities`, `DynamicInstructions`, `PrivateCloudComputeLanguageModel` (requires entitlement & approval—`.isAvailable` alone does not verify entitlement; never silently send data off-device), and UIKit image `Attachment(_ uiImage:orientation:)` (`import UIKit`). *iOS 26 fallback:* on-device `SystemLanguageModel.default` with text prompts.

### TipKit (`import TipKit`)
- **iOS 18.0–26.0:** Replace ad hoc `UserDefaults` onboarding flags and competing popovers with `TipGroup(.firstAvailable / .ordered)` (18.0), `Tips.DonationLimit(maximumCount:maximumAge:)` (26.0), `Tip.resetEligibility()` (26.0), `.tipAnchor(_:)` (26.0), and `.tipBackgroundInteraction(_:)` (26.0).

### StoreKit (`import StoreKit` + `import SwiftUI`)
- **iOS 17.0–26.0:** Prefer `SubscriptionStoreView`, `SubscriptionOfferView` (26.0), `.storeProductsTask(for:action:)`, `.subscriptionStatusTask(for:action:)`, `@Environment(\.purchase)`, `Transaction.updates`, and `Transaction.currentEntitlements(for:)` (18.4) over custom price loaders and polling timers. Finish transactions only after delivering entitlements.
- **iOS 27.0 / 27.3:** `AppTransaction.all`, `Product.ProductType.subscriptionBundle` / `.subscriptionSuite`, `.offerCodeRedemption(options:isPresented:onCompletion:)` (returns `Result<VerificationResult<Transaction>, Error>` vs `Void` on 26), and **27.3** multi-seat sheets (`multiSeatInvitationSheet`, `multiSeatDataSharingConsentSheet`). *iOS 26 fallback:* standard verified transactions and single-product offers.

### Charts (`import Charts`)
- **iOS 18.0–26.0:** Replace per-point `ForEach` mark overhead or manual curve sampling with vectorized `LinePlot` / `PointPlot` / `BarPlot` / `AreaPlot` (18.0) and function plots. Use `Chart3D` + `SurfacePlot` + `.chart3DPose` (26.0) instead of custom SceneKit/Metal 3D plots—provide an accessible 2D alternative.

### PhotosUI (`import PhotosUI` + `import SwiftUI`)
- **iOS 16.0+:** `PhotosPicker` + async `PhotosPickerItem.loadTransferable(type:)` (cancel stale loads, handle iCloud errors, avoid decoding many full-res bitmaps concurrently).
- **iOS 27.0 / 27.2 / 27.3:** `.photosPickerSearchText(_:)`, `.photosPickerMetadataOptions(_:)`, `.photosReferenceImageViewer(...)` (`adjustedImage:` **27.2**), `.photosSharedAlbumCreationSheet` / `CustomizationSheet` / `PostingSheet` (27.0), and **27.3** `selectionRange:` + `.photosPickerTitle`/`.photosPickerPrompt`/`.photosPickerButtonType`/`.photosPickerAutomaticDismissDisabled`. *iOS 26 fallback:* standard `PhotosPicker` with external instructions/validation.

### MapKit (`import MapKit` + `import SwiftUI`) & CoreLocation (`import CoreLocation`)
- **MapKit (17.0–26.0):** Replace `MKMapView` wrappers used only for camera/selection/details with `Map(position:selection:)`, `MapCameraPosition`, `.onMapCameraChange(frequency: .onEnd)` (avoid mutating camera inside every update), `MapSelection`, `.mapFeatureSelectionAccessory`, `.mapItemDetailSheet` (18.0), `MKMapItemRequest(placeDescriptor:)` (26.0), and `MapScaleView(alignment:)` (26.0).
- **CoreLocation (17.0–27.0):** Replace `CLLocationManagerDelegate` boilerplate with `CLLocationUpdate.liveUpdates(_:)`, `CLMonitor` (17.0), and `CLServiceSession(authorization:)` (18.0—scope lifetime to feature and `.invalidate()` when done). **iOS 27.0:** `LiveConfiguration.maritime` (*iOS 26 fallback:* `.default`).

### BackgroundTasks, AlarmKit & Translation
- **BackgroundTasks (`import BackgroundTasks`) [Clang]:** iOS 26.0 `BGContinuedProcessingTaskRequest(identifier:title:subtitle:)` for finite foreground user-initiated exports/uploads continuing in background (requires registered identifier & `BGTaskScheduler.supportedResources` for `.gpu`). **iOS 27.0:** async `BGTaskScheduler.shared.submitTaskRequest(_:)` (*iOS 26 fallback:* throwing `submit(_:)`).
- **AlarmKit (`import AlarmKit`):** iOS 26.0 `AlarmManager.shared` (`requestAuthorization()`, `schedule(id:configuration:)`, `alarmUpdates`) replaces polling timers, silent audio loops, and notification-spam hacks for real alarms/timers. **Point-release trap:** `AlarmPresentation.Alert.init` without `stopButton:` is **iOS 26.1** (26.0 requires `stopButton:`). **iOS 27.0:** optional `appEntityIdentifier:` on `AlarmConfiguration`.
- **Translation (`import Translation` + `import SwiftUI`):** `.translationTask` (18.0) + `TranslationSession(installedSource:target:)` & `cancel()` (26.0—works outside views when languages are installed). **Point-release trap:** `TranslationSession.Strategy` (`.highFidelity` / `.lowLatency`) and `translate(_ string: AttributedString)` require **iOS 26.4**.

### AppIntents (`import AppIntents`) & WidgetKit (`import WidgetKit`)
- **AppIntents (18.0–26.0):** Use `static var supportedModes: IntentModes` (26.0, replaces deprecated `openAppWhenRun`), `SnippetIntent`, `requestChoice(between:dialog:content:)`, `.onAppIntentExecution(_:perform:)` (26.0), and `.appEntityIdentifier` (18.4).
  - **iOS 27.0 / 27.3:** `allowedExecutionTargets`, `IntentResponseStream`, `LongRunningIntent`, `IndexedEntityQuery`, `EntityCollection`, `SyncableEntity`, `AppUnionValue`, `SystemShortcut`, `OwnershipProvidingEntity`; **27.3:** `@AppIntent(.tool)`, `GenerableEntity`, `CardSnippet`. *iOS 26 fallback:* standard local intents/queries and 26 snippets.
- **WidgetKit (18.0–27.0):** `ControlWidgetButton`/`ControlWidgetToggle` (18.0), `WidgetPushHandler` + `.pushHandler(_:)` + `.supportedMountingStyles(_:)` + `@Environment(\.levelOfDetail)` (26.0). **iOS 27.0:** `WidgetFamily.systemExtraLargePortrait`, `@Environment(\.isDynamicIslandLimitedInWidth)` (*iOS 26 fallback:* supported families & compact layout).
