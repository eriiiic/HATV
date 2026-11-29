import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders top-of-view or heading Home Assistant Lovelace badges (`hui-entity-badge`).
struct LovelaceBadgeStripView: View {
    let badges: [LovelaceBadgeConfig]
    @Bindable var store: AppStore

    var body: some View {
        let visible = badges.filter { $0.isVisible(using: store.entity(for:)) }
        if !visible.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(visible) { badge in
                        badgeItem(badge)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func badgeItem(_ badge: LovelaceBadgeConfig) -> some View {
        let entity = badge.entityID.flatMap(store.entity(for:))
        let tint = HAEntityColor.resolveLovelaceColor(badge.color, fallbackEntity: entity)
            ?? entity.map(HAEntityColor.accent(for:))
            ?? .haAccent
        let symbol = badge.icon.flatMap { HAIconResolver.symbolName(forRawIcon: $0) }
            ?? entity.map(HAIconResolver.symbolName(for:))
            ?? "circle.fill"

        let textParts: [String] = [
            badge.showName ? (badge.name ?? entity?.friendlyName) : nil,
            badge.showState ? entity?.formattedState : nil,
        ].compactMap { $0 }.filter { !$0.isEmpty }
        let labelText = textParts.isEmpty ? (badge.name ?? entity?.formattedState ?? "") : textParts.joined(separator: " · ")

        return Button {
            Task {
                if let tap = badge.tapAction {
                    await store.executeLovelaceAction(tap, fallbackEntityID: badge.entityID)
                } else if let entityID = badge.entityID {
                    store.moreInfoPresentation = .init(entityID: entityID)
                }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(tint)
                if !labelText.isEmpty {
                    Text(labelText)
                        .font(HATypography.captionBold)
                        .lineLimit(1)
                }
            }
        }
        .buttonStyle(HAPillButtonStyle(tint: tint, cornerRadius: 999))
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        LovelaceBadgeStripView(badges: [], store: AppStore())
    }
}
