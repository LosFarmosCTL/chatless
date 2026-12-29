import Foundation

@MainActor
public final class KeyedLoadCoordinator<Key: Hashable> {
  private struct InFlightTask {
    let token: UUID
    let task: Task<Void, Never>
  }

  private let failureCooldown: TimeInterval
  private var retryAfter: [Key: Date] = [:]
  private var inFlight: [Key: InFlightTask] = [:]

  public init(failureCooldown: TimeInterval = 60) {
    self.failureCooldown = failureCooldown
  }

  isolated deinit {
    cancelAll()
  }

  public func start(for key: Key, operation: @escaping @MainActor () async -> Bool) {
    guard inFlight[key] == nil else { return }
    if let cooldown = retryAfter[key], Date.now < cooldown {
      return
    }

    let token = UUID()
    let task = Task { [weak self] in
      defer {
        if self?.inFlight[key]?.token == token {
          self?.inFlight[key] = nil
        }
      }

      let succeeded = await operation()
      guard let self, !Task.isCancelled, self.inFlight[key]?.token == token else { return }

      self.retryAfter[key] = succeeded ? nil : Date.now.addingTimeInterval(self.failureCooldown)
    }
    inFlight[key] = InFlightTask(token: token, task: task)
  }

  public func clearCooldown(for key: Key) {
    retryAfter[key] = nil
  }

  public func prune(keeping retained: Set<Key>) {
    for key in Set(inFlight.keys).subtracting(retained) {
      inFlight.removeValue(forKey: key)?.task.cancel()
    }
    for key in Set(retryAfter.keys).subtracting(retained) {
      retryAfter[key] = nil
    }
  }

  public func reset() {
    cancelAll()
    retryAfter.removeAll()
  }

  private func cancelAll() {
    for entry in inFlight.values { entry.task.cancel() }
    inFlight.removeAll()
  }
}
