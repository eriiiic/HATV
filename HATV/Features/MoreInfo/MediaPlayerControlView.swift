import HATVDesignSystem
import HATVModels
import SwiftUI

/// Calibrated Home Assistant Media Player More-Info panel with artwork, transport, volume bar, and sources.
struct MediaPlayerControlView: View {
    let entity: HAEntitySnapshot
    @Bindable var store: AppStore

    var body: some View {
        let rawState = entity.state.lowercased()
        let isPlaying = rawState == "playing"
        let isOff = rawState == "off"
        let mask = entity.attributes["supported_features"]?.intValue ?? 0
        let supportsPrev = mask == 0 || (mask & 16) != 0
        let supportsNext = mask == 0 || (mask & 32) != 0
        let supportsPlayPause = mask == 0 || (mask & 1) != 0 || (mask & 16_384) != 0
        let supportsVolume = mask == 0 || (mask & 4) != 0 || (mask & 1024) != 0
        let supportsMute = mask == 0 || (mask & 8) != 0
        let supportsPower = (mask & 128) != 0 || (mask & 256) != 0

        HACardSurface(cornerRadius: 14, padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 16) {
                    if let path = entity.entityPicturePath, !path.isEmpty {
                        HAAuthenticatedImageView(source: path, store: store) {
                            artworkFallback
                        }
                        .frame(width: 68, height: 68)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    } else {
                        artworkFallback
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text(entity.mediaTitle ?? entity.formattedState)
                            .font(HATypography.cardTitle)
                            .lineLimit(1)
                        if let subtitle = entity.mediaArtist ?? entity.appName {
                            Text(subtitle)
                                .font(HATypography.caption)
                                .foregroundStyle(Color.secondary)
                                .lineLimit(1)
                        }
                    }

                    Spacer()

                    HStack(spacing: 8) {
                        if supportsPower {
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
                            .buttonStyle(HAPillButtonStyle(isSelected: !isOff && !entity.isUnavailable, tint: .haMediaPurple))
                            .accessibilityLabel(isOff ? "Turn On" : "Turn Off")
                        }

                        if supportsPrev {
                            Button {
                                Task { await store.callService(domain: "media_player", service: "media_previous_track", entityIDs: [entity.entityID]) }
                            } label: {
                                Image(systemName: "backward.fill")
                            }
                            .buttonStyle(HAPillButtonStyle())
                            .accessibilityLabel("Previous Track")
                        }

                        if supportsPlayPause {
                            Button {
                                Task { await store.callService(domain: "media_player", service: "media_play_pause", entityIDs: [entity.entityID]) }
                            } label: {
                                Label(isPlaying ? "Pause" : "Play", systemImage: isPlaying ? "pause.fill" : "play.fill")
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: isPlaying, tint: .haMediaPurple))
                        }

                        if supportsNext {
                            Button {
                                Task { await store.callService(domain: "media_player", service: "media_next_track", entityIDs: [entity.entityID]) }
                            } label: {
                                Image(systemName: "forward.fill")
                            }
                            .buttonStyle(HAPillButtonStyle())
                            .accessibilityLabel("Next Track")
                        }
                    }
                }

                if supportsVolume || supportsMute {
                    HStack(spacing: 10) {
                        Text("Volume \(entity.volumePercent.map { "\($0)%" } ?? "")")
                            .font(HATypography.captionBold)
                            .foregroundStyle(Color.secondary)

                        if supportsVolume {
                            Button {
                                Task { await store.callService(domain: "media_player", service: "volume_down", entityIDs: [entity.entityID]) }
                            } label: {
                                Image(systemName: "speaker.wave.1.fill")
                            }
                            .buttonStyle(HAPillButtonStyle())
                            .accessibilityLabel("Volume Down")

                            Button {
                                Task { await store.callService(domain: "media_player", service: "volume_up", entityIDs: [entity.entityID]) }
                            } label: {
                                Image(systemName: "speaker.wave.3.fill")
                            }
                            .buttonStyle(HAPillButtonStyle())
                            .accessibilityLabel("Volume Up")
                        }

                        if supportsMute {
                            Button {
                                Task {
                                    await store.callService(
                                        domain: "media_player",
                                        service: "volume_mute",
                                        entityIDs: [entity.entityID],
                                        data: ["is_volume_muted": .bool(!entity.isVolumeMuted)]
                                    )
                                }
                            } label: {
                                Label(entity.isVolumeMuted ? "Unmute" : "Mute", systemImage: entity.isVolumeMuted ? "speaker.slash.fill" : "speaker.wave.2")
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: entity.isVolumeMuted, tint: .haWarning))
                        }

                        Spacer()
                    }
                }

                if !entity.sourceList.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(entity.sourceList, id: \.self) { source in
                                Button(source) {
                                    Task {
                                        await store.callService(
                                            domain: "media_player",
                                            service: "select_source",
                                            entityIDs: [entity.entityID],
                                            data: ["source": .string(source)]
                                        )
                                    }
                                }
                                .buttonStyle(HAPillButtonStyle(isSelected: entity.source == source, tint: .haMediaPurple))
                            }
                        }
                    }
                }
            }
        }
        .focusSection()
    }

    private var artworkFallback: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(Color.haMediaPurple.opacity(0.18))
            .frame(width: 68, height: 68)
            .overlay {
                Image(systemName: "play.tv.fill")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(Color.haMediaPurple)
            }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        MediaPlayerControlView(entity: HAEntitySnapshot(entityID: "media_player.living_room", state: "playing"), store: AppStore())
            .padding(32)
    }
}
