import HATVDesignSystem
import HATVLovelace
import HATVModels
import SwiftUI

/// Native tvOS renderer for `custom:mini-media-player`, `custom:maxi-media-player`, and `custom:sonos-card`
/// with compact artwork, transport controls, mute & volume controls, and quick source selector pills.
struct MiniMediaPlayerCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        let entity = card.entityID.flatMap(store.entity(for:))
        let accent = entity.map(HAEntityColor.accent(for:)) ?? .haMediaPurple
        let isPlaying = entity?.state.lowercased() == "playing"
        let isMuted = entity?.attributes["is_volume_muted"]?.boolValue ?? false
        let sources = entity?.attributes["source_list"]?.arrayValue?.compactMap(\.stringValue) ?? []
        let currentSource = entity?.attributes["source"]?.stringValue
        let title = card.title.flatMap { store.displayTemplateText($0) } ?? card.title ?? entity?.friendlyName ?? "Media Player"

        HACardSurface(tint: entity?.isActive == true ? accent : nil, cornerRadius: 18, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    if let path = entity?.entityPicturePath, !path.isEmpty {
                        HAAuthenticatedImageView(source: path, store: store) {
                            fallbackArt(accent: accent)
                        }
                        .frame(width: 58, height: 58)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    } else {
                        fallbackArt(accent: accent)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(HATypography.captionBold)
                            .foregroundStyle(Color.secondary)
                            .lineLimit(1)
                        Text(entity?.mediaTitle ?? entity?.formattedState ?? "Idle")
                            .font(HATypography.cardTitle)
                            .foregroundStyle(Color.primary)
                            .lineLimit(1)
                        if let sub = entity?.mediaArtist ?? entity?.appName ?? currentSource {
                            Text(sub)
                                .font(HATypography.caption)
                                .foregroundStyle(Color.secondary)
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 6)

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

                            Button {
                                Task {
                                    await store.callService(
                                        domain: "media_player",
                                        service: "volume_mute",
                                        entityIDs: [entity.entityID],
                                        data: ["is_volume_muted": .bool(!isMuted)]
                                    )
                                }
                            } label: {
                                Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: isMuted, tint: .haWarning))

                            Button {
                                store.moreInfoPresentation = .init(entityID: entity.entityID)
                            } label: {
                                Image(systemName: "ellipsis")
                            }
                            .buttonStyle(HAPillButtonStyle())
                        }
                    }
                }

                if let entity, !sources.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(sources.prefix(8), id: \.self) { src in
                                Button(src) {
                                    Task {
                                        await store.callService(
                                            domain: "media_player",
                                            service: "select_source",
                                            entityIDs: [entity.entityID],
                                            data: ["source": .string(src)]
                                        )
                                    }
                                }
                                .buttonStyle(HAPillButtonStyle(isSelected: src == currentSource, tint: accent))
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
        .focusSection()
    }

    private func fallbackArt(accent: Color) -> some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(accent.opacity(0.20))
            .frame(width: 58, height: 58)
            .overlay {
                Image(systemName: "music.note")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(accent)
            }
    }
}
