import Shared
import SwiftUI

struct ChatReplyBanner: View {
  let target: ChatReplyTarget
  let onDismiss: () -> Void

  var body: some View {
    HStack(spacing: 8) {
      RoundedRectangle(cornerRadius: 1.5)
        .fill(accentColor)
        .frame(width: 3, height: 28)

      VStack(alignment: .leading, spacing: 1) {
        HStack(spacing: 4) {
          Image(systemName: "arrowshape.turn.up.left.fill")
            .font(.caption2)
            .foregroundStyle(.secondary)

          Text("Replying to \(target.author)")
            .font(.caption.weight(.semibold))
            .foregroundStyle(accentColor)
            .lineLimit(1)
        }

        Text(target.previewText)
          .font(.caption)
          .foregroundStyle(.secondary)
          .lineLimit(1)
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
      .accessibilityLabel("Cancel reply")
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 6)
  }

  private var accentColor: Color {
    target.authorColorHex.flatMap(Color.init(hex:)) ?? .accentColor
  }
}
