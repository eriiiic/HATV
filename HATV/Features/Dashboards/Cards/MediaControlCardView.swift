import HATVDesignSystem
import HATVLovelace
import HATVModels
import SwiftUI

/// Authentic Home Assistant `hui-media-control-card` and `custom:mushroom-media-player-card`.
struct MediaControlCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        let entity = card.entityID.flatMap(store.entity(for:))
        let accent = entity.map(HAEntityColor.accent(for:)) ?? .haMediaPurple
        let isPlaying = entity?.state.lowercased() == "playing"

        HACardSurface(tint: entity?.isActive == true ? accent : nil) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    if let path = entity?.entityPicturePath, let url = store.resolvedMediaURL(for: path) {
                        Color.white.opacity(0.08)
                            .frame(width: 60, height: 60)
                            .overlay {
                                AsyncImage(url: url) { phase in
                                    if case .success(let image) = phase {
                                        image.resizable().scaledToFill()
                                    }
                                }
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    } else {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(accent.opacity(0.20))
                            .frame(width: 60, height: 60)
                            .overlay {
                                Image(systemName: "play.tv.fill")
                                    .font(.system(size: 22, weight: .semibold))
                                    .foregroundStyle(accent)
                            }
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(card.title ?? entity?.friendlyName ?? "Media Player")
                            .font(HATypography.captionBold)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Text(entity?.mediaTitle ?? entity?.formattedState ?? "Idle")
                            .font(HATypography.cardTitle)
                            .lineLimit(1)
                        if let subtitle = entity?.mediaArtist ?? entity?.appName {
                            Text(subtitle)
                                .font(HATypography.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }

                    Spacer()

                    if let entity {
                        Button {
                            store.moreInfoPresentation = .init(entityID: entity.entityID)
                        } label: {
                            Image(systemName: "ellipsis")
                        }
                        .buttonStyle(HAPillButtonStyle())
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

                        Button {
                            Task { await store.callService(domain: "media_player", service: "media_play_pause", entityIDs: [entity.entityID]) }
                        } label: {
                            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: isPlaying, tint: accent))

                        Button {
                            Task { await store.callService(domain: "media_player", service: "media_next_track", entityIDs: [entity.entityID]) }
                        } label: {
                            Image(systemName: "forward.fill")
                        }
                        .buttonStyle(HAPillButtonStyle())

                        Spacer()

                        if let volume = entity.volumePercent {
                            Text("\(volume)%")
                                .font(HATypography.captionBold)
                                .foregroundStyle(.secondary)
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
            card: LovelaceCardConfig(json: ["type": .string("media-control"), "name": .string("Salon Apple TV")], idPrefix: "m"),
            store: AppStore()
        )
        .frame(width: 420)
    }
}
