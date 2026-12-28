import Foundation

struct ChatReplyTarget: Equatable, Identifiable, Sendable {
  let messageID: String
  let author: String
  let authorColorHex: String?
  let previewText: String

  var id: String { messageID }

  init?(message: ChatMessage) {
    guard !message.id.isEmpty, !message.id.contains("\0") else {
      return nil
    }

    self.messageID = message.id
    self.author = message.author
    self.authorColorHex = message.authorColorHex
    self.previewText = message.source.rawText
  }
}
