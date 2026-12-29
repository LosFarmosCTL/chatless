import Auth
import Chat
import EmoteRendering
import Shared
import SwiftData
import SwiftUI
import TwitchSession

struct RootView: View {
  @Environment(AppPreferences.self) private var preferences
  @Environment(EmotePlaybackCoordinator.self) private var emotePlayback
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.accessibilityPlayAnimatedImages) private var playAnimatedImages
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  @Environment(AuthenticationStore.self) private var auth
  @Environment(TwitchClientStore.self) private var twitchClientStore

  @Environment(GlobalEventState.self) private var globalEventState
  @Environment(ChannelStore.self) private var channelStore

  @Environment(\.modelContext) private var modelContext
  @Query private var channels: [AddedChannel]

  @State private var isRefreshing = false

  private var channelIDs: Set<String> {
    Set(channels.map(\.id))
  }

  var body: some View {
    ContentView(isRefreshing: isRefreshing)
      .task(id: auth.activeAccount) { await handleAuthChange(auth.activeAccount) }
      .task(id: channelIDs) { channelStore.syncChannels(channelIDs) }
      .task(id: scenePhase) {
        emotePlayback.setSceneActive(scenePhase == .active)
        channelStore.setSceneActive(scenePhase == .active)
      }
      .task(id: animatedEmotesEnabled) {
        emotePlayback.setAnimatedEmotesEnabled(animatedEmotesEnabled)
      }
      .onChange(of: colorScheme, initial: true) { _, newScheme in
        emotePlayback.setTheme(newScheme == .light ? .light : .dark)
      }
      .task(every: .seconds(60), isBusy: $isRefreshing) { await refreshChannels() }
  }

  private var animatedEmotesEnabled: Bool {
    switch preferences.accessibility.animatedEmotes {
    case .systemDefault: playAnimatedImages && !reduceMotion
    case .always: true
    case .never: false
    }
  }

  @MainActor
  private func handleAuthChange(_ activeAccount: ActiveAccount?) async {
    guard !Task.isCancelled, auth.activeAccount == activeAccount else {
      return
    }

    channelStore.apply(context: nil)
    globalEventState.stop()

    guard let activeAccount else {
      await clearSession()
      return
    }

    await twitchClientStore.activate(account: activeAccount)

    guard !Task.isCancelled, auth.activeAccount == activeAccount else { return }

    channelStore.apply(context: twitchClientStore.context)

    if let context = twitchClientStore.context {
      globalEventState.start(context: context)
      await refreshChannels()
    } else {
      globalEventState.stop()
    }
  }

  @MainActor
  private func clearSession() async {
    await twitchClientStore.deactivate()

    guard !Task.isCancelled, auth.activeAccount == nil else { return }

    channelStore.apply(context: nil)
    globalEventState.stop()
  }

  private func refreshChannels() async {
    channelStore.syncChannels(channelIDs)

    let updater = AddedChannel.Updater(modelContainer: modelContext.container)
    await channelStore.refreshChannels { users in
      await updater.updateChannels(with: users)
    }
  }
}
