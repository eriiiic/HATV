import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders Home Assistant `picture`, `picture-entity`, `picture-glance`, and `custom:weather-radar-card`
/// using flicker-free `LiveCameraSnapshotView` for cameras and interactive glance entity controls.
struct CameraPreviewCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        let entityID = card.entityID
        let entity = entityID.flatMap(store.entity(for:))
        let staticURL = (card.imagePath ?? entity?.entityPicturePath).flatMap(store.resolvedMediaURL(for:))
        let glanceRows = card.entities.prefix(6).compactMap { row -> (LovelaceEntityRowConfig, HAEntitySnapshot)? in
            guard let snap = store.entity(for: row.entityID) else { return nil }
            return (row, snap)
        }

        HACardSurface(padding: 0) {
            VStack(spacing: 0) {
                Button {
                    Task {
                        if let tap = card.tapAction {
                            await store.executeLovelaceAction(tap, fallbackEntityID: entityID)
                        } else if let entityID, entity?.domain == .camera {
                            store.presentCamera(entityID: entityID)
                        } else if let entityID {
                            store.moreInfoPresentation = .init(entityID: entityID)
                        }
                    }
                } label: {
                    ZStack(alignment: .bottomLeading) {
                        mediaBackdrop(entityID: entityID, entity: entity, staticURL: staticURL)
                            .frame(maxWidth: .infinity)
                            .frame(height: 220)
                            .clipped()

                        LinearGradient(
                            colors: [.clear, .black.opacity(0.82)],
                            startPoint: .center,
                            endPoint: .bottom
                        )

                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(titleText(entity: entity))
                                    .font(HATypography.cardTitle)
                                    .foregroundStyle(.white)
                                    .lineLimit(1)

                                if let subtitle = statusSubtitle(entity: entity) {
                                    Text(subtitle)
                                        .font(HATypography.caption)
                                        .foregroundStyle(.white.opacity(0.76))
                                        .lineLimit(1)
                                }
                            }

                            Spacer(minLength: 8)

                            if entity?.domain == .camera {
                                HStack(spacing: 5) {
                                    Circle()
                                        .fill(Color.haSuccess)
                                        .frame(width: 7, height: 7)
                                    Text("LIVE")
                                        .font(HATypography.overline)
                                        .foregroundStyle(.white)
                                }
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(.black.opacity(0.55), in: Capsule())
                            }
                        }
                        .padding(14)
                    }
                    .frame(height: 220)
                }
                .buttonStyle(
                    HAFocusableSurfaceButtonStyle(
                        accent: .haPrimary,
                        cornerRadius: HATVMetrics.cardCornerRadius,
                        fillOpacity: 0.01
                    )
                )

                if !glanceRows.isEmpty {
                    Divider()
                        .overlay(Color.white.opacity(0.08))

                    HStack(spacing: 8) {
                        ForEach(glanceRows, id: \.0.id) { row, glanceEntity in
                            let accent = HAEntityColor.accent(for: glanceEntity)
                            let icon = row.icon.flatMap { HAIconResolver.symbolName(forRawIcon: $0) }
                                ?? HAIconResolver.symbolName(for: glanceEntity)
                            Button {
                                Task {
                                    if let tap = row.tapAction {
                                        await store.executeLovelaceAction(tap, fallbackEntityID: glanceEntity.entityID)
                                    } else {
                                        await store.performPrimaryAction(for: glanceEntity)
                                    }
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: icon)
                                        .font(.system(size: 14, weight: .semibold))
                                    if glanceRows.count <= 3 {
                                        Text(glanceEntity.formattedState)
                                            .font(HATypography.caption)
                                            .lineLimit(1)
                                    }
                                }
                                .foregroundStyle(glanceEntity.isActive ? accent : .secondary)
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: glanceEntity.isActive, tint: accent, cornerRadius: 8))
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                }
            }
        }
    }

    @ViewBuilder
    private func mediaBackdrop(entityID: String?, entity: HAEntitySnapshot?, staticURL: URL?) -> some View {
        if let entityID, entity?.domain == .camera {
            LiveCameraSnapshotView(entityID: entityID, store: store, refreshInterval: 6.0)
        } else if let staticURL {
            Color(red: 0.07, green: 0.08, blue: 0.11)
                .overlay {
                    AsyncImage(url: staticURL) { phase in
                        switch phase {
                        case .success(let image):
                            image
                                .resizable()
                                .scaledToFill()
                        default:
                            placeholderBackdrop
                        }
                    }
                }
                .clipped()
        } else if card.kind == .weatherRadar {
            ZStack {
                LinearGradient(
                    colors: [
                        Color(red: 0.06, green: 0.16, blue: 0.26),
                        Color(red: 0.04, green: 0.09, blue: 0.15),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                ForEach([60.0, 115.0, 170.0], id: \.self) { diameter in
                    Circle()
                        .strokeBorder(Color.haAccent.opacity(0.22), lineWidth: 1)
                        .frame(width: diameter, height: diameter)
                }
                Image(systemName: "cloud.Bolt.rain.fill".lowercased())
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundStyle(.haAccent)
                    .symbolRenderingMode(.hierarchical)
            }
        } else {
            placeholderBackdrop
        }
    }

    private var placeholderBackdrop: some View {
        ZStack {
            Color(red: 0.07, green: 0.08, blue: 0.11)
            Image(systemName: card.kind == .picture ? "photo.fill" : "video.fill")
                .font(.system(size: 32, weight: .semibold))
                .foregroundStyle(.secondary)
        }
    }

    private func titleText(entity: HAEntitySnapshot?) -> String {
        if let title = card.title, !title.isEmpty {
            return store.resolveTemplateText(title) ?? title
        }
        if let entity {
            return entity.friendlyName
        }
        return card.kind == .weatherRadar ? "Weather Radar" : "Camera"
    }

    private func statusSubtitle(entity: HAEntitySnapshot?) -> String? {
        if let entity {
            if let area = store.areaName(for: entity.entityID) {
                return "\(area) · \(entity.formattedState)"
            }
            return entity.formattedState
        }
        if card.kind == .weatherRadar,
           let weather = store.entities.values.first(where: { $0.domain == .weather }) {
            return "\(weather.formattedState) · \(weather.secondaryStatus ?? "")"
        }
        return nil
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        CameraPreviewCardView(
            card: LovelaceCardConfig(
                json: ["type": .string("picture-entity"), "name": .string("Front Door")],
                idPrefix: "c"
            ),
            store: AppStore()
        )
        .frame(width: 460)
    }
}
