import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders Home Assistant `picture`, `picture-entity`, `picture-glance`, and `picture-elements` cards
/// using flicker-free `LiveCameraSnapshotView` for cameras and interactive glance / picture-element controls.
struct CameraPreviewCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    private struct PictureElementControl: Identifiable {
        let id: String
        let entityID: String?
        let title: String?
        let icon: String?
        let tapAction: LovelaceAction?
        let holdAction: LovelaceAction?
    }

    private var isPictureElements: Bool {
        card.rawType.lowercased() == "picture-elements"
    }

    private var pictureElementControls: [PictureElementControl] {
        guard isPictureElements,
              let elements = card.raw["elements"]?.arrayValue?.compactMap(\.objectValue) else {
            return []
        }
        return elements.enumerated().compactMap { idx, elem in
            let type = elem["type"]?.stringValue?.lowercased() ?? ""
            let entityID = elem["entity"]?.stringValue
            let title = elem["title"]?.stringValue ?? elem["prefix"]?.stringValue
            let icon = elem["icon"]?.stringValue
            let tap: LovelaceAction? = if let tapObj = elem["tap_action"]?.objectValue {
                LovelaceAction(raw: tapObj, defaultEntityID: entityID)
            } else if type == "service-button", let service = elem["service"]?.stringValue {
                .performAction(
                    service: service,
                    targetEntityIDs: entityID.map { [$0] } ?? [],
                    data: elem["service_data"]?.objectValue ?? elem["data"]?.objectValue ?? [:]
                )
            } else {
                nil
            }
            let hold = elem["hold_action"]?.objectValue.flatMap { LovelaceAction(raw: $0, defaultEntityID: entityID) }
            guard entityID != nil || tap != nil else { return nil }
            return PictureElementControl(
                id: "pe-\(idx)-\(entityID ?? type)",
                entityID: entityID,
                title: title,
                icon: icon,
                tapAction: tap,
                holdAction: hold
            )
        }
    }

    var body: some View {
        let entityID = card.entityID
        let entity = entityID.flatMap(store.entity(for:))
        let staticSource = card.imagePath ?? entity?.entityPicturePath
        let glanceRows = card.entities.prefix(6).compactMap { row -> (LovelaceEntityRowConfig, HAEntitySnapshot)? in
            guard let snap = store.entity(for: row.entityID) else { return nil }
            return (row, snap)
        }
        let elementControls = Array(pictureElementControls.prefix(8))
        let resolvedTitle = titleText(entity: entity)
        let resolvedSubtitle = statusSubtitle(entity: entity)
        let isLiveCamera = entity?.domain == .camera && entity?.isUnavailable == false && entity?.state.lowercased() != "off"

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
                        mediaBackdrop(entityID: entityID, entity: entity, staticSource: staticSource)
                            .frame(maxWidth: .infinity)
                            .frame(height: 224)
                            .clipped()

                        if resolvedTitle != nil || resolvedSubtitle != nil || entity?.domain == .camera {
                            LinearGradient(
                                colors: [.clear, .black.opacity(0.82)],
                                startPoint: .center,
                                endPoint: .bottom
                            )

                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) {
                                    if let resolvedTitle {
                                        Text(resolvedTitle)
                                            .font(HATypography.cardTitle)
                                            .foregroundStyle(Color.white)
                                            .lineLimit(1)
                                    }

                                    if let resolvedSubtitle {
                                        Text(resolvedSubtitle)
                                            .font(HATypography.caption)
                                            .foregroundStyle(Color.white.opacity(0.76))
                                            .lineLimit(1)
                                    }
                                }

                                Spacer(minLength: 8)

                                if entity?.domain == .camera {
                                    HStack(spacing: 5) {
                                        Circle()
                                            .fill(isLiveCamera ? Color.haSuccess : Color.secondary)
                                            .frame(width: 7, height: 7)
                                        Text(isLiveCamera ? "LIVE" : (entity?.state.uppercased() ?? "OFFLINE"))
                                            .font(HATypography.overline)
                                            .foregroundStyle(Color.white)
                                    }
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .background(.black.opacity(0.55), in: Capsule())
                                }
                            }
                            .padding(14)
                        }
                    }
                    .frame(height: 224)
                }
                .buttonStyle(
                    HAFocusableSurfaceButtonStyle(
                        accent: .haPrimary,
                        cornerRadius: HATVMetrics.cardCornerRadius,
                        fillOpacity: 0.01
                    )
                )
                .accessibilityLabel(resolvedTitle ?? entity?.friendlyName ?? "Picture Card")
                .contextMenu {
                    if let entityID {
                        Button {
                            Task { await store.executeHoldAction(card.holdAction, fallbackEntityID: entityID) }
                        } label: {
                            Label("More Info", systemImage: "info.circle")
                        }
                    }
                }
                .onPlayPauseCommand {
                    if let entityID {
                        Task { await store.executeHoldAction(card.holdAction, fallbackEntityID: entityID) }
                    }
                }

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
                                .foregroundStyle(glanceEntity.isActive ? accent : Color.secondary)
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: glanceEntity.isActive, tint: accent, cornerRadius: 8))
                            .accessibilityLabel("\(glanceEntity.friendlyName): \(glanceEntity.formattedState)")
                            .contextMenu {
                                Button {
                                    Task { await store.executeHoldAction(row.holdAction, fallbackEntityID: glanceEntity.entityID) }
                                } label: {
                                    Label(glanceEntity.friendlyName, systemImage: "slider.horizontal.3")
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                } else if !elementControls.isEmpty {
                    Divider()
                        .overlay(Color.white.opacity(0.08))

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(elementControls) { elem in
                                let snap = elem.entityID.flatMap(store.entity(for:))
                                let accent = snap.map(HAEntityColor.accent(for:)) ?? .haPrimary
                                let icon = elem.icon.flatMap { HAIconResolver.symbolName(forRawIcon: $0) }
                                    ?? snap.map(HAIconResolver.symbolName(for:))
                                    ?? "circle.fill"
                                let labelText = elem.title ?? snap.map { "\($0.friendlyName) · \($0.formattedState)" } ?? "Action"
                                Button {
                                    Task {
                                        if let tap = elem.tapAction {
                                            await store.executeLovelaceAction(tap, fallbackEntityID: elem.entityID)
                                        } else if let snap {
                                            await store.performPrimaryAction(for: snap)
                                        }
                                    }
                                } label: {
                                    Label(labelText, systemImage: icon)
                                }
                                .buttonStyle(HAPillButtonStyle(isSelected: snap?.isActive == true, tint: accent, cornerRadius: 8))
                                .contextMenu {
                                    if let entityID = elem.entityID {
                                        Button {
                                            Task { await store.executeHoldAction(elem.holdAction, fallbackEntityID: entityID) }
                                        } label: {
                                            Label("More Info", systemImage: "info.circle")
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                    }
                }
            }
        }
        .focusSection()
    }

    @ViewBuilder
    private func mediaBackdrop(entityID: String?, entity: HAEntitySnapshot?, staticSource: String?) -> some View {
        if let entityID, entity?.domain == .camera {
            LiveCameraSnapshotView(entityID: entityID, store: store, refreshInterval: 6.0)
        } else if let staticSource, !staticSource.isEmpty {
            HAAuthenticatedImageView(source: staticSource, store: store) {
                placeholderBackdrop
            }
        } else {
            placeholderBackdrop
        }
    }

    private var placeholderBackdrop: some View {
        ZStack {
            Color(red: 0.07, green: 0.08, blue: 0.11)
            Image(systemName: card.kind == .picture || isPictureElements ? "photo.fill" : "video.fill")
                .font(.system(size: 32, weight: .semibold))
                .foregroundStyle(Color.secondary)
        }
    }

    private func titleText(entity: HAEntitySnapshot?) -> String? {
        if let title = store.displayTemplateText(card.title), !title.isEmpty {
            return title
        }
        if let entity {
            return entity.friendlyName
        }
        if card.kind == .picture || isPictureElements {
            return nil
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
