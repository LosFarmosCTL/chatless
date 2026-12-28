import SwiftUI

struct ChatSendErrorBanner: View {
  let feedback: ChatSendFeedback
  let onDismiss: () -> Void

  var body: some View {
    HStack(alignment: .top, spacing: 8) {
      Image(systemName: "exclamationmark.triangle.fill")
        .font(.caption)
        .foregroundStyle(.red)
        .padding(.top, 2)

      VStack(alignment: .leading, spacing: 2) {
        Text(feedback.title)
          .font(.caption.weight(.semibold))
          .foregroundStyle(.primary)

        if let detail = feedback.detail, !detail.isEmpty {
          Text(detail)
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(3)
        }
      }

      Spacer(minLength: 4)

      Button(action: onDismiss) {
        Image(systemName: "xmark")
          .font(.caption.weight(.semibold))
          .foregroundStyle(.secondary)
          .frame(width: 28, height: 28)
          .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .accessibilityLabel("Dismiss error")
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 8)
    .background(Color.red.opacity(0.1))
  }
}
