import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Authentic Home Assistant `hui-heading-card` and `custom:mushroom-title-card`
/// supporting `heading_style: title | subtitle`, navigation tap actions, and trailing `badges`.
struct HeadingCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        let title = store.resolveTemplateText(card.title) ?? card.title ?? ""
        let subtitle = store.resolveTemplateText(card.subtitle) ?? card.subtitle
        let isSubtitle = card.headingStyle == "subtitle"

        HStack(alignment: .center, spacing: 12) {
            if let tapAction = card.tapAction {
                Button {
                    Task { await store.executeLovelaceAction(tapAction, fallbackEntityID: card.entityID) }
                } label: {
                    HStack(spacing: 8) {
                        HATVSectionHeader(
                            title: title,
                            subtitle: subtitle,
                            symbolName: card.icon.flatMap { HAIconResolver.symbolName(forRawIcon: $0) },
                            isSubtitleStyle: isSubtitle
                        )
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(HAPillButtonStyle())
            } else {
                HATVSectionHeader(
                    title: title,
                    subtitle: subtitle,
                    symbolName: card.icon.flatMap { HAIconResolver.symbolName(forRawIcon: $0) },
                    isSubtitleStyle: isSubtitle
                )
            }

            if !card.headingBadges.isEmpty {
                Spacer(minLength: 8)
                LovelaceBadgeStripView(badges: card.headingBadges, store: store, alignment: .trailing)
            }
        }
        .padding(.top, isSubtitle ? 2 : 6)
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        HeadingCardView(
            card: LovelaceCardConfig(json: ["type": .string("heading"), "heading": .string("Gestion des pièces")], idPrefix: "h"),
            store: AppStore()
        )
    }
}
