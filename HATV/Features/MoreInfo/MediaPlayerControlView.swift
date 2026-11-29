import HATVDesignSystem
import HATVModels
import SwiftUI

/// Calibrated Home Assistant Media Player More-Info panel with artwork, transport, volume bar, and sources.
struct MediaPlayerControlView: View {
    let entity: HAEntitySnapshot
    @Bindable var store: AppStore

    var body: some View {
        let isPlaying = entity.state.lowercased() == "playing"

        HACardSurface(cornerRadius: 14, padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 16) {
                    if let path = entity.entityPicturePath, let url = store.resolvedMediaURL(for: path) {
                        AsyncImage(url: url) { image in
                            image.resizable().scaledToFill()
                        } placeholder: {
                            Color.white.opacity(0.08)
                        }
                        .frame(width: 68, height: 68)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text(entity.mediaTitle ?? "Nothing Playing")
                            .font(HATypography.cardTitle)
                            .lineLimit(1)
                        if let subtitle = entity.mediaArtist ?? entity.appName {
                            Text(subtitle)
                                .font(HATypography.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }

                    Spacer()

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
                            Label(isPlaying ? "Pause" : "Play", systemImage: isPlaying ? "pause.fill" : "play.fill")
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: isPlaying, tint: .haMediaPurple))

                        Button {
                            Task { await store.callService(domain: "media_player", service: "media_next_track", entityIDs: [entity.entityID]) }
                        } label: {
                            Image(systemName: "forward.fill")
                        }
                        .buttonStyle(HAPillButtonStyle())
                    }
                }

                HStack(spacing: 10) {
                    Text("Volume \(entity.volumePercent.map { "\($0)%" } ?? "")")
                        .font(HATypography.captionBold)
                        .foregroundStyle(.secondary)

                    Button {
                        Task { await store.callService(domain: "media_player", service: "volume_down", entityIDs: [entity.entityID]) }
                    } label: {
                        Image(systemName: "speaker.wave.1.fill")
                    }
                    .buttonStyle(HAPillButtonStyle())

                    Button {
                        Task { await store.callService(domain: "media_player", service: "volume_up", entityIDs: [entity.entityID]) }
                    } label: {
                        Image(systemName: "speaker.wave.3.fill")
                    }
                    .buttonStyle(HAPillButtonStyle())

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

                    Spacer()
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
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        MediaPlayerControlView(entity: HAEntitySnapshot(entityID: "media_player.living_room", state: "playing"), store: AppStore())
            .padding(32)
    }
}
