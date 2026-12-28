import SwiftUI
import Twitch

struct ChatComposerView: View {
  @Environment(ChannelStore.self) private var channelStore
  @FocusState private var isInputFocused: Bool

  let state: ChannelState

  private var composer: ChatComposerState { state.composer }

  private var availability: ChatComposerAvailability {
    .init(
      isAuthenticated: channelStore.isAuthenticated,
      writerStatus: channelStore.writerStatus,
      isChatShutdown: channelStore.isChatShutdown,
      sendEligibility: state.sendEligibility)
  }

  var body: some View {
    VStack(spacing: 0) {
      if let feedback = composer.sendFeedback {
        ChatSendErrorBanner(feedback: feedback) { composer.dismissFeedback() }
        Divider()
      }

      if let replyTarget = composer.replyTarget, availability.allowsEditing {
        ChatReplyBanner(target: replyTarget) { composer.clearReplyTarget() }
        Divider()
      }

      if availability.allowsEditing {
        ChatComposerStatusStrip(availability: availability, roomSettings: state.roomSettings)

        inputBar
      } else {
        unavailableBar
      }
    }
    .background(.background)
    .overlay(alignment: .top) { Divider() }
    .onChange(of: composer.replyTarget) { _, newTarget in
      if newTarget != nil, availability.allowsEditing {
        isInputFocused = true
      }
    }
    .onChange(of: availability.allowsEditing) { _, allowsEditing in
      if !allowsEditing {
        isInputFocused = false
      }
    }
  }

  private var inputBar: some View {
    @Bindable var composer = composer

    return GlassEffectContainer(spacing: 8) {
      HStack(alignment: .bottom, spacing: 8) {
        TextField("Send a message", text: $composer.draft, axis: .vertical)
          .lineLimit(1...5)
          .submitLabel(.send)
          .focused($isInputFocused)
          .disabled(composer.isSending)
          .onSubmit { triggerSend() }
          .onChange(of: composer.draft) { oldValue, newValue in
            if composer.handleDraftChange(from: oldValue, to: newValue) {
              triggerSend()
            }
          }
          .padding(.horizontal, 14)
          .padding(.vertical, 8)
          .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 20))

        VStack(alignment: .trailing, spacing: 4) {
          if composer.showsCharacterCounter {
            Text("\(composer.characterCount)/\(ChatComposerState.maxMessageLength)")
              .font(.caption2.monospacedDigit())
              .foregroundStyle(composer.isOverCharacterLimit ? .red : .secondary)
              .accessibilityLabel(
                "\(composer.characterCount) of \(ChatComposerState.maxMessageLength) characters"
              )
          }

          sendButtonContainer
        }
      }
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 8)
  }

  @ViewBuilder
  private var sendButtonContainer: some View {
    if availability.countdownDeadline(at: .now) != nil {
      TimelineView(.periodic(from: .now, by: 1.0)) { context in
        sendButton(enabled: canSend(at: context.date))
      }
    } else {
      sendButton(enabled: canSend(at: .now))
    }
  }

  private func canSend(at now: Date) -> Bool {
    !composer.isSending && composer.hasValidDraft && availability.canSend(at: now)
  }

  @ViewBuilder
  private func sendButton(enabled: Bool) -> some View {
    let button = Button {
      triggerSend()
    } label: {
      Group {
        if composer.isSending {
          ProgressView()
            .controlSize(.small)
        } else {
          Image(systemName: "arrow.up")
            .font(.body.weight(.semibold))
        }
      }
      .frame(width: 24, height: 24)
    }
    .buttonBorderShape(.circle)
    .disabled(!enabled)
    .accessibilityLabel(composer.isSending ? "Sending message" : "Send message")

    if enabled && !composer.isSending {
      button.buttonStyle(.glassProminent)
    } else {
      button.buttonStyle(.glass)
    }
  }

  private var unavailableBar: some View {
    HStack(spacing: 8) {
      Image(systemName: availability.unavailableIconName)
        .font(.subheadline)
        .foregroundStyle(.secondary)

      Text(availability.unavailableLabel)
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .lineLimit(2)

      Spacer()
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 12)
  }

  private func triggerSend() {
    let currentAvailability = availability
    Task {
      await composer.send(
        using: channelStore,
        in: state.channelID,
        availability: currentAvailability
      )
    }
  }
}
