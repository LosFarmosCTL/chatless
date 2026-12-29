This project targets iOS 26+ _only_ - you should prioritize using all the new APIs in these versions, never rely on fallbacks or old ways to solve things. Even if something is available in e.g. iOS 27 or upcoming versions only, it should use that API with a fallback for older versions and not rely on a worse way of doing it to keep compatibility between all versions. If that is done it should be mentioned by you though, so that the older version can be tested as well!

When solving Apple platform / SwiftUI / UIKit problems, check the installed Xcode SDK's `.swiftinterface` headers rather than assuming an API doesn't exist or defaulting to older patterns.

Load non-emote remote images through the `ImageLoading` module (`RemoteImage` for SwiftUI views, `ImageLoader` for synchronous rendering like `TextRenderer`) rather than using `AsyncImage` or linking `SDWebImage` directly in feature modules.
