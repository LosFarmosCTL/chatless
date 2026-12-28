import SwiftUI
import Twitch

struct ChatComposerStatusStrip: View {
  let availability: ChatComposerAvailability
  let roomSettings: ChatRoomSettings

  var body: some View {
    if availability.countdownDeadline(at: .now) != nil {
      TimelineView(.periodic(from: .now, by: 1.0)) { context in
        content(now: context.date)
      }
    } else {
      content(now: .now)
    }
  }

  @ViewBuilder
  private func content(now: Date) -> some View {
    if let eligibilityBadge = eligibilityStatus(at: now) {
      HStack(spacing: 6) {
        Image(systemName: eligibilityBadge.icon)
          .font(.caption2)
        Text(eligibilityBadge.label)
          .font(.caption.monospacedDigit())
        Spacer()
      }
      .foregroundStyle(eligibilityBadge.tint)
      .padding(.horizontal, 12)
      .padding(.top, 6)
    } else if !roomModeBadges.isEmpty {
      ScrollView(.horizontal) {
        HStack(spacing: 6) {
          ForEach(roomModeBadges) { badge in
            Label(badge.label, systemImage: badge.icon)
              .font(.caption2.weight(.medium))
              .foregroundStyle(.secondary)
              .padding(.horizontal, 8)
              .padding(.vertical, 3)
              .background(.fill.tertiary, in: .capsule)
          }
        }
        .padding(.horizontal, 12)
      }
      .scrollIndicators(.hidden)
      .padding(.top, 6)
    }
  }

  private func eligibilityStatus(at now: Date) -> EligibilityBadge? {
    switch availability {
    case .channelCooldown(let until) where until > now:
      let remaining = Self.formattedCountdown(until: until, from: now)
      let label: LocalizedStringResource =
        if let slowMode = roomSettings.slowMode, slowMode > .zero {
          .init("Slow mode · Wait \(remaining)")
        } else {
          .init("Cooldown · Wait \(remaining)")
        }
      return EligibilityBadge(
        icon: "clock.fill",
        label: label,
        tint: .orange
      )

    case .accountWindow(let until) where until > now:
      let remaining = Self.formattedCountdown(until: until, from: now)
      return EligibilityBadge(
        icon: "hourglass",
        label: .init("Rate limit reached · Wait \(remaining)"),
        tint: .orange
      )

    case .timedOut(let until):
      if let until, until > now {
        let remaining = Self.formattedCountdown(until: until, from: now)
        return EligibilityBadge(
          icon: "clock.badge.exclamationmark",
          label: .init("Timed out · \(remaining) remaining"),
          tint: .red
        )
      }
      if until == nil {
        return EligibilityBadge(
          icon: "clock.badge.exclamationmark",
          label: .init("You are timed out in this channel"),
          tint: .red
        )
      }
      return nil

    case .ready, .signedOut, .banned, .unavailable, .channelCooldown, .accountWindow:
      return nil
    }
  }

  private var roomModeBadges: [RoomModeBadge] {
    var badges: [RoomModeBadge] = []

    if let slowMode = roomSettings.slowMode, slowMode > .zero {
      let duration = Self.formattedRoomDuration(slowMode)
      badges.append(
        RoomModeBadge(id: "slow", icon: "tortoise.fill", label: .init("Slow \(duration)"))
      )
    }

    if roomSettings.emoteOnly == true {
      badges.append(
        RoomModeBadge(id: "emote", icon: "face.smiling", label: .init("Emote-only"))
      )
    }

    if roomSettings.subscribersOnly == true {
      badges.append(
        RoomModeBadge(id: "subs", icon: "star.fill", label: .init("Sub-only"))
      )
    }

    if let followersOnly = roomSettings.followersOnly {
      let label: LocalizedStringResource =
        if followersOnly > .zero {
          .init("Followers \(Self.formattedRoomDuration(followersOnly))")
        } else {
          .init("Followers-only")
        }
      badges.append(RoomModeBadge(id: "followers", icon: "heart.fill", label: label))
    }

    if roomSettings.uniqueMessages == true {
      badges.append(
        RoomModeBadge(id: "unique", icon: "text.badge.checkmark", label: .init("Unique chat"))
      )
    }

    return badges
  }

  private static func formattedCountdown(until deadline: Date, from now: Date) -> String {
    let totalSeconds = max(Int(ceil(deadline.timeIntervalSince(now))), 1)
    let minutes = totalSeconds / 60
    let seconds = totalSeconds % 60

    if minutes > 0 {
      return "\(minutes)m \(seconds)s"
    }
    return "\(seconds)s"
  }

  private static func formattedRoomDuration(_ duration: Duration) -> String {
    let totalSeconds = max(Int(duration.components.seconds), 0)
    if totalSeconds >= 3_600, totalSeconds.isMultiple(of: 3_600) {
      return "\(totalSeconds / 3_600)h"
    }
    if totalSeconds >= 60, totalSeconds.isMultiple(of: 60) {
      return "\(totalSeconds / 60)m"
    }
    return "\(totalSeconds)s"
  }
}

private struct EligibilityBadge {
  let icon: String
  let label: LocalizedStringResource
  let tint: Color
}

private struct RoomModeBadge: Identifiable {
  let id: String
  let icon: String
  let label: LocalizedStringResource
}
