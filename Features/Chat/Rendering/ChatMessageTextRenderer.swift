import EmoteRendering
import Emotes
import Foundation
import ImageLoading
import Shared
import SwiftUI
import UIKit

struct ChatBadgeTextAttribute: TextAttribute {
  let badge: ResolvedChatBadge
  let url: URL
}

struct ChatSharedAvatarTextAttribute: TextAttribute {
  let url: URL?
}

struct ChatLinkTextAttribute: TextAttribute {
  let url: URL
}

enum ChatInlineHitTarget: Equatable {
  case emote(EmoteDefinition)
  case badge(ResolvedChatBadge)
  case link(URL)
}

@MainActor
struct ChatInlineImageSnapshot {
  let images: [URL: UIImage]

  init(
    badges: [ResolvedChatBadge],
    sharedAvatarURL: URL?,
    displayScale: CGFloat,
    loader: ImageLoader
  ) {
    var images: [URL: UIImage] = [:]

    if let sharedAvatarURL, let image = loader.image(for: sharedAvatarURL) {
      images[sharedAvatarURL] = image
    }

    for badge in badges {
      let url = badge.definition.imageURL(for: displayScale)
      if let image = loader.image(for: url) {
        images[url] = image
      }
    }

    self.images = images
  }

  func drawBadge(
    url: URL,
    in bounds: CGRect,
    context: inout GraphicsContext,
    resolvedImages: inout [URL: GraphicsContext.ResolvedImage]
  ) {
    if let image = images[url] {
      let resolved = resolvedImages[url] ?? context.resolve(Image(uiImage: image))
      resolvedImages[url] = resolved
      context.draw(resolved, in: squareRect(in: bounds, scale: 1))
    } else {
      let rect = squareRect(in: bounds, scale: 0.85)
      context.fill(
        Path(roundedRect: rect, cornerRadius: rect.width * 0.2),
        with: .color(.secondary.opacity(0.18))
      )
    }
  }

  func drawCircularAvatar(
    url: URL?,
    in bounds: CGRect,
    context: inout GraphicsContext,
    resolvedImages: inout [URL: GraphicsContext.ResolvedImage]
  ) {
    let rect = squareRect(in: bounds, scale: 1)
    let clipPath = Path(ellipseIn: rect)

    if let url, let image = images[url] {
      let resolved = resolvedImages[url] ?? context.resolve(Image(uiImage: image))
      resolvedImages[url] = resolved
      context.drawLayer { layer in
        layer.clip(to: clipPath)
        layer.draw(resolved, in: rect)
      }
    } else {
      context.fill(clipPath, with: .color(.secondary.opacity(0.22)))
    }
  }

  private func squareRect(in bounds: CGRect, scale: CGFloat) -> CGRect {
    let side = min(bounds.width, bounds.height) * scale
    return CGRect(
      x: bounds.midX - side / 2,
      y: bounds.midY - side / 2,
      width: side,
      height: side
    )
  }
}

struct ChatMessageTextRenderer: @MainActor TextRenderer {
  let emotes: EmoteTextRenderSnapshot
  let inlineImages: ChatInlineImageSnapshot
  let hitMap: InlineHitMap<ChatInlineHitTarget>

  @MainActor func draw(layout: Text.Layout, in context: inout GraphicsContext) {
    var regions: [InlineHitRegion<ChatInlineHitTarget>] = []
    var resolvedImages: [URL: GraphicsContext.ResolvedImage] = [:]

    emotes.draw(layout: layout, in: &context) { definition, bounds in
      regions.append(InlineHitRegion(value: .emote(definition), rect: bounds))
    } fallback: { run, context in
      if let sharedAvatar = run[ChatSharedAvatarTextAttribute.self] {
        inlineImages.drawCircularAvatar(
          url: sharedAvatar.url,
          in: run.typographicBounds.rect,
          context: &context,
          resolvedImages: &resolvedImages
        )
        return
      }

      if let badgeAttribute = run[ChatBadgeTextAttribute.self] {
        let bounds = run.typographicBounds.rect
        regions.append(InlineHitRegion(value: .badge(badgeAttribute.badge), rect: bounds))
        inlineImages.drawBadge(
          url: badgeAttribute.url,
          in: bounds,
          context: &context,
          resolvedImages: &resolvedImages
        )
        return
      }

      if let linkAttribute = run[ChatLinkTextAttribute.self] {
        regions.append(
          InlineHitRegion(value: .link(linkAttribute.url), rect: run.typographicBounds.rect)
        )
      }

      context.draw(run)
    }

    hitMap.replaceRegions(regions)
  }
}
