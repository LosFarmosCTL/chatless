import Foundation
import Observation
@preconcurrency import SDWebImage
import UIKit

public enum StaticImageState {
  case loading
  case loaded(UIImage)
  case failed
}

@MainActor
@Observable final class StaticImageEntry {
  var image: UIImage?
  var didFail = false
  @ObservationIgnored var isLoading = false
  @ObservationIgnored var retryAfter: Date?
  @ObservationIgnored var lastAccessTick: UInt64 = 0
}

@MainActor
@Observable public final class StaticImageCache {
  private static let maxMemoryEntries = 256
  private static let evictionTargetEntries = 192
  private static let retryCooldown: TimeInterval = 30

  @ObservationIgnored private let imageCache: SDImageCache
  @ObservationIgnored private let imageManager: SDWebImageManager
  @ObservationIgnored private var entries: [URL: StaticImageEntry] = [:]
  @ObservationIgnored private var accessTick: UInt64 = 0
  @ObservationIgnored private var memoryWarningObserver: NotificationCenter.ObservationToken?

  public init() {
    let config = SDImageCacheConfig()
    config.shouldCacheImagesInMemory = false
    config.shouldUseWeakMemoryCache = false
    config.maxDiskAge = -1
    config.maxDiskSize = 64 * 1_024 * 1_024
    config.diskCacheExpireType = .accessDate
    imageCache = SDImageCache(
      namespace: "ChatlessStaticImages",
      diskCacheDirectory: nil,
      config: config
    )

    let downloaderConfig = SDWebImageDownloaderConfig()
    downloaderConfig.maxConcurrentDownloads = 6
    let downloader = SDWebImageDownloader(config: downloaderConfig)
    imageManager = SDWebImageManager(cache: imageCache, loader: downloader)

    memoryWarningObserver = NotificationCenter.default.addObserver(
      of: UIApplication.self,
      for: .didReceiveMemoryWarning
    ) { [weak self] _ in
      self?.clearMemory()
    }
  }

  public func state(for url: URL) -> StaticImageState {
    let entry = entries[url] ?? makeEntry(for: url)
    accessTick &+= 1
    entry.lastAccessTick = accessTick

    if let image = entry.image {
      return .loaded(image)
    }

    if entry.didFail {
      if let retryAfter = entry.retryAfter, Date.now >= retryAfter, !entry.isLoading {
        entry.didFail = false
        entry.retryAfter = nil
        load(url, into: entry)
        return .loading
      }
      return .failed
    }

    if !entry.isLoading {
      load(url, into: entry)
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
    guard let entry = entries[url], !entry.isLoading else { return }

    imageManager.removeFailedURL(url)
    entry.didFail = false
    entry.retryAfter = nil
    load(url, into: entry)
  }

  public func retryFailures() {
    imageManager.removeAllFailedURLs()

    for (url, entry) in entries where entry.didFail && !entry.isLoading {
      entry.didFail = false
      entry.retryAfter = nil
      load(url, into: entry)
    }
  }

  public func clearMemory() {
    for (url, entry) in entries where !entry.isLoading {
      entry.image = nil
      entries.removeValue(forKey: url)
    }
  }

  public func clearDisk(completion: @escaping @MainActor () -> Void = {}) {
    imageCache.clearDisk {
      Task { @MainActor in completion() }
    }
  }

  private func makeEntry(for url: URL) -> StaticImageEntry {
    let entry = StaticImageEntry()
    entries[url] = entry
    return entry
  }

  private func load(_ url: URL, into entry: StaticImageEntry) {
    entry.isLoading = true

    let context: [SDWebImageContextOption: Any] = [
      .queryCacheType: SDImageCacheType.disk.rawValue,
      .storeCacheType: SDImageCacheType.disk.rawValue,
    ]

    imageManager.loadImage(
      with: url,
      options: [.retryFailed],
      context: context,
      progress: nil
    ) { [weak self, weak entry] image, _, error, _, finished, _ in
      guard finished else { return }

      Task { @MainActor [weak self, weak entry] in
        guard let self, let entry else { return }

        entry.isLoading = false

        if error == nil, let image {
          self.accessTick &+= 1
          entry.lastAccessTick = self.accessTick
          entry.didFail = false
          entry.retryAfter = nil
          entry.image = image
        } else {
          entry.didFail = true
          entry.retryAfter = Date.now.addingTimeInterval(Self.retryCooldown)
        }
        self.evictIfNeeded()
      }
    }
  }

  private func evictIfNeeded() {
    guard entries.count > Self.maxMemoryEntries else { return }

    let candidates = entries.filter { !$0.value.isLoading }
      .sorted { $0.value.lastAccessTick < $1.value.lastAccessTick }

    for (url, entry) in candidates {
      guard entries.count > Self.evictionTargetEntries else { break }

      entry.image = nil
      entries.removeValue(forKey: url)
    }
  }
}
