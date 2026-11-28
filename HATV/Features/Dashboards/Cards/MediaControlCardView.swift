import HATVDesignSystem
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders Home Assistant `media-control` cards with artwork, now-playing metadata, and transport buttons.
struct MediaControlCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        let entity = card.entityID.flatMap(store.entity(for:))
        let accent = entity.map(HAEntityColor.accent(for:)) ?? .haMediaPurple
        let isPlaying = entity?.state.lowercased() == "playing"

        HATVGlassPanel(tint: entity?.isActive == true ? accent : nil) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 18) {
                    if let path = entity?.entityPicturePath, let url = store.resolvedMediaURL(for: path) {
                        AsyncImage(url: url) { image in
                            image.resizable().scaledToFill()
                        } placeholder: {
                            Color.white.opacity(0.08)
                        }
                        .frame(width: 84, height: 84)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    } else {
                        ZStack {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(accent.opacity(0.22))
                                .frame(width: 84, height: 84)
                            Image(systemName: "play.tv.fill")
                                .font(.title)
                                .foregroundStyle(accent)
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(card.title ?? entity?.friendlyName ?? "Media Player")
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(entity?.mediaTitle ?? entity?.formattedState ?? "Idle")
                            .font(.title3.weight(.bold))
                            .lineLimit(1)
                        if let subtitle = entity?.mediaArtist ?? entity?.appName {
                            Text(subtitle)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }

                    Spacer()

                    if let entity {
                        Button {
                            store.moreInfoPresentation = .init(entityID: entity.entityID)
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                        .buttonStyle(.glass)
                    }
                }

                if let entity {
                    HStack(spacing: 14) {
                        Button {
                            Task {
                                await store.callService(
                                    domain: "media_player",
                                    service: "media_previous_track",
                                    entityIDs: [entity.entityID]
                                )
                            }
                        } label: {
                            Image(systemName: "backward.fill")
                        }
                        .buttonStyle(.glass)

                        Button {
                            Task {
                                await store.callService(
                                    domain: "media_player",
                                    service: "media_play_pause",
                                    entityIDs: [entity.entityID]
                                )
                            }
                        } label: {
                            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        }
                        .buttonStyle(.glassProminent)
                        .tint(accent)

                        Button {
                            Task {
                                await store.callService(
                                    domain: "media_player",
                                    service: "media_next_track",
                                    entityIDs: [entity.entityID]
                                )
                            }
                        } label: {
                            Image(systemName: "forward.fill")
                        }
                        .buttonStyle(.glass)

                        Spacer()

                        if let volume = entity.volumePercent {
                            HATVStatusPill(title: "\(volume)%", symbolName: "speaker.wave.2.fill", tint: accent)
                        }
                    }
                }
            }
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        MediaControlCardView(
            card: LovelaceCardConfig(json: ["type": .string("media-control"), "name": .string("Living Room Apple TV")], idPrefix: "m"),
            store: AppStore()
        )
    }
}
