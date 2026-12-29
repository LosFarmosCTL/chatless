import Foundation

public struct JSONSnapshotDirectory: Sendable {
  private let directory: URL
  private let byteLimit: Int?

  public init(
    subdirectory: String,
    byteLimit: Int? = nil,
    fileManager: FileManager = .default
  ) {
    directory = URL.cachesDirectory.appending(path: subdirectory, directoryHint: .isDirectory)
    self.byteLimit = byteLimit
    try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
  }

  public func load<T: Decodable>(_ type: T.Type, filename: String) -> T? {
    let url = directory.appending(path: filename, directoryHint: .notDirectory)
    guard let data = try? Data(contentsOf: url) else { return nil }
    return try? makeDecoder().decode(type, from: data)
  }

  public func loadAll<T: Decodable>(_ type: T.Type) -> [T] {
    let keys: Set<URLResourceKey> = [.isRegularFileKey]

    guard
      let urls = try? FileManager.default.contentsOfDirectory(
        at: directory,
        includingPropertiesForKeys: Array(keys),
        options: [.skipsHiddenFiles]
      )
    else { return [] }

    let decoder = makeDecoder()
    return urls.compactMap { url in
      guard url.pathExtension == "json", let data = try? Data(contentsOf: url) else { return nil }
      return try? decoder.decode(type, from: data)
    }
  }

  public func save<T: Encodable>(_ value: T, filename: String) {
    guard let data = try? makeEncoder().encode(value) else { return }

    let url = directory.appending(path: filename, directoryHint: .notDirectory)

    do {
      try data.write(to: url, options: .atomic)
      try trimIfNeeded()
    } catch {
      return
    }
  }

  public static func sanitizedFilenameComponent(_ raw: String) -> String {
    String(raw.map { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" ? $0 : "_" })
  }

  private func makeEncoder() -> JSONEncoder {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .millisecondsSince1970
    return encoder
  }

  private func makeDecoder() -> JSONDecoder {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .millisecondsSince1970
    return decoder
  }

  private func trimIfNeeded() throws {
    guard let byteLimit else { return }

    let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
    let urls = try FileManager.default.contentsOfDirectory(
      at: directory,
      includingPropertiesForKeys: Array(keys),
      options: [.skipsHiddenFiles]
    )
    var entries = urls.compactMap { url -> (URL, Int, Date)? in
      guard let values = try? url.resourceValues(forKeys: keys) else { return nil }
      return (url, values.fileSize ?? 0, values.contentModificationDate ?? .distantPast)
    }

    var total = entries.reduce(0) { $0 + $1.1 }
    guard total > byteLimit else { return }

    entries.sort { $0.2 < $1.2 }

    for entry in entries where total > byteLimit {
      try? FileManager.default.removeItem(at: entry.0)
      total -= entry.1
    }
  }
}

public actor JSONSnapshotStore {
  private let directory: JSONSnapshotDirectory

  public init(subdirectory: String, byteLimit: Int? = nil) {
    directory = JSONSnapshotDirectory(subdirectory: subdirectory, byteLimit: byteLimit)
  }

  public func load<T: Decodable>(_ type: T.Type, filename: String) -> T? {
    directory.load(type, filename: filename)
  }

  public func loadAll<T: Decodable>(_ type: T.Type) -> [T] {
    directory.loadAll(type)
  }

  public func save<T: Encodable>(_ value: T, filename: String) {
    directory.save(value, filename: filename)
  }
}
