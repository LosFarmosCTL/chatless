import CoreGraphics
import Foundation
import ImageLoading
import SwiftUI
import UIKit

struct ChatBadgeTextAttribute: TextAttribute {
  let badge: ResolvedChatBadge
  let url: URL
}

struct ChatLinkTextAttribute: TextAttribute {
  let url: URL
}

enum ChatInlineHitTarget: Equatable {
  case badge(ResolvedChatBadge)
  case link(URL)
}

@MainActor
struct ChatBadgeRenderSnapshot {
  let images: [URL: UIImage]

  init(
    badges: [ResolvedChatBadge],
    displayScale: CGFloat,
    loader: ImageLoader
  ) {
    var images: [URL: UIImage] = [:]

    for badge in badges {
      let url = badge.definition.imageURL(for: displayScale)
      if let image = loader.image(for: url) {
        images[url] = image
      }
    }

    self.images = images
  }

  func image(for url: URL) -> UIImage? {
    images[url]
  }
}
