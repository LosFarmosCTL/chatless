import Foundation
import Observation
import Twitch

@MainActor
@Observable final class ChatComposerState {
  static let maxMessageLength = 500
  static let characterCounterThreshold = 400

  var draft = ""
  private(set) var replyTarget: ChatReplyTarget?
  private(set) var isSending = false
  private(set) var sendFeedback: ChatSendFeedback?

  var preparedText: String { sanitizedDraft(draft).trimmingCharacters(in: .whitespacesAndNewlines) }
  var characterCount: Int { preparedText.count }
  var isOverCharacterLimit: Bool { characterCount > Self.maxMessageLength }
  var showsCharacterCounter: Bool { characterCount >= Self.characterCounterThreshold }
  var hasValidDraft: Bool { !preparedText.isEmpty && !isOverCharacterLimit }

  func beginReply(to message: ChatMessage) {
    guard let target = ChatReplyTarget(message: message) else { return }

    replyTarget = target
    sendFeedback = nil
  }

  func clearReplyTarget() { replyTarget = nil }
  func dismissFeedback() { sendFeedback = nil }

  /// Normalizes wire-unsafe characters (`\r`, `\n`, `\0`) and reports whether a single
  /// newline press should trigger message submission.
  func handleDraftChange(from oldValue: String, to newValue: String) -> Bool {
    if oldValue != newValue { sendFeedback = nil }

    guard newValue.contains(where: { $0 == "\n" || $0 == "\r" || $0 == "\0" }) else { return false }

    let isSingleNewlineInsert =
      newValue.count == oldValue.count + 1
      && !oldValue.contains(where: { $0 == "\n" || $0 == "\r" })
      && !newValue.contains("\0")

    if isSingleNewlineInsert {
      draft = newValue.replacing("\n", with: "").replacing("\r", with: "")
      return true
    }

    draft = sanitizedDraft(newValue)
    return false
  }

  func send(
    using channelStore: ChannelStore,
    in channelID: String,
    availability: ChatComposerAvailability
  ) async {
    let text = preparedText

    guard !isSending, availability.canSend(at: Date()) else { return }
    guard !text.isEmpty, text.count <= Self.maxMessageLength else { return }

    let replyMessageID = replyTarget?.messageID
    isSending = true
    sendFeedback = nil

    defer { isSending = false }

    do {
      let outcome = try await channelStore.sendMessage(text, in: channelID, replyTo: replyMessageID)

      switch outcome {
      case .accepted, .written:
        draft = ""
        replyTarget = nil
        sendFeedback = nil
      }
    } catch {
      sendFeedback = ChatSendFeedback(error: error)
    }
  }

  private func sanitizedDraft(_ value: String) -> String {
    value
      .replacing("\r\n", with: " ")
      .replacing("\n", with: " ")
      .replacing("\r", with: " ")
      .replacing("\0", with: "")
  }
}
