import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Native tvOS renderer for `custom:trash-card` and `custom:garbage-collection-card`,
/// displaying upcoming waste & recycling pickup countdown badges (`Today`, `Tomorrow`, `In X days`).
struct TrashCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    private struct PickupItem: Identifiable {
        let id: String
        let title: String
        let subtitle: String
        let daysAway: Int?
        let symbol: String
        let tint: Color
        let entityID: String?
    }

    private func pickupItems() -> [PickupItem] {
        var result: [PickupItem] = []

        // 1. Entities configured on the card
        let configuredIDs: [String] = {
            var ids = card.entityItems.map(\.entityID)
            if let eid = card.entityID, !ids.contains(eid) { ids.insert(eid, at: 0) }
            if let patternArr = card.raw["entities"]?.arrayValue {
                for entry in patternArr {
                    if let s = entry.stringValue, !ids.contains(s) { ids.append(s) }
                    if let obj = entry.objectValue, let s = obj["entity"]?.stringValue, !ids.contains(s) { ids.append(s) }
                }
            }
            return ids
        }()

        for eid in configuredIDs {
            guard let snap = store.entity(for: eid) else { continue }
            let days = snap.attributes["days"]?.intValue ?? snap.numericState.map { Int($0.rounded()) }
            let lower = (snap.entityID + " " + snap.friendlyName).lowercased()
            let tint: Color = {
                if lower.contains("recycl") || lower.contains("yellow") || lower.contains("jaune") || lower.contains("plastic") { return .haActiveAmber }
                if lower.contains("organic") || lower.contains("compost") || lower.contains("green") || lower.contains("bio") { return .haSuccess }
                if lower.contains("paper") || lower.contains("blue") || lower.contains("bleu") { return .haPrimary }
                if lower.contains("glass") || lower.contains("verre") { return .haInfo }
                return .haAccent
            }()
            let subtitle: String = {
                if let days {
                    if days <= 0 { return "Today" }
                    if days == 1 { return "Tomorrow" }
                    return "In \(days) days"
                }
                return snap.formattedState
            }()
            result.append(PickupItem(
                id: eid,
                title: snap.friendlyName,
                subtitle: subtitle,
                daysAway: days,
                symbol: HAIconResolver.symbolName(for: snap),
                tint: tint,
                entityID: eid
            ))
        }

        // 2. Fallback: Calendar events if a calendar entity is referenced
        if result.isEmpty, let calID = configuredIDs.first(where: { $0.hasPrefix("calendar.") }),
           let events = store.calendarCache[calID] {
            let cal = Calendar.current
            for event in events.prefix(5) {
                let days = cal.dateComponents([.day], from: cal.startOfDay(for: .now), to: cal.startOfDay(for: event.start)).day ?? 0
                let subtitle = days <= 0 ? "Today" : (days == 1 ? "Tomorrow" : "In \(days) days")
                result.append(PickupItem(
                    id: event.id,
                    title: event.summary,
                    subtitle: subtitle,
                    daysAway: days,
                    symbol: "trash.fill",
                    tint: days <= 1 ? .haActiveAmber : .haSuccess,
                    entityID: calID
                ))
            }
        }

        return result.sorted { ($0.daysAway ?? 999) < ($1.daysAway ?? 999) }
    }

    var body: some View {
        let items = pickupItems()
        let title = card.title.flatMap { store.displayTemplateText($0) } ?? card.title ?? "Upcoming Pickups"

        HACardSurface {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label(title, systemImage: "trash.fill")
                        .font(HATypography.cardTitle)
                    Spacer()
                }

                if items.isEmpty {
                    Text("No upcoming collection dates scheduled.")
                        .font(HATypography.caption)
                        .foregroundStyle(Color.secondary)
                } else {
                    HStack(spacing: 12) {
                        ForEach(items.prefix(4)) { item in
                            Button {
                                if let eid = item.entityID {
                                    store.moreInfoPresentation = .init(entityID: eid)
                                }
                            } label: {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Circle()
                                            .fill(item.tint.opacity(0.22))
                                            .frame(width: 36, height: 36)
                                            .overlay {
                                                Image(systemName: item.symbol)
                                                    .font(.system(size: 16, weight: .semibold))
                                                    .foregroundStyle(item.tint)
                                            }
                                        Spacer()
                                        if let days = item.daysAway, days <= 1 {
                                            HATVStatusPill(title: item.subtitle, symbolName: "bell.fill", tint: item.tint)
                                        }
                                    }

                                    Text(item.title)
                                        .font(HATypography.tilePrimary)
                                        .foregroundStyle(Color.primary)
                                        .lineLimit(1)

                                    Text(item.subtitle)
                                        .font(HATypography.captionBold)
                                        .foregroundStyle(item.tint)
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(HAFocusableSurfaceButtonStyle(accent: item.tint, cornerRadius: 14, fillOpacity: 0.05))
                        }
                    }
                }
            }
        }
        .focusSection()
    }
}
