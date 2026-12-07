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

                    GlassEffectContainer(spacing: 12) {
                        HStack(spacing: 12) {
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
                                .buttonStyle(HATVGlassIconButtonStyle(isSelected: !isOff && !entity.isUnavailable, tint: .haMediaPurple, size: 60))
                                .accessibilityLabel(isOff ? "Turn On" : "Turn Off")
                            }

                            if supportsPrev {
                                Button {
                                    Task { await store.callService(domain: "media_player", service: "media_previous_track", entityIDs: [entity.entityID]) }
                                } label: {
                                    Image(systemName: "backward.fill")
                                }
                                .buttonStyle(HATVGlassIconButtonStyle(size: 62))
                                .accessibilityLabel("Previous Track")
                            }

                            if supportsPlayPause {
                                Button {
                                    Task { await store.callService(domain: "media_player", service: "media_play_pause", entityIDs: [entity.entityID]) }
                                } label: {
                                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                                }
                                .buttonStyle(HATVGlassIconButtonStyle(isSelected: true, tint: .haMediaPurple, size: 74))
                                .accessibilityLabel(isPlaying ? "Pause" : "Play")
                            }

                            if supportsNext {
                                Button {
                                    Task { await store.callService(domain: "media_player", service: "media_next_track", entityIDs: [entity.entityID]) }
                                } label: {
                                    Image(systemName: "forward.fill")
                                }
                                .buttonStyle(HATVGlassIconButtonStyle(size: 62))
                                .accessibilityLabel("Next Track")
                            }
                        }
                    }
                }

                if supportsVolume || supportsMute {
                    HStack(spacing: 14) {
                        Text("Volume \(entity.volumePercent.map { "\($0)%" } ?? "")")
                            .font(HATypography.callout)
                            .foregroundStyle(Color.secondary)

                        GlassEffectContainer(spacing: 12) {
                            HStack(spacing: 12) {
                                if supportsVolume {
                                    Button {
                                        Task { await store.callService(domain: "media_player", service: "volume_down", entityIDs: [entity.entityID]) }
                                    } label: {
                                        Image(systemName: "speaker.wave.1.fill")
                                    }
                                    .buttonStyle(HATVGlassIconButtonStyle(size: 58))
                                    .accessibilityLabel("Volume Down")

                                    Button {
                                        Task { await store.callService(domain: "media_player", service: "volume_up", entityIDs: [entity.entityID]) }
                                    } label: {
                                        Image(systemName: "speaker.wave.3.fill")
                                    }
                                    .buttonStyle(HATVGlassIconButtonStyle(size: 58))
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
                                    .buttonStyle(HATVGlassControlButtonStyle(isSelected: entity.isVolumeMuted, tint: .haWarning, minHeight: 58))
                                }
                            }
                        }

                        Spacer()
                    }
                }

                if !entity.sourceList.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        GlassEffectContainer(spacing: 10) {
                            HStack(spacing: 10) {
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
                                    .buttonStyle(HATVGlassControlButtonStyle(isSelected: entity.source == source, tint: .haMediaPurple, minHeight: 54))
                                }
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
