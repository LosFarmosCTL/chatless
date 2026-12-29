import CoreGraphics
import Foundation
import Twitch

struct ChatBadgeKey: Codable, Hashable, Sendable {
  let setID: String
  let version: String
}

struct ChatBadgeDefinition: Codable, Hashable, Identifiable, Sendable {
  let setID: String
  let version: String
  let title: String
  let description: String
  let imageURL1x: URL
  let imageURL2x: URL
  let imageURL4x: URL
  let clickAction: String?
  let clickURL: URL?

  var id: String { "\(setID)/\(version)" }

  var key: ChatBadgeKey {
    ChatBadgeKey(setID: setID, version: version)
  }

  init(
    setID: String,
    version: String,
    title: String,
    description: String,
    imageURL1x: URL,
    imageURL2x: URL,
    imageURL4x: URL,
    clickAction: String? = nil,
    clickURL: URL? = nil
  ) {
    self.setID = setID
    self.version = version
    self.title = title
    self.description = description
    self.imageURL1x = imageURL1x
    self.imageURL2x = imageURL2x
    self.imageURL4x = imageURL4x
    self.clickAction = clickAction
    self.clickURL = clickURL
  }

  init(setID: String, badge: Twitch.Badge) {
    let parsedURL: URL? = badge.clickURL.flatMap { raw in
      guard let url = URL(string: raw),
        let scheme = url.scheme?.lowercased(),
        scheme == "http" || scheme == "https"
      else { return nil }
      return url
    }

    self.init(
      setID: setID,
      version: badge.id,
      title: badge.title,
      description: badge.description,
      imageURL1x: badge.images.url1x,
      imageURL2x: badge.images.url2x,
      imageURL4x: badge.images.url4x,
      clickAction: badge.clickAction,
      clickURL: parsedURL
    )
  }

  func imageURL(for displayScale: CGFloat) -> URL {
    if displayScale <= 1 {
      return imageURL1x
    }
    if displayScale <= 2 {
      return imageURL2x
    }
    return imageURL4x
  }
}

struct ResolvedChatBadge: Hashable, Identifiable, Sendable {
  enum InfoSubtitle: Equatable, Sendable {
    case localized(LocalizedStringResource)
    case verbatim(String)
  }

  let definition: ChatBadgeDefinition
  let info: String?

  var id: String { "\(definition.id)#\(info ?? "")" }

  var infoSubtitle: InfoSubtitle? {
    guard let info, !info.isEmpty else { return nil }

    switch definition.setID {
    case "subscriber", "founder":
      if let months = Int(info), months > 0 {
        return .localized("Subscribed for \(months) months")
      }
      return nil
    case "predictions":
      return .verbatim(info)
    default:
      return nil
    }
  }
}
