import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Authentic Home Assistant `hui-entities-card` and `hui-entity-filter-card` (`HAEntitiesCard` in `home-assistant/iOS`).
struct EntitiesCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        let rows = filteredRows

        if rows.isEmpty, card.kind == .entityFilter {
            EmptyView()
        } else {
            HACardSurface {
                VStack(alignment: .leading, spacing: 10) {
                    if let title = card.title, !title.isEmpty {
                        Text(title)
                            .font(HATypography.cardTitle)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .padding(.bottom, 4)
                    }

                    VStack(spacing: 4) {
                        ForEach(rows) { row in
                            entityRow(row)
                        }
                    }
                }
            }
        }
    }

    private var filteredRows: [LovelaceEntityRowConfig] {
        guard card.kind == .entityFilter, !card.stateFilter.isEmpty else {
            return card.entities
        }
        let allowed = Set(card.stateFilter.map { $0.lowercased() })
        return card.entities.filter { row in
            guard let state = store.entity(for: row.entityID)?.state.lowercased() else { return false }
            return allowed.contains(state)
        }
    }

    private func entityRow(_ row: LovelaceEntityRowConfig) -> some View {
        let entity = store.entity(for: row.entityID)
        let accent = entity.map(HAEntityColor.accent(for:)) ?? .secondary
        let symbol = row.icon.flatMap { HAIconResolver.symbolName(forRawIcon: $0) }
            ?? entity.map(HAIconResolver.symbolName(for:))
            ?? "circle.fill"
        let valueText: String = {
            if let attr = row.attribute, let val = entity?.attributes[attr] {
                return val.stringValue ?? val.doubleValue.map { "\($0)" } ?? "—"
            }
            return entity?.formattedState ?? "Unavailable"
        }()

        return Button {
            Task {
                await store.executeLovelaceAction(row.tapAction, fallbackEntityID: row.entityID)
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(entity?.isActive == true ? accent : .secondary)
                    .frame(width: 28)

                VStack(alignment: .leading, spacing: 1) {
                    Text(row.name ?? entity?.friendlyName ?? row.entityID)
                        .font(HATypography.tilePrimary)
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if row.secondaryInfo == "last-changed", let updated = entity?.lastUpdated {
                        Text("\(updated, style: .relative) ago")
                            .font(HATypography.tileSecondary)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer(minLength: 8)

                if entity?.domain.isToggleable == true {
                    ZStack(alignment: entity?.isActive == true ? .trailing : .leading) {
                        Capsule()
                            .fill(entity?.isActive == true ? accent : Color.white.opacity(0.16))
                            .frame(width: 40, height: 22)
                        Circle()
                            .fill(Color.white)
                            .frame(width: 18, height: 18)
                            .padding(.horizontal, 2)
                    }
                } else {
                    Text(valueText)
                        .font(HATypography.bodyMedium)
                        .foregroundStyle(entity?.isActive == true ? accent : .secondary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
        }
        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: accent, cornerRadius: 10, fillOpacity: 0.01))
        .contextMenu {
            Button {
                store.moreInfoPresentation = .init(entityID: row.entityID)
            } label: {
                Label("More Info & Graph", systemImage: "chart.xyaxis.line")
            }
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        EntitiesCardView(
            card: LovelaceCardConfig(json: ["type": .string("entities"), "title": .string("Salon")], idPrefix: "e"),
            store: AppStore()
        )
        .frame(width: 420)
    }
}
