import Foundation
import Shared
import Testing

@Suite
@MainActor
struct KeyedResourceCacheTests {
  @Test("Concurrent ensureLoaded requests deduplicate into one loader call")
  func deduplicatesConcurrentLoads() async {
    let cache = KeyedResourceCache<String, String>()
    var callCount = 0

    cache.setLoader { key in
      callCount += 1
      await Task.yield()
      return "value-\(key)"
    }

    cache.ensureLoaded(for: "chan1")
    cache.ensureLoaded(for: "chan1")
    cache.ensureLoaded(for: "chan1")

    for _ in 0..<5 { await Task.yield() }

    #expect(callCount == 1)
    #expect(cache.value(for: "chan1") == "value-chan1")
  }

  @Test("Failed load enters cooldown until setLoader resets and retries pending keys")
  func cooldownResetsOnLoaderChange() async {
    let cache = KeyedResourceCache<String, String>(failureCooldown: 60)
    var attempts = 0

    cache.setLoader { _ in
      attempts += 1
      return nil
    }

    cache.ensureLoaded(for: "chan1")
    for _ in 0..<5 { await Task.yield() }
    #expect(attempts == 1)

    // Still in cooldown — should not fire again.
    cache.ensureLoaded(for: "chan1")
    for _ in 0..<5 { await Task.yield() }
    #expect(attempts == 1)

    // Auth transition installs a new loader and retries pending keys immediately.
    cache.setLoader { key in
      attempts += 1
      return "loaded-\(key)"
    }
    for _ in 0..<5 { await Task.yield() }

    #expect(attempts == 2)
    #expect(cache.value(for: "chan1") == "loaded-chan1")
  }

  @Test("Cancelled loader from previous session does not overwrite newer value")
  func cancelledLoaderIgnored() async {
    let cache = KeyedResourceCache<String, String>()
    var firstContinuation: CheckedContinuation<String?, Never>?

    cache.setLoader { _ in
      await withCheckedContinuation { continuation in
        firstContinuation = continuation
      }
    }

    cache.ensureLoaded(for: "chan1")
    await Task.yield()

    cache.setLoader { _ in "fresh-value" }
    for _ in 0..<5 { await Task.yield() }
    #expect(cache.value(for: "chan1") == "fresh-value")

    firstContinuation?.resume(returning: "stale-value")
    for _ in 0..<5 { await Task.yield() }

    #expect(cache.value(for: "chan1") == "fresh-value")
  }

  @Test("Seeded nil optional value marks key loaded without refetching")
  func seededNilSkipsFetch() async {
    let cache = KeyedResourceCache<String, URL?>()
    var loadCount = 0

    cache.setLoader { _ in
      loadCount += 1
      return .some(URL(string: "https://example.com/avatar.png"))
    }

    cache.seed(nil, for: "chan1")
    cache.ensureLoaded(for: "chan1")
    for _ in 0..<5 { await Task.yield() }

    #expect(loadCount == 0)
    #expect((cache.value(for: "chan1") ?? nil) == nil)
  }
}
