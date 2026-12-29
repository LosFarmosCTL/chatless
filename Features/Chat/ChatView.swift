import Shared
import SwiftUI
import Twitch
import TwitchSession

public struct ChatView: View {
  @Environment(ChannelStore.self) private var channelStore

  private let state: ChannelState

  public init(state: ChannelState) {
    self.state = state
  }

  public var body: some View {
    VStack(spacing: 0) {
      ChatFeedView(
        feed: state.feed,
        badges: channelStore.badges,
        sharedChatChannels: channelStore.sharedChatChannels,
        replyingToMessageID: state.composer.replyTarget?.messageID,
        onReply: { state.composer.beginReply(to: $0) }
      )
      .safeAreaBar(edge: .top, spacing: 0) {
        if state.connectionStatus != .ready {
          HStack {
            Text("State: \(state.connectionStatus.statusLabel)")
              .font(.caption)
              .foregroundStyle(.secondary)

            if case .failed = state.connectionStatus {
              Button("Retry Chat") {
                channelStore.retryMessages(in: state.channelID)
              }
              .buttonStyle(.glass)
              .controlSize(.small)
            }
          }
          .padding(.horizontal, 12)
          .padding(.vertical, 8)
          .glassEffect(.regular, in: .capsule)
          .padding(.vertical, 6)
        }
      }

      ChatComposerView(state: state)
    }
    .task(id: state.channelID) {
      channelStore.trackSendEligibility(in: state.channelID)
    }
    .navigationTitle("Chat")
    .toolbarTitleDisplayMode(.inline)
  }
}

extension ChatComponentStatus {
  fileprivate var statusLabel: LocalizedStringResource {
    switch self {
    case .idle: .init("Idle")
    case .connecting: .init("Connecting")
    case .ready: .init("Connected")
    case .reconnecting: .init("Reconnecting to chat")
    case .failed(let message), .unavailable(let message): .init("Error: \(message)")
    }
  }
}
