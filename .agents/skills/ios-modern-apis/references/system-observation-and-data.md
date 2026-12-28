# System Events, Observation, Concurrency, Logging & SwiftData

## 1. Typed `NotificationCenter` Messages (iOS 26.0)

Eliminate `NSObject` + `@objc` + `#selector` observers, stringly-typed `Notification.Name` lookups, and untyped `userInfo` casts (`import Foundation`, plus `import UIKit` for UIKit messages).

**Critical protocol split (verified in SDK 27.3):**
- **`NotificationCenter.MainActorMessage`** (synchronous main-actor delivery): `UIApplication.DidReceiveMemoryWarningMessage` (`.didReceiveMemoryWarning`), `UIApplication.DidBecomeActiveMessage` (`.didBecomeActive`), `UIApplication.DidEnterBackgroundMessage` (`.didEnterBackground`), `UIApplication.WillEnterForegroundMessage`, `UIApplication.WillResignActiveMessage`, `UIResponder.KeyboardWillShowMessage` (`.keyboardWillShow`), `UIResponder.KeyboardWillHideMessage` (`.keyboardWillHide`), `UIScene.*Message`, `UIDevice.*Message`, `UIContentSizeCategory.DidChangeMessage`, `Date.SystemClockDidChangeMessage`, `TimeZone.SystemTimeZoneDidChangeMessage`.
  - Observe with `addObserver(of:for:using:)` ONLY—**there is NO `messages(of:for:)` `AsyncSequence` overload for `MainActorMessage`!**
- **`NotificationCenter.AsyncMessage`** (`Sendable` async delivery): `ProcessInfo.PowerStateDidChangeMessage` (`.powerStateDidChange`), `ProcessInfo.ThermalStateDidChangeMessage` (`.thermalStateDidChange`), `Calendar.CalendarDayChangedMessage`.
  - Observe with `addObserver(of:for:using:)` **or** `NotificationCenter.default.messages(of:for:bufferSize:)` (`AsyncSequence`, default buffer `10`).

**Token lifetime rule:** Always store the returned `NotificationCenter.ObservationToken` (and capture `[weak self]` to avoid retain cycles). Discarding the token ends observation immediately; call `NotificationCenter.default.removeObserver(token)` or release the token to unregister.

```swift
// MainActorMessage — must retain ObservationToken
memoryToken = NotificationCenter.default.addObserver(
    of: UIApplication.self,
    for: .didReceiveMemoryWarning
) { [weak self] _ in
    self?.purgeCaches()
}

// AsyncMessage — streamable via messages(of:for:) inside a cancellable .task
for await _ in NotificationCenter.default.messages(of: ProcessInfo.self, for: .powerStateDidChange) {
    let lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    updatePowerPolicy(lowPower)
}
```

## 2. Observation & Animation

| Old Workaround | Modern API | Floor | Notes & Gotchas |
|---|---|---|---|
| Recursive `withObservationTracking` loops or Combine `@Published` bridges to observe `@Observable` outside views | `Observations { [weak model] in model?.value }` (`import Observation`) | 26.0 | `AsyncSequence` of transactional snapshots. Coalesces intermediate mutations (not a lossless event queue). Cancel the consuming task when the owner ends, and avoid strong-capturing `self` forever. Use `Observations.untilFinished` when termination is data-driven. |
| Continuous `willSet` / `didSet` / `deinit` observation with cancellation | **iOS 27.0:** `withContinuousObservation(options: .didSet) { event in ... }` returning noncopyable `ObservationTracking.Token` (`token.cancel()`) | 27.0 | Retain the `~Copyable` token; consume once to cancel. **iOS 26 fallback:** `Observations { ... }` for state snapshots, or one-shot `withObservationTracking` when pre-mutation invalidation is required. |
| Hand-written `AnimatableData` + nested `AnimatablePair` boilerplate | `@Animatable` macro + `@AnimatableIgnored` (toolchain macro, 13.0 runtime) · `AnimatableValues<each Value>` (26.0) | Toolchain / 26.0 | Use `@Animatable` when stored properties interpolate directly; use `AnimatableValues` (variadic `VectorArithmetic`) for manual multi-value interpolation instead of nested `AnimatablePair`. |

## 3. Structured Logging & Signposts (`import os`)

| Old Workaround | Modern API | Floor | Notes & Gotchas |
|---|---|---|---|
| Scattered `print(...)`, `NSLog`, or raw `OSLog` + `os_signpost(.begin/.end, ...)` | `Logger(subsystem:category:)` + `OSSignposter(logger:)` (`withIntervalSignpost` or `beginInterval` / `defer { endInterval }`) | 14.0 / 15.0 | Preserve privacy annotations on interpolated values. Use `makeSignpostID()` for concurrent overlapping intervals with the same name. Use `import OSLog` only for `OSLogStore` retrieval. |

## 4. Swift 6.2 Concurrency & Foundation

| Old Workaround | Modern API / Feature | Floor | Notes & Gotchas |
|---|---|---|---|
| `Task.detached` just to move CPU work off `@MainActor` (loses cancellation/priority) | `@concurrent` async function (`nonisolated(nonsending)` caller-isolation model in Swift 6.2) | Swift 6.2 | Build/language feature, not an OS gate. Under caller-isolation (`NonisolatedNonsendingByDefault`), `nonisolated async` stays on the caller's actor; mark genuinely parallel/CPU-heavy work `@concurrent` to hop off cleanly while preserving structured cancellation. |
| Scheduling a `Task` and hoping its prefix runs before returning | `Task.immediate { ... }` / `Task.immediateDetached` / `TaskGroup.addImmediateTask` | 26.0 | Runs synchronously up to the first suspension point. Keep the synchronous prefix cheap and consider reentrancy. Also note `Task.name` (26.0 static, 27.0 instance) and `withTaskPriorityEscalationHandler` (26.0). |
| Adding `86_400` seconds or manual `Calendar` loops for recurring dates | `Calendar.RecurrenceRule` (`.daily`/`.weekly`/`.monthly`/`.yearly`) + `.recurrences(of:in:)` | 18.0 (open `Range`) / **26.4** (closed/partial ranges) | Always bound the sequence. **Point-release trap:** `ClosedRange` and `PartialRange*` overloads are **26.4**—use `Range<Date>` on 26.0! |
| Hand-rolled localized relative timestamps or HTTP date formatters | `Date.AnchoredRelativeFormatStyle` (18.0), `Date.HTTPFormatStyle` / `.http` (26.0), `#Expression` macro (18.0) | 18.0 / 26.0 | Keep `.http` wire-format parsing separate from locale-facing UI. |
| Bespoke progress counters / KVO `Progress` trees, raw pointer closures, or unchecked one-shot bridges | **iOS 27.0:** `ProgressManager` / `ProgressReporter` / `Subprogress`, `withContinuation` (`~Copyable` consuming `Continuation`), `withTaskCancellationShield`, `ContiguousBytes.withBytes` (`RawSpan`) | 27.0 | **iOS 26 fallbacks:** `Foundation.Progress` or actor counter; `withChecked(Throwing)Continuation` (resume once); deterministic cleanup; `withUnsafeBytes`. Note: `URLRequest.allowsUltraConstrainedNetworkAccess` is **26.1**; `Data.Base64EncodingOptions.base64URLAlphabet`/`.omitPaddingCharacter` are **26.4**. |

## 5. SwiftData (`import SwiftData`, plus `import SwiftUI` for `@Query`)

| Old Workaround | Modern API | Floor | Notes & Gotchas |
|---|---|---|---|
| Manual uniqueness queries before insert / slow unindexed fetches | `#Unique<Model>([\.a, \.b])` and `#Index<Model>([\.field])` inside `@Model` | 18.0 | Freestanding declarations inside the model. Add schema migration tests. Use `.preserveValueOnDeletion` for tombstone metadata. |
| Process-local save notifications for durable sync tracking | `HistoryDescriptor<T>` + `modelContext.fetchHistory(_:)` / `deleteHistory(_:)` (sorted overload: 26.0) | 18.0 / 26.0 | Persist consumer tokens and prune only when all consumers have caught up. |
| Flattening polymorphic entities with enum flags / optional columns | `@Model` class inheritance (`PersistentModel.Root`) | 26.0 | **Compiler trap:** `@Model` subclasses **MUST** carry an explicit `@available(iOS 26.0, *)` annotation even when the deployment target is iOS 26.0, plus explicit `init` calling `super.init(...)`. Use only for genuine is-a polymorphic fetches. |
| Legacy `NSManagedObjectModel.makeManagedObjectModel` instance bridge | Static `NSManagedObjectModel.makeManagedObjectModel(for: schema, mergedWith:)` (`import CoreData`) | 26.0 | Instance overload is deprecated in 26 and obsoleted in 27. |
| Grouping `@Query` results inside `View.body` on every render | **iOS 27.0:** `@Query(sort: \Book.name, sectionBy: \Book.library) var books: SectionedResults<Book, String>` | 27.0 | **SDK 27.3 trap:** property type **MUST** be `SectionedResults<Element, String>` (flat `[Element]` fails macro expansion!). Place in an `@available(iOS 27.0, *)` subview. **iOS 26 fallback:** sorted `@Query` + explicit grouping outside `body` when inputs change. |
| Polling SwiftData outside SwiftUI or manual history change counters | **iOS 27.0:** `ResultsObserver`, `HistoryObserver` (`eventCounter`), `Schema.Attribute.Option.codable`, `PersistentIdentifier.isTemporary` | 27.0 | **iOS 26 fallback:** explicit fetches + history token checkpoints; versioned Codable payloads or separate queryable columns (do not conditionally alter shared store schemas across OS versions without migration). |
