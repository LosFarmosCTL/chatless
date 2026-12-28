# Rich Text, Input, WebKit & Authentication

Eliminate `UIViewRepresentable` wrappers around `UITextView` and `WKWebView`, plus `ASWebAuthenticationSession` delegate/context boilerplate.

## 1. Rich Text, Find & Controls (`import SwiftUI`)

| Old Workaround | Modern API | Floor | Notes & Gotchas |
|---|---|---|---|
| `UIViewRepresentable` wrapping `UITextView` solely for rich text editing & formatting | `TextEditor(text: Binding<AttributedString>, selection: Binding<AttributedTextSelection>? = nil)` + `.attributedTextFormattingDefinition(_:)` | 26.0 | Mutate attributes safely with `attributedString.transformAttributes(in: &selection) { container in ... }` (`AttributedTextSelection` indices invalidate if you mutate the string inconsistently). Keep a `UITextView` bridge only for lower-level TextKit 2 features not exposed here. |
| Custom Core Text / `Canvas` text effects | `TextRenderer` + `.textRenderer(_:)` | 18.0 | Protocol/draw is 17.0; `.textRenderer(_:)`, `sizeThatFits`, and `displayPadding` are 18.0. |
| Custom find-in-page bars | `.findNavigator(isPresented:)` (16.0), `.findDisabled(_:)` (16.0), `@Environment(\.findContext)` (`FindContext`: `isPresented`, `supportsReplace`) | 16.0 / 26.0 | `findContext` is optional—never force-unwrap or assume a navigator is attached. |
| Custom `DragGesture` to dismiss the keyboard on scroll | `.scrollDismissesKeyboard(_:)` (`.interactively`, `.immediately`, `.automatically`) | 16.0 | Native scroll-coupled keyboard dismissal. |
| Custom search text field just to inspect/set text selection | `.searchSelection(Binding<TextSelection?>)` | 26.0 | Pairs with `.searchable`. |
| Suppressing or tailoring Apple Intelligence Writing Tools | `.writingToolsBehavior(_:)` (`.automatic`, `.complete`, `.limited`, `.disabled`) | 18.0 | Configures behavior only; does not imply device support. |
| Custom gesture slider for neutral tick / restricted bounds | `Slider(value:in:neutralValue:enabledBounds:label:ticks:)` + `SliderTick` + `.sliderThumbVisibility(_:)` | 26.0 | Preserves full VoiceOver/accessibility semantics. |
| Custom bordered text fields | **iOS 27.0:** `.textFieldStyle(.bordered)` + `.textInputBorderShape(.capsule / .roundedRectangle / .automatic)` | 27.0 | **iOS 26 fallback:** `.textFieldStyle(.roundedBorder)` or standard styling. |

## 2. Native SwiftUI WebKit (`import WebKit` + `import SwiftUI`)

| Old Workaround | Modern API | Floor | Notes & Gotchas |
|---|---|---|---|
| `UIViewRepresentable` + `WKWebView` for displaying a URL | `WebView(url: URL?)` | 26.0 | Simplest drop-in for read-only web content. |
| `UIViewRepresentable` + `WKWebView` + `Coordinator` (`WKNavigationDelegate` / `WKUIDelegate`) | `@State private var page = WebPage(configuration:navigationDecider:dialogPresenter:)` + `WebView(page)` | 26.0 | Give `WebPage` a stable owner (`@State` or `@Observable` model)—never construct it inline in `body` or call `load` on every render. Retain one `WebPage` per visible `WebView`. |
| KVO on `estimatedProgress`, `title`, `url`, `isLoading`, `canGoBack` | Observe `WebPage` directly (`page.url`, `page.title`, `page.estimatedProgress`, `page.isLoading`, `page.backForwardList`, `page.navigations`) | 26.0 | `page.load(_:)` returns an `AsyncSequence<WebPage.NavigationEvent, any Error>`—iterate it in `.task(id:)` when you need completion/failure handling. |
| String-interpolated `evaluateJavaScript` | `try await page.callJavaScript(functionBody, arguments: [:], in: frame, contentWorld:)` | 26.0 | Passes structured `arguments:` safely; never interpolate untrusted strings into JS source. |
| `WKNavigationDelegate` / `WKUIDelegate` boilerplate | `WebPage.NavigationDeciding` (`decidePolicy(for:preferences:)`, `decidePolicy(for:)`, `decideAuthenticationChallengeDisposition(for:)`) and `WebPage.DialogPresenting` | 26.0 | Action policy takes `preferences: inout WebPage.NavigationPreferences`. Retain `WKWebView` wrapper only for delegate hooks absent from `WebPage`. |
| Custom scroll tracking / gesture toggles on `WKWebView` | `.webViewScrollPosition($position)`, `.webViewOnScrollGeometryChange(for:of:action:)`, `.webViewContentBackground(_:)`, `.webViewBackForwardNavigationGestures(_:)` | 26.0 | Native SwiftUI view modifiers on `WebView`. |
| Observing form submissions or custom navigation preferences | **iOS 26.4:** `NavigationPreferences.securityRestrictionMode` · **iOS 27.0:** `NavigationDeciding.willSubmit(formInfo:)` (`Void`, observation-only, not a policy veto), `NavigationPreferences.alternateRequest` / `.overrideReferrer` / `.isGlobalPrivacyControlEnabled`, `WKUserContentController.addBuffer(_:name:to:)` | 26.4 / 27.0 | **iOS 26 fallback:** use `decidePolicy(for:preferences:)` without form metadata, and pass small serializable payloads via `callJavaScript`. |

### Example: Stable `WebPage` Owner

```swift
struct BrowserScreen: View {
    let url: URL
    @State private var page = WebPage()

    var body: some View {
        WebView(page)
            .navigationTitle(page.title)
            .task(id: url) {
                do {
                    for try await _ in page.load(url) {}
                } catch {
                    // Handle navigation failure
                }
            }
    }
}
```

## 3. Authentication & Credentials (`import AuthenticationServices` + `import SwiftUI`)

| Old Workaround | Modern API | Floor | Notes & Gotchas |
|---|---|---|---|
| `ASWebAuthenticationSession` + `NSObject` `ASWebAuthenticationPresentationContextProviding` + `withCheckedThrowingContinuation`, OR soft-deprecated `authenticate(using:callbackURLScheme:)` | `@Environment(\.webAuthenticationSession) private var webAuth` + `try await webAuth.authenticate(using: url, callback: .https(host:path:) / .customScheme(_:), preferredBrowserSession: .ephemeral / .shared, additionalHeaderFields: [:])` | 17.4 | **Required parameter trap:** `additionalHeaderFields` has **no default**—you MUST pass `additionalHeaderFields: [:]` even when empty! `ASWebAuthenticationSession.Callback` factories (`.customScheme(_:)`, `.https(host:path:)`) are Clang-imported headers. |
| Custom password/passkey import/export flows | `@Environment(\.credentialImportManager)` / `@Environment(\.credentialExportManager)` (26.0), `ASCredentialUpdater` (26.0), `@Environment(\.credentialDataManager)` (**26.2**) | 26.0 / 26.2 | **Point-release trap:** `credentialDataManager` and `ASCredentialDataManager` require **iOS 26.2**—gate them on a 26.0 floor. |
| Scraping / manual OTP code entry for credential-provider apps | **iOS 27.0:** `@Environment(\.deliveredVerificationCodesManager)` (`oneTimeCodes(preferredDuration:)`, `consumeOneTimeCode(_:)`) · **iOS 27.3:** `presentAccountsToSetUp(_:reason:)` | 27.0 / 27.3 | Credential-provider-scoped (not general SMS inbox access; throws `appIsNotEnabledCredentialProvider` / `userPermissionDenied`). **iOS 26 fallback:** standard AutoFill / manual OTP entry. |
