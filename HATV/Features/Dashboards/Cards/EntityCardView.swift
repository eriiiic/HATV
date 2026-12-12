import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Authentic Home Assistant `hui-entity-card`, `hui-statistic-card`, and `hui-clock-card`
/// (`HAEntityCard` in `home-assistant/iOS`: entity name + icon on top, big value + baseline unit below).
struct EntityCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        if card.kind == .clock {
            clockBody
        } else {
            entityBody
        }
    }

    private var statType: String {
        card.raw["stat_type"]?.stringValue?.lowercased() ?? "mean"
    }

    private var statisticComputedValue: Double? {
        guard card.kind == .statistic, let entityID = card.entityID else { return nil }
        let preferChange = statType == "change"
        let key = "stat:\(entityID)#\(card.hoursToShow)#auto#\(preferChange ? "chg" : "mean")"
        guard let pts = store.historyCache[key], !pts.isEmpty else { return nil }
        let values = pts.map(\.value)
        switch statType {
        case "change":
            return values.reduce(0, +)
        case "min":
            return values.min()
        case "max":
            return values.max()
        default:
            return values.reduce(0, +) / Double(values.count)
        }
    }

    private var entityBody: some View {
        let entity = card.entityID.flatMap(store.entity(for:))
        let accent = HAEntityColor.resolveLovelaceColor(card.color, fallbackEntity: entity)
            ?? entity.map(HAEntityColor.accent(for:))
            ?? .haPrimary
        let symbol = card.icon.flatMap { HAIconResolver.symbolName(forRawIcon: $0) }
            ?? entity.map(HAIconResolver.symbolName(for:))
            ?? "circle.fill"
        let unit: String? = card.attribute != nil ? card.unit : (card.unit ?? entity?.unitOfMeasurement)
        let computedStat = statisticComputedValue

        let isNumericDisplay: Bool = {
            if computedStat != nil { return true }
            if let attr = card.attribute {
                return entity?.attributes[attr]?.doubleValue != nil
            }
            return entity?.numericState != nil
        }()

        let rawValue: String = {
            if let computedStat {
                return computedStat.formatted(.number.precision(.fractionLength(0...1)))
            }
            if let attr = card.attribute, let val = entity?.attributes[attr] {
                return val.stringValue ?? val.doubleValue.map { $0.formatted(.number.precision(.fractionLength(0...1))) } ?? "—"
            }
            if let num = entity?.numericState {
                return num.formatted(.number.precision(.fractionLength(0...1)))
            }
            return entity?.formattedState ?? "—"
        }()

        let resolvedTitle = store.displayTemplateText(card.title) ?? entity?.friendlyName ?? card.entityID ?? "Entity"

        return Button {
            Task {
                if let tap = card.tapAction {
                    await store.executeLovelaceAction(tap, fallbackEntityID: card.entityID)
                } else if let entityID = card.entityID {
                    store.moreInfoPresentation = .init(entityID: entityID)
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    Text(resolvedTitle)
                        .font(HATypography.bodyMedium)
                        .foregroundStyle(Color.secondary)
                        .lineLimit(1)

                    Spacer(minLength: 8)

                    Image(systemName: symbol)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(accent)
                }

                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(rawValue)
                        .font(HATypography.entityValue)
                        .foregroundStyle(Color.primary)
                        .lineLimit(1)

                    if let unit, !unit.isEmpty, isNumericDisplay {
                        Text(unit)
                            .font(HATypography.body)
                            .foregroundStyle(Color.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .padding(HATVMetrics.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: accent))
        .contextMenu {
            if let entityID = card.entityID {
                Button {
                    Task { await store.executeHoldAction(card.holdAction, fallbackEntityID: entityID) }
                } label: {
                    Label("More Info", systemImage: "info.circle")
                }
                FavoriteToggleMenuButton(entityID: entityID, store: store)
            }
        }
        .onPlayPauseCommand {
            if let entityID = card.entityID {
                Task { await store.executeHoldAction(card.holdAction, fallbackEntityID: entityID) }
            }
        }
        .task(id: "\(card.kind)#\(card.entityID ?? "")#\(card.hoursToShow)#\(statType)") {
            if card.kind == .statistic, let entityID = card.entityID {
                await store.loadRecorderStatisticsIfNeeded(
                    for: entityID,
                    hours: card.hoursToShow,
                    preferChange: statType == "change"
                )
            }
        }
    }

    private var clockBody: some View {
        TimelineView(.periodic(from: .now, by: 15)) { context in
            HACardSurface {
                VStack(alignment: .leading, spacing: 4) {
                    if let title = store.displayTemplateText(card.title), !title.isEmpty {
                        Text(title)
                            .font(HATypography.captionBold)
                            .foregroundStyle(.secondary)
                    }
                    Text(context.date, format: .dateTime.hour().minute())
                        .font(HATypography.bigState)
                    Text(context.date, format: .dateTime.weekday(.wide).day().month())
                        .font(HATypography.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .haFocusableReadingSurface()
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        EntityCardView(
            card: LovelaceCardConfig(json: ["type": .string("entity"), "name": .string("Living Room Temp")], idPrefix: "ent"),
            store: AppStore()
        )
        .frame(width: 320)
    }
}
