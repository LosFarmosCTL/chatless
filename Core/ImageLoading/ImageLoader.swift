import Foundation
import Observation
@preconcurrency import SDWebImage
import UIKit

public enum ImageLoadState {
  case loading
  case loaded(UIImage)
  case failed
}

@MainActor
@Observable private final class ImageLoadSignal {
  var revision: UInt64 = 0
  @ObservationIgnored var isLoading = false
  @ObservationIgnored var didFail = false
  @ObservationIgnored var retryTask: Task<Void, Never>?
}

@MainActor
@Observable public final class ImageLoader {
  private static let retryCooldown: Duration = .seconds(30)

  @ObservationIgnored private let imageCache: SDImageCache
  @ObservationIgnored private let imageManager: SDWebImageManager
  @ObservationIgnored private var signals: [URL: ImageLoadSignal] = [:]

  public init() {
    let config = SDImageCacheConfig()
    config.maxMemoryCount = 256
    config.maxDiskAge = -1
    config.maxDiskSize = 64 * 1_024 * 1_024
    config.diskCacheExpireType = .accessDate
    imageCache = SDImageCache(
      namespace: "ChatlessImages",
      diskCacheDirectory: nil,
      config: config
    )

    let downloaderConfig = SDWebImageDownloaderConfig()
    downloaderConfig.maxConcurrentDownloads = 6
    let downloader = SDWebImageDownloader(config: downloaderConfig)
    imageManager = SDWebImageManager(cache: imageCache, loader: downloader)
  }

  isolated deinit {
    for signal in signals.values {
      signal.retryTask?.cancel()
    }
  }

  public func state(for url: URL) -> ImageLoadState {
    if let cached = cachedImage(for: url) {
      return .loaded(cached)
    }

    let signal = signals[url] ?? makeSignal(for: url)
    _ = signal.revision

    if signal.didFail {
      return .failed
    }

    if !signal.isLoading {
      load(url, signal: signal)
    }

    return .loading
  }

  public func image(for url: URL) -> UIImage? {
    if case .loaded(let image) = state(for: url) {
      return image
    }
    return nil
  }

  public func retry(url: URL) {
    let signal = signals[url] ?? makeSignal(for: url)
    guard !signal.isLoading else { return }

    signal.retryTask?.cancel()
    signal.retryTask = nil
    imageManager.removeFailedURL(url)
    signal.didFail = false
    signal.revision &+= 1
    load(url, signal: signal)
  }

  public func retryFailures() {
    imageManager.removeAllFailedURLs()

    for (url, signal) in signals where signal.didFail && !signal.isLoading {
      signal.retryTask?.cancel()
      signal.retryTask = nil
      signal.didFail = false
      signal.revision &+= 1
      load(url, signal: signal)
    }
  }

  public func clearMemory() {
    imageCache.clearMemory()
  }

  public func clearDisk(completion: @escaping @MainActor () -> Void = {}) {
    imageCache.clearDisk {
      Task { @MainActor in completion() }
    }
  }

  private func cachedImage(for url: URL) -> UIImage? {
    guard let key = imageManager.cacheKey(for: url) else { return nil }
    return imageCache.imageFromMemoryCache(forKey: key)
  }

  private func makeSignal(for url: URL) -> ImageLoadSignal {
    let signal = ImageLoadSignal()
    signals[url] = signal
    return signal
  }

  private func load(_ url: URL, signal: ImageLoadSignal) {
    signal.isLoading = true

    imageManager.loadImage(
      with: url,
      options: [.retryFailed],
      context: nil,
      progress: nil
    ) { [weak self, weak signal] image, _, error, _, finished, _ in
      guard finished else { return }

      Task { @MainActor [weak self, weak signal] in
        guard let self, let signal else { return }

        signal.isLoading = false

        if error == nil, image != nil {
          signal.retryTask?.cancel()
          signal.retryTask = nil
          signal.didFail = false
          self.signals.removeValue(forKey: url)
        } else {
          signal.didFail = true
          self.scheduleFailureExpiry(for: url, signal: signal)
        }

        signal.revision &+= 1
      }
    }
  }

  private func scheduleFailureExpiry(for url: URL, signal: ImageLoadSignal) {
    signal.retryTask?.cancel()
    signal.retryTask = Task { [weak self, weak signal] in
      do {
        try await Task.sleep(for: Self.retryCooldown)
      } catch {
        return
      }

      guard let self, let signal, self.signals[url] === signal, !signal.isLoading else { return }

      signal.retryTask = nil
      signal.didFail = false
      self.signals.removeValue(forKey: url)
      signal.revision &+= 1
    }
  }
}
