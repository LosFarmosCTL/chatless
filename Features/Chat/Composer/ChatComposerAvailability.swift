import Foundation
import Twitch

enum ChatComposerAvailability: Equatable, Sendable {
  case ready
  case signedOut
  case banned
  case timedOut(until: Date?)
  case channelCooldown(until: Date)
  case accountWindow(until: Date)
  case unavailable(String)

  init(
    isAuthenticated: Bool,
    writerStatus: ChatComponentStatus,
    isChatShutdown: Bool,
    sendEligibility: ChatSendEligibility
  ) {
    if !isAuthenticated {
      self = .signedOut
      return
    }

    if isChatShutdown {
      self = .unavailable(String(localized: "Chat has been shut down."))
      return
    }

    switch writerStatus {
    case .unavailable(let reason), .failed(let reason):
      self = .unavailable(reason)
      return
    case .idle, .connecting, .ready, .reconnecting: break
    }

    switch sendEligibility {
    case .eligible:
      self = .ready
    case .channelCooldown(let until):
      self = .channelCooldown(until: until)
    case .accountWindow(let until):
      self = .accountWindow(until: until)
    case .banned:
      self = .banned
    case .timedOut(let until):
      self = .timedOut(until: until)
    case .unavailable(let reason):
      self = .unavailable(reason)
    }
  }

  var allowsEditing: Bool {
    switch self {
    case .ready, .channelCooldown, .accountWindow, .timedOut: true
    case .signedOut, .banned, .unavailable: false
    }
  }

  func canSend(at now: Date) -> Bool {
    switch self {
    case .ready:
      return true
    case .channelCooldown(let until), .accountWindow(let until):
      return until <= now
    case .timedOut(let until):
      if let until { return until <= now }
      return false
    case .signedOut, .banned, .unavailable:
      return false
    }
  }

  func countdownDeadline(at now: Date) -> Date? {
    switch self {
    case .channelCooldown(let until), .accountWindow(let until):
      until > now ? until : nil
    case .timedOut(let until):
      if let until, until > now { until } else { nil }
    case .ready, .signedOut, .banned, .unavailable:
      nil
    }
  }

  var unavailableIconName: String {
    switch self {
    case .signedOut:
      "person.crop.circle.badge.exclamationmark"
    case .banned:
      "hand.raised.fill"
    case .unavailable:
      "exclamationmark.circle"
    case .ready, .channelCooldown, .accountWindow, .timedOut:
      "bubble.left"
    }
  }

  var unavailableLabel: LocalizedStringResource {
    switch self {
    case .signedOut:
      .init("Sign in to send messages")
    case .banned:
      .init("You are banned from chatting in this channel")
    case .unavailable(let reason):
      .init("Chat unavailable: \(reason)")
    case .ready, .channelCooldown, .accountWindow, .timedOut:
      .init("")
    }
  }
}
