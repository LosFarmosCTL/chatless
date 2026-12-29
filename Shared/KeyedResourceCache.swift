import Foundation
import Observation

@MainActor
@Observable private final class ResourceBox<Value> {
  var value: Value?
}

@MainActor
public final class KeyedResourceCache<Key: Hashable, Value: Equatable> {
  public typealias Loader = @MainActor (Key) async throws -> Value?

  private let failureCooldown: TimeInterval
  private var loader: Loader?
  private var boxes: [Key: ResourceBox<Value>] = [:]
  private var requestedKeys: Set<Key> = []
  private var loadedKeys: Set<Key> = []
  private var retryAfter: [Key: Date] = [:]
  private var inFlight: [Key: Task<Void, Never>] = [:]

  public var onLoad: ((Key, Value) -> Void)?

  public init(failureCooldown: TimeInterval = 60) {
    self.failureCooldown = failureCooldown
  }

  isolated deinit {
    cancelAll()
  }

  public func value(for key: Key) -> Value? {
    box(for: key).value
  }

  public func seed(_ value: Value, for key: Key) {
    retryAfter[key] = nil
    loadedKeys.insert(key)
    install(value, for: key)
  }

  public func ensureLoaded(for key: Key) {
    requestedKeys.insert(key)
    startLoadIfNeeded(for: key)
  }

  public func setLoader(_ loader: Loader?) {
    cancelAll()
    retryAfter.removeAll()
    self.loader = loader

    guard loader != nil else { return }

    for key in requestedKeys {
      startLoadIfNeeded(for: key)
    }
  }

  private func startLoadIfNeeded(for key: Key) {
    guard let loader, !loadedKeys.contains(key), inFlight[key] == nil else { return }
    if let cooldown = retryAfter[key], Date.now < cooldown {
      return
    }

    inFlight[key] = Task { [weak self] in
      let result = (try? await loader(key)) ?? nil
      guard let self, !Task.isCancelled else { return }

      self.inFlight[key] = nil

      if let result {
        self.retryAfter[key] = nil
        self.loadedKeys.insert(key)
        self.install(result, for: key)
      } else {
        self.retryAfter[key] = Date.now.addingTimeInterval(self.failureCooldown)
      }
    }
  }

  private func install(_ value: Value, for key: Key) {
    let target = box(for: key)
    if target.value != value {
      target.value = value
      onLoad?(key, value)
    }
  }

  private func box(for key: Key) -> ResourceBox<Value> {
    if let existing = boxes[key] {
      return existing
    }
    let created = ResourceBox<Value>()
    boxes[key] = created
    return created
  }

  private func cancelAll() {
    for task in inFlight.values { task.cancel() }
    inFlight.removeAll()
  }
}
