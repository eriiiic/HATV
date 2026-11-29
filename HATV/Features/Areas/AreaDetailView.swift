import HATVDesignSystem
import HATVIconic
import HATVModels
import SwiftUI

/// Detailed room view listing all visible entities in an Area grouped by Home Assistant domain,
/// rendering full interactive Thermostat dial cards directly for climate entities + room-level lighting controls.
struct AreaDetailView: View {
    let area: HAArea
    @Bindable var store: AppStore

    private let columns = [
        GridItem(.adaptive(minimum: 320, maximum: 420), spacing: HATVMetrics.gridSpacing),
    ]

    private let climateColumns = [
        GridItem(.adaptive(minimum: 380, maximum: 520), spacing: 16),
    ]

    var body: some View {
        let roomEntities = store.entities(in: area)
        let lights = roomEntities.filter { $0.domain == .light }
        let climates = roomEntities.filter { $0.domain == .climate }
        let nonClimateEntities = roomEntities.filter { $0.domain != .climate }
        let grouped = groupByDomain(nonClimateEntities)

        ScrollView {
            VStack(alignment: .leading, spacing: HATVMetrics.sectionSpacing) {
                HStack(alignment: .center, spacing: 16) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(area.name)
                            .font(HATypography.pageTitle)
                        Text("\(roomEntities.count) entities")
                            .font(HATypography.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    if !lights.isEmpty {
                        HStack(spacing: 10) {
                            Button {
                                Task {
                                    await store.callService(
                                        domain: "light",
                                        service: "turn_on",
                                        entityIDs: lights.map(\.entityID)
                                    )
                                }
                            } label: {
                                Label("All Lights On", systemImage: "lightbulb.fill")
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: lights.contains(where: \.isActive), tint: .haActiveAmber))

                            Button {
                                Task {
                                    await store.callService(
                                        domain: "light",
                                        service: "turn_off",
                                        entityIDs: lights.map(\.entityID)
                                    )
                                }
                            } label: {
                                Label("All Lights Off", systemImage: "lightbulb.slash")
                            }
                            .buttonStyle(HAPillButtonStyle())
                        }
                    }
                }
                .padding(.top, 8)
                .focusSection()

                if roomEntities.isEmpty {
                    HATVEmptyStateView(
                        symbolName: "tray",
                        title: "No Entities in \(area.name)",
                        message: "Assign devices or entities to this area in Home Assistant to control them here."
                    )
                } else {
                    // Render full interactive Thermostat cards directly in the room (not hidden behind a popup!)
                    if !climates.isEmpty {
                        VStack(alignment: .leading, spacing: 14) {
                            HATVSectionHeader(
                                title: "Climate & Thermostats",
                                subtitle: "\(climates.count)",
                                symbolName: "thermometer.medium"
                            )

                            LazyVGrid(columns: climateColumns, spacing: 16) {
                                ForEach(climates) { climate in
                                    ThermostatCardView.forEntity(climate, store: store)
                                }
                            }
                        }
                        .focusSection()
                    }

                    ForEach(grouped, id: \.title) { group in
                        VStack(alignment: .leading, spacing: 14) {
                            HATVSectionHeader(
                                title: group.title,
                                subtitle: "\(group.entities.count)",
                                symbolName: group.symbol
                            )

                            LazyVGrid(columns: columns, spacing: HATVMetrics.gridSpacing) {
                                ForEach(group.entities) { entity in
                                    HATVEntityTile(
                                        entity: entity,
                                        onTap: {
                                            Task { await store.performPrimaryAction(for: entity) }
                                        },
                                        onLongPress: {
                                            store.moreInfoPresentation = .init(entityID: entity.entityID)
                                        }
                                    )
                                }
                            }
                            .focusSection()
                        }
                    }
                }
            }
            .padding(.horizontal, HATVMetrics.screenHorizontalPadding)
            .padding(.vertical, HATVMetrics.screenVerticalPadding)
        }
    }

    private func groupByDomain(_ entities: [HAEntitySnapshot]) -> [(title: String, symbol: String, entities: [HAEntitySnapshot])] {
        let preferredOrder: [HAEntityDomain] = [
            .light, .mediaPlayer, .camera, .cover, .lock, .alarmControlPanel,
            .switch, .fan, .scene, .script, .button, .binarySensor, .sensor,
        ]
        var buckets: [String: (symbol: String, items: [HAEntitySnapshot])] = [:]
        var orderedTitles: [String] = []

        for domain in preferredOrder {
            let matching = entities.filter { $0.domain == domain }
            guard !matching.isEmpty else { continue }
            let title = domain.displayGroupTitle
            if buckets[title] == nil {
                orderedTitles.append(title)
                buckets[title] = (HAIconResolver.domainSymbolName(domain: domain, isActive: true), matching)
            } else {
                buckets[title]?.items.append(contentsOf: matching)
            }
        }

        let remaining = entities.filter { !preferredOrder.contains($0.domain) }
        if !remaining.isEmpty {
            orderedTitles.append("Other")
            buckets["Other"] = ("square.grid.2x2.fill", remaining)
        }

        return orderedTitles.compactMap { title in
            guard let bucket = buckets[title] else { return nil }
            return (title, bucket.symbol, bucket.items)
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        AreaDetailView(area: HAArea(areaID: "living", name: "Living Room"), store: AppStore())
    }
}
