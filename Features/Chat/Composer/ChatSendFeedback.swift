import Foundation
import Twitch
import TwitchSession

struct ChatSendFeedback: Equatable, Sendable {
  let title: LocalizedStringResource
  let detail: String?

  init(title: LocalizedStringResource, detail: String? = nil) {
    self.title = title
    self.detail = detail
  }

  init?(error: Error) {
    if error is CancellationError {
      return nil
    }

    if let sendError = error as? ChatSendError {
      self = Self.from(sendError)
      return
    }

    if let apiError = error as? TwitchAPIService.Error {
      switch apiError {
      case .notAuthenticated:
        self.init(title: .init("Sign in to send messages."))
      }
      return
    }

    if error is TwitchAuthenticationError {
      self.init(title: .init("Sign in to send messages."))
      return
    }

    if let helixError = error as? HelixError {
      self = Self.from(helixError)
      return
    }

    if let chatError = error as? ChatError {
      self.init(title: chatError.localizedStringResource)
      return
    }

    self.init(title: .init("Could not send message"), detail: error.localizedDescription)
  }

  private static func from(_ error: ChatSendError) -> Self {
    switch error {
    case .rejected(let code, let message):
      let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
      let detail = trimmed.isEmpty ? code : trimmed
      return Self(title: .init("Message not sent"), detail: detail)

    case .refused(let eligibility):
      return Self.from(eligibility)

    case .invalidMessage:
      return Self(
        title: .init("Invalid message"),
        detail: String(
          localized: "Messages must be 1–500 characters without line breaks."
        )
      )

    case .unsupportedClientNonce:
      return Self(title: error.localizedStringResource)
    }
  }

  private static func from(_ eligibility: ChatSendEligibility) -> Self {
    switch eligibility {
    case .channelCooldown:
      Self(title: .init("Slow mode or cooldown is active. Try again in a moment."))
    case .accountWindow:
      Self(title: .init("You're sending messages too quickly. Please wait a moment."))
    case .banned:
      Self(title: .init("You are banned from chatting in this channel."))
    case .timedOut:
      Self(title: .init("You are timed out in this channel."))
    case .unavailable(let reason):
      Self(title: .init("Cannot send right now"), detail: reason)
    case .eligible:
      Self(title: .init("Message could not be sent right now."))
    }
  }

  private static func from(_ error: HelixError) -> Self {
    switch error {
    case .authenticationError:
      Self(title: .init("Sign in to send messages."))
    case .cancelled:
      Self(title: .init("Message send was cancelled."))
    case .rateLimited(let rateLimit):
      Self(
        title: .init("Rate limited by Twitch"),
        detail: rateLimit.message
      )
    case .twitchError(_, let status, let message):
      if status == 401 || status == 403 {
        Self(
          title: .init("Permission required"),
          detail: message.isEmpty ? nil : message
        )
      } else {
        Self(
          title: .init("Could not send message"),
          detail: message.isEmpty ? error.localizedDescription : message
        )
      }
    case .networkError:
      Self(
        title: .init("Network error"),
        detail: String(localized: "Check your connection and try again.")
      )
    default:
      Self(title: .init("Could not send message"), detail: error.localizedDescription)
    }
  }
}
