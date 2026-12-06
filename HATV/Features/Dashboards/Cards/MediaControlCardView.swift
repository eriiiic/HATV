import HATVDesignSystem
import HATVLovelace
import HATVModels
import SwiftUI

/// Authentic Home Assistant `hui-media-control-card` and `custom:mushroom-media-player-card`
/// with authenticated album artwork, power toggle, transport controls, and inline volume `-` / `+`.
struct MediaControlCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        let entity = card.entityID.flatMap(store.entity(for:))
        let accent = entity.map(HAEntityColor.accent(for:)) ?? .haMediaPurple
        let isPlaying = entity?.state.lowercased() == "playing"
        let isOff = entity?.state.lowercased() == "off"

        HACardSurface(tint: entity?.isActive == true ? accent : nil) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    if let path = entity?.entityPicturePath, !path.isEmpty {
                        HAAuthenticatedImageView(source: path, store: store) {
                            artworkFallback(accent: accent)
                        }
                        .frame(width: 60, height: 60)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    } else {
                        artworkFallback(accent: accent)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.displayTemplateText(card.title) ?? entity?.friendlyName ?? "Media Player")
                            .font(HATypography.captionBold)
                            .foregroundStyle(Color.secondary)
                            .lineLimit(1)
                        Text(entity?.mediaTitle ?? entity?.formattedState ?? "Idle")
                            .font(HATypography.cardTitle)
                            .foregroundStyle(Color.primary)
                            .lineLimit(1)
                        if let subtitle = entity?.mediaArtist ?? entity?.appName {
                            Text(subtitle)
                                .font(HATypography.caption)
                                .foregroundStyle(Color.secondary)
                                .lineLimit(1)
                        }
                    }

                    Spacer()

                    if let entity {
                        Button {
                            Task {
                                await store.callService(
                                    domain: "media_player",
                                    service: isOff ? "turn_on" : "turn_off",
                                    entityIDs: [entity.entityID]
                                )
                            }
                        } label: {
                            Image(systemName: "power")
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: !isOff && !entity.isUnavailable, tint: accent))
                        .accessibilityLabel(isOff ? "Turn On \(entity.friendlyName)" : "Turn Off \(entity.friendlyName)")

                        Button {
                            store.moreInfoPresentation = .init(entityID: entity.entityID)
                        } label: {
                            Image(systemName: "ellipsis")
                        }
                        .buttonStyle(HAPillButtonStyle())
                        .accessibilityLabel("More Info for \(entity.friendlyName)")
                    }
                }

                if let entity {
                    HStack(spacing: 8) {
                        Button {
                            Task { await store.callService(domain: "media_player", service: "media_previous_track", entityIDs: [entity.entityID]) }
                        } label: {
                            Image(systemName: "backward.fill")
                        }
                        .buttonStyle(HAPillButtonStyle())
                        .accessibilityLabel("Previous Track")

                        Button {
                            Task { await store.callService(domain: "media_player", service: "media_play_pause", entityIDs: [entity.entityID]) }
                        } label: {
                            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: isPlaying, tint: accent))
                        .accessibilityLabel(isPlaying ? "Pause" : "Play")

                        Button {
                            Task { await store.callService(domain: "media_player", service: "media_next_track", entityIDs: [entity.entityID]) }
                        } label: {
                            Image(systemName: "forward.fill")
                        }
                        .buttonStyle(HAPillButtonStyle())
                        .accessibilityLabel("Next Track")

                        Spacer(minLength: 4)

                        Button {
                            Task { await store.callService(domain: "media_player", service: "volume_down", entityIDs: [entity.entityID]) }
                        } label: {
                            Image(systemName: "speaker.wave.1.fill")
                        }
                        .buttonStyle(HAPillButtonStyle())
                        .accessibilityLabel("Volume Down")

                        if let volume = entity.volumePercent {
                            Text("\(volume)%")
                                .font(HATypography.captionBold.monospacedDigit())
                                .foregroundStyle(Color.secondary)
                                .accessibilityLabel("Volume \(volume) percent")
                        }

                        Button {
                            Task { await store.callService(domain: "media_player", service: "volume_up", entityIDs: [entity.entityID]) }
                        } label: {
                            Image(systemName: "speaker.wave.3.fill")
                        }
                        .buttonStyle(HAPillButtonStyle())
                        .accessibilityLabel("Volume Up")
                    }
                }
            }
        }
        .focusSection()
    }

    private func artworkFallback(accent: Color) -> some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(accent.opacity(0.20))
            .frame(width: 60, height: 60)
            .overlay {
                Image(systemName: "play.tv.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(accent)
            }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        MediaControlCardView(
            card: LovelaceCardConfig(json: ["type": .string("media-control"), "name": .string("Salon Apple TV")], idPrefix: "m"),
            store: AppStore()
        )
        .frame(width: 440)
    }
}
