import HATVDesignSystem
import HATVLovelace
import HATVModels
import SwiftUI

/// Native tvOS renderer for `custom:battery-state-card`, displaying color-coded battery levels
/// sorted lowest-first with low-battery warning badges and tap-to-More-Info.
struct BatteryStateCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    private var batteryEntities: [HAEntitySnapshot] {
        let configured = card.entityItems.compactMap { store.entity(for: $0.entityID) }
        let source: [HAEntitySnapshot]
        if !configured.isEmpty {
            source = configured
        } else {
            source = store.entities.values.filter {
                $0.domain == .sensor
                    && ($0.deviceClass?.lowercased() == "battery" || $0.entityID.lowercased().contains("battery"))
                    && !$0.isUnavailable
                    && $0.numericState != nil
            }
        }

        let maxLimit = card.raw["collapse"]?.intValue ?? 10
        return Array(
            source
                .sorted { ($0.numericState ?? 101) < ($1.numericState ?? 101) }
                .prefix(max(1, maxLimit))
        )
    }

    private func batteryColor(for pct: Double) -> Color {
        if pct <= 20 { return .haError }
        if pct <= 45 { return .haWarning }
        return .haSuccess
    }

    private func batterySymbol(for pct: Double) -> String {
        if pct >= 85 { return "battery.100percent" }
        if pct >= 60 { return "battery.75percent" }
        if pct >= 35 { return "battery.50percent" }
        if pct >= 15 { return "battery.25percent" }
        return "battery.0percent"
    }

    var body: some View {
        let items = batteryEntities
        let lowCount = items.filter { ($0.numericState ?? 100) <= 20 }.count
        let title = card.title.flatMap { store.displayTemplateText($0) } ?? card.title ?? "Battery Health"

        HACardSurface {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label(title, systemImage: "battery.100percent")
                        .font(HATypography.cardTitle)
                    Spacer()
                    if lowCount > 0 {
                        HATVStatusPill(title: "\(lowCount) Low", symbolName: "exclamationmark.triangle.fill", tint: .haError)
                    } else {
                        HATVStatusPill(title: "\(items.count) OK", symbolName: "checkmark.circle.fill", tint: .haSuccess)
                    }
                }

                if items.isEmpty {
                    Text("No battery sensors found.")
                        .font(HATypography.caption)
                        .foregroundStyle(Color.secondary)
                } else {
                    VStack(spacing: 8) {
                        ForEach(items) { entity in
                            let pct = min(100, max(0, entity.numericState ?? 0))
                            let tint = batteryColor(for: pct)
                            Button {
                                store.moreInfoPresentation = .init(entityID: entity.entityID)
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: batterySymbol(for: pct))
                                        .font(.system(size: 18, weight: .semibold))
                                        .foregroundStyle(tint)
                                        .frame(width: 28)

                                    Text(entity.friendlyName)
                                        .font(HATypography.tilePrimary)
                                        .foregroundStyle(Color.primary)
                                        .lineLimit(1)

                                    Spacer(minLength: 8)

                                    GeometryReader { geo in
                                        ZStack(alignment: .leading) {
                                            Capsule().fill(Color.white.opacity(0.08))
                                            Capsule()
                                                .fill(tint)
                                                .frame(width: max(6, geo.size.width * CGFloat(pct / 100.0)))
                                        }
                                    }
                                    .frame(width: 110, height: 8)

                                    Text("\(Int(pct.rounded()))%")
                                        .font(HATypography.captionBold.monospacedDigit())
                                        .foregroundStyle(tint)
                                        .frame(width: 48, alignment: .trailing)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                            }
                            .buttonStyle(HAFocusableSurfaceButtonStyle(accent: tint, cornerRadius: 10, fillOpacity: 0.02))
                        }
                    }
                }
            }
        }
        .focusSection()
    }
}
