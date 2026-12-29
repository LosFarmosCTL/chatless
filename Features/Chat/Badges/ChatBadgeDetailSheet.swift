import ImageLoading
import Shared
import SwiftUI

struct ChatBadgeDetailSheet: View {
  let badge: ResolvedChatBadge

  var body: some View {
    VStack(spacing: contentSpacing) {
      badgeArtwork
        .frame(width: 72, height: 72)

      VStack(spacing: 4) {
        Text(badge.definition.title)
          .font(.title2.bold())
          .multilineTextAlignment(.center)

        if let infoSubtitle = badge.infoSubtitle {
          Group {
            switch infoSubtitle {
            case .localized(let resource):
              Text(resource)
            case .verbatim(let text):
              Text(verbatim: text)
            }
          }
          .font(.subheadline.weight(.medium))
          .foregroundStyle(.secondary)
          .multilineTextAlignment(.center)
        }

        if !badge.definition.description.isEmpty,
          badge.definition.description.caseInsensitiveCompare(badge.definition.title)
            != .orderedSame
        {
          Text(badge.definition.description)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
        }
      }

      if let clickURL = badge.definition.clickURL {
        Link(destination: clickURL) {
          Label("Learn More", systemImage: "safari")
        }
        .buttonStyle(.glassProminent)
      }
    }
    .frame(maxWidth: .infinity)
    .padding(contentPadding)
    .fittedSheet()
  }

  private var badgeArtwork: some View {
    RemoteImage(url: badge.definition.imageURL4x) { image in
      image
        .resizable()
        .scaledToFit()
    } placeholder: {
      ProgressView()
    } failure: { retry in
      Button(action: retry) {
        Image(systemName: "arrow.clockwise.circle")
          .font(.title)
          .foregroundStyle(.secondary)
      }
      .buttonStyle(.plain)
      .accessibilityLabel("Retry loading badge image")
    }
  }

  private var contentSpacing: CGFloat { badge.definition.clickURL == nil ? 12 : 18 }
  private var contentPadding: CGFloat { badge.definition.clickURL == nil ? 16 : 24 }
}
