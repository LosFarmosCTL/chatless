import Foundation
import Shared

actor EmoteSnapshotStore: EmoteSnapshotStoring {
  private let directory: JSONSnapshotDirectory

  init(fileManager: FileManager = .default) {
    directory = JSONSnapshotDirectory(
      subdirectory: "EmoteCatalogs",
      byteLimit: 16 * 1_024 * 1_024,
      fileManager: fileManager
    )
  }

  func loadAll() -> [ProviderCatalogSnapshot] {
    directory.loadAll(ProviderCatalogSnapshot.self)
  }

  func save(_ snapshot: ProviderCatalogSnapshot) {
    directory.save(snapshot, filename: snapshot.key.filename)
  }
}
