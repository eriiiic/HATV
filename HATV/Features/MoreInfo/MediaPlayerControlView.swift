import HATVDesignSystem
import HATVModels
import SwiftUI

/// Rich tvOS Media Player control panel with playback transport, volume steppers, mute, and input sources.
struct MediaPlayerControlView: View {
    let entity: HAEntitySnapshot
    @Bindable var store: AppStore

    var body: some View {
        let isPlaying = entity.state.lowercased() == "playing"

        VStack(alignment: .leading, spacing: 26) {
            HATVGlassPanel(tint: .haMediaPurple) {
                HStack(spacing: 24) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(entity.mediaTitle ?? "Nothing Playing")
                            .font(.title2.weight(.bold))
                        if let subtitle = entity.mediaArtist ?? entity.appName {
                            Text(subtitle)
                                .font(.headline)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer()

                    HStack(spacing: 14) {
                        Button {
                            Task {
                                await store.callService(domain: "media_player", service: "media_previous_track", entityIDs: [entity.entityID])
                            }
                        } label: {
                            Image(systemName: "backward.fill")
                        }
                        .buttonStyle(.glass)

                        Button {
                            Task {
                                await store.callService(domain: "media_player", service: "media_play_pause", entityIDs: [entity.entityID])
                            }
                        } label: {
                            Label(isPlaying ? "Pause" : "Play", systemImage: isPlaying ? "pause.fill" : "play.fill")
                        }
                        .buttonStyle(.glassProminent)
                        .tint(.haMediaPurple)

                        Button {
                            Task {
                                await store.callService(domain: "media_player", service: "media_next_track", entityIDs: [entity.entityID])
                            }
                        } label: {
                            Image(systemName: "forward.fill")
                        }
                        .buttonStyle(.glass)
                    }
                }
            }
            .focusSection()

            HATVGlassPanel {
                HStack(spacing: 18) {
                    Text("Volume")
                        .font(.headline)
                    if let volume = entity.volumePercent {
                        Text("\(volume)%")
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(.haMediaPurple)
                    }

                    Spacer()

                    Button {
                        Task {
                            await store.callService(domain: "media_player", service: "volume_down", entityIDs: [entity.entityID])
                        }
                    } label: {
                        Image(systemName: "speaker.wave.1.fill")
                    }
                    .buttonStyle(.glass)

                    Button {
                        Task {
                            await store.callService(domain: "media_player", service: "volume_up", entityIDs: [entity.entityID])
                        }
                    } label: {
                        Image(systemName: "speaker.wave.3.fill")
                    }
                    .buttonStyle(.glass)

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
                    .buttonStyle(.glass)
                }
            }
            .focusSection()

            if !entity.sourceList.isEmpty {
                HATVGlassPanel {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Source")
                            .font(.headline)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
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
                                    .buttonStyle(.glass)
                                    .tint(entity.source == source ? .haMediaPurple : .clear)
                                }
                            }
                        }
                    }
                }
                .focusSection()
            }
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        MediaPlayerControlView(
            entity: HAEntitySnapshot(entityID: "media_player.living_room", state: "playing"),
            store: AppStore()
        )
        .padding(40)
    }
}
