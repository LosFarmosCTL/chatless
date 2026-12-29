import SwiftUI

public struct RemoteImage<Content: View, Placeholder: View, Failure: View>: View {
  @Environment(ImageLoader.self) private var imageLoader

  private let url: URL?
  private let content: (Image) -> Content
  private let placeholder: () -> Placeholder
  private let failure: (@escaping () -> Void) -> Failure

  public init(
    url: URL?,
    @ViewBuilder content: @escaping (Image) -> Content,
    @ViewBuilder placeholder: @escaping () -> Placeholder,
    @ViewBuilder failure: @escaping (@escaping () -> Void) -> Failure
  ) {
    self.url = url
    self.content = content
    self.placeholder = placeholder
    self.failure = failure
  }

  public var body: some View {
    if let url {
      switch imageLoader.state(for: url) {
      case .loaded(let image):
        content(Image(uiImage: image))
      case .loading:
        placeholder()
      case .failed:
        failure { imageLoader.retry(url: url) }
      }
    } else {
      placeholder()
    }
  }
}

extension RemoteImage where Failure == Placeholder {
  public init(
    url: URL?,
    @ViewBuilder content: @escaping (Image) -> Content,
    @ViewBuilder placeholder: @escaping () -> Placeholder
  ) {
    self.init(
      url: url,
      content: content,
      placeholder: placeholder,
      failure: { _ in placeholder() }
    )
  }
}
