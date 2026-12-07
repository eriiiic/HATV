import HATVDesignSystem
import HATVLovelace
import HATVModels
import SwiftUI
import UIKit

/// Authentic Home Assistant `hui-media-control-card` and `custom:mushroom-media-player-card`
/// with authenticated album artwork, dynamic cover-art color tinting, power toggle, transport controls,
/// and inline volume `-` / `+`.
struct MediaControlCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore
    @State private var artworkTint: Color?

    var body: some View {
        let entity = card.entityID.flatMap(store.entity(for:))
        let baseAccent = entity.map(HAEntityColor.accent(for:)) ?? .haMediaPurple
        let accent = artworkTint ?? baseAccent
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
        .task(id: entity?.entityPicturePath ?? "") {
            guard let path = entity?.entityPicturePath, !path.isEmpty else {
                artworkTint = nil
                return
            }
            let image: UIImage?
            if let cached = store.cachedAuthenticatedImage(for: path) {
                image = cached
            } else {
                image = await store.fetchAuthenticatedImage(for: path)
            }
            guard !Task.isCancelled, let image else {
                artworkTint = nil
                return
            }
            artworkTint = Self.extractDominantAccentColor(from: image)
        }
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

    /// Downsamples cover art to an 8x8 RGBA grid and picks a vibrant, readable accent color for Liquid Glass tinting.
    private static func extractDominantAccentColor(from image: UIImage) -> Color? {
        guard let cgImage = image.cgImage else { return nil }
        let width = 8
        let height = 8
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }
        context.interpolationQuality = .low
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        var weightedR = 0.0
        var weightedG = 0.0
        var weightedB = 0.0
        var totalWeight = 0.0

        for idx in stride(from: 0, to: pixels.count, by: 4) {
            let r = Double(pixels[idx]) / 255.0
            let g = Double(pixels[idx + 1]) / 255.0
            let b = Double(pixels[idx + 2]) / 255.0
            let maxC = max(r, max(g, b))
            let minC = min(r, min(g, b))
            let sat = maxC > 0 ? (maxC - minC) / maxC : 0
            // Favor saturated mid-bright pixels over pure black/white letterboxing
            let weight = (0.15 + sat * 2.5) * (maxC > 0.12 ? 1.0 : 0.2)
            weightedR += r * weight
            weightedG += g * weight
            weightedB += b * weight
            totalWeight += weight
        }

        guard totalWeight > 0 else { return nil }
        let uiColor = UIColor(
            red: min(1.0, (weightedR / totalWeight) * 1.15),
            green: min(1.0, (weightedG / totalWeight) * 1.15),
            blue: min(1.0, (weightedB / totalWeight) * 1.15),
            alpha: 1.0
        )
        return Color(uiColor: uiColor)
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
