import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import MapKit
import SwiftUI

/// Renders Home Assistant `map`, `calendar`, `plant-status`, and `empty-state` Lovelace cards natively on tvOS.
struct MapAndCalendarCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    private struct PinItem: Identifiable {
        let id: String
        let title: String
        let subtitle: String
        let coordinate: CLLocationCoordinate2D
        let tint: Color
    }

    var body: some View {
        switch card.kind {
        case .map:
            mapCard
        case .calendar:
            calendarCard
        case .plantStatus:
            plantStatusCard
        default:
            emptyStateCard
        }
    }

    // MARK: - 1. Native MapKit `hui-map-card`

    private static func boundingRegion(for coordinates: [CLLocationCoordinate2D], defaultZoom: Double?) -> MKCoordinateRegion? {
        guard let first = coordinates.first else { return nil }
        var minLat = first.latitude
        var maxLat = first.latitude
        var minLon = first.longitude
        var maxLon = first.longitude

        for c in coordinates.dropFirst() {
            minLat = min(minLat, c.latitude)
            maxLat = max(maxLat, c.latitude)
            minLon = min(minLon, c.longitude)
            maxLon = max(maxLon, c.longitude)
        }

        let minSpan: Double = if let defaultZoom, defaultZoom > 0 {
            max(0.008, 360.0 / pow(2.0, min(max(defaultZoom, 3), 17)))
        } else {
            0.03
        }

        let latDelta = min(140.0, max(minSpan, (maxLat - minLat) * 1.45))
        let lonDelta = min(180.0, max(minSpan, (maxLon - minLon) * 1.45))
        return MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: (minLat + maxLat) / 2.0, longitude: (minLon + maxLon) / 2.0),
            span: MKCoordinateSpan(latitudeDelta: latDelta, longitudeDelta: lonDelta)
        )
    }

    @ViewBuilder
    private var mapCard: some View {
        let explicitIDs = ([card.entityID].compactMap { $0 } + card.entities.map(\.entityID)).filter { !$0.isEmpty }
        let candidateEntities: [HAEntitySnapshot] = if !explicitIDs.isEmpty {
            explicitIDs.compactMap(store.entity(for:))
        } else {
            store.entities.values.filter { [.person, .deviceTracker, .zone].contains($0.domain) }
        }

        let pins: [PinItem] = candidateEntities.compactMap { snap in
            guard let lat = snap.attributes["latitude"]?.doubleValue,
                  let lon = snap.attributes["longitude"]?.doubleValue else {
                return nil
            }
            return PinItem(
                id: snap.entityID,
                title: snap.friendlyName,
                subtitle: snap.formattedState,
                coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon),
                tint: HAEntityColor.accent(for: snap)
            )
        }
        let defaultZoom = card.raw["default_zoom"]?.doubleValue
        let region = Self.boundingRegion(for: pins.map(\.coordinate), defaultZoom: defaultZoom)

        HACardSurface(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .topLeading) {
                    if let region {
                        Map(initialPosition: .region(region), interactionModes: []) {
                            ForEach(pins) { pin in
                                Marker(pin.title, coordinate: pin.coordinate)
                                    .tint(pin.tint)
                            }
                        }
                        .disabled(true)
                        .focusable(false)
                        .allowsHitTesting(false)
                        .frame(height: 220)
                    } else {
                        ZStack {
                            Color(red: 0.07, green: 0.10, blue: 0.14)
                            VStack(spacing: 6) {
                                Image(systemName: "map.fill")
                                    .font(.system(size: 28, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                Text("No GPS coordinates available")
                                    .font(HATypography.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .frame(height: 180)
                    }

                    if let title = store.displayTemplateText(card.title), !title.isEmpty {
                        Text(title)
                            .font(HATypography.cardTitle)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(.black.opacity(0.60), in: Capsule())
                            .padding(12)
                    }
                }
                .clipped()

                if !pins.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(pins) { pin in
                                Button {
                                    store.moreInfoPresentation = .init(entityID: pin.id)
                                } label: {
                                    Label("\(pin.title) · \(pin.subtitle)", systemImage: "location.fill")
                                }
                                .buttonStyle(HAPillButtonStyle(tint: pin.tint))
                            }
                        }
                        .padding(12)
                    }
                } else {
                    Color.clear
                        .frame(height: 1)
                        .haFocusableReadingSurface()
                }
            }
        }
        .focusSection()
    }

    // MARK: - 2. Native `hui-calendar-card`

    @ViewBuilder
    private var calendarCard: some View {
        let explicitIDs = ([card.entityID].compactMap { $0 } + card.entities.map(\.entityID)).filter { !$0.isEmpty }
        let calendarIDs: [String] = if !explicitIDs.isEmpty {
            explicitIDs
        } else {
            store.entities.values
                .filter { $0.entityID.hasPrefix("calendar.") }
                .map(\.entityID)
                .sorted()
        }

        let events = calendarIDs
            .flatMap { store.calendarCache[$0] ?? [] }
            .sorted { $0.start < $1.start }

        HACardSurface {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "calendar")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.haAccent)
                    Text(store.displayTemplateText(card.title) ?? "Calendar")
                        .font(HATypography.cardTitle)
                        .lineLimit(1)
                    Spacer()
                }

                if events.isEmpty {
                    let activeCalMessages = calendarIDs.compactMap { id -> (String, String)? in
                        guard let snap = store.entity(for: id),
                              let msg = snap.attributes["message"]?.stringValue, !msg.isEmpty else { return nil }
                        return (snap.friendlyName, msg)
                    }
                    if activeCalMessages.isEmpty {
                        Text("No upcoming events.")
                            .font(HATypography.caption)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 6)
                    } else {
                        ForEach(activeCalMessages, id: \.0) { calName, msg in
                            HStack {
                                Text(msg)
                                    .font(HATypography.tilePrimary)
                                Spacer()
                                Text(calName)
                                    .font(HATypography.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(events.prefix(6)) { event in
                            HStack(alignment: .center, spacing: 12) {
                                VStack(spacing: 1) {
                                    Text(event.start, format: .dateTime.month(.abbreviated))
                                        .font(HATypography.overline)
                                        .foregroundStyle(.haAccent)
                                    Text(event.start, format: .dateTime.day())
                                        .font(HATypography.callout.monospacedDigit())
                                }
                                .frame(width: 48, height: 46)
                                .background(Color.haAccent.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(event.summary)
                                        .font(HATypography.tilePrimary)
                                        .lineLimit(1)
                                    Text(
                                        event.isAllDay
                                            ? "All day"
                                            : "\(event.start.formatted(.dateTime.hour().minute())) – \(event.end.formatted(.dateTime.hour().minute()))"
                                    )
                                    .font(HATypography.caption)
                                    .foregroundStyle(.secondary)
                                }

                                Spacer(minLength: 4)
                            }
                        }
                    }
                }
            }
        }
        .haFocusableReadingSurface()
        .task(id: calendarIDs.joined(separator: ",")) {
            for id in calendarIDs {
                await store.loadCalendarEventsIfNeeded(for: id)
            }
        }
    }

    // MARK: - 3. `hui-plant-status-card`

    @ViewBuilder
    private var plantStatusCard: some View {
        let entity = card.entityID.flatMap(store.entity(for:))
        let isProblem = entity?.state.lowercased() == "problem"
        let plantMetrics = extractPlantMetrics(from: entity)

        Button {
            Task {
                if let tap = card.tapAction {
                    await store.executeLovelaceAction(tap, fallbackEntityID: card.entityID)
                } else if let entityID = card.entityID {
                    store.moreInfoPresentation = .init(entityID: entityID)
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    Circle()
                        .fill((isProblem ? Color.haWarning : Color.haSuccess).opacity(0.20))
                        .frame(width: 42, height: 42)
                        .overlay {
                            Image(systemName: "leaf.fill")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(isProblem ? Color.haWarning : Color.haSuccess)
                        }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.displayTemplateText(card.title) ?? entity?.friendlyName ?? "Plant")
                            .font(HATypography.cardTitle)
                        Text(entity?.attributes["problem"]?.stringValue.flatMap { $0 == "none" ? nil : "Needs: \($0)" } ?? entity?.formattedState ?? "Healthy")
                            .font(HATypography.tileSecondary)
                            .foregroundStyle(isProblem ? Color.haWarning : Color.secondary)
                    }
                    Spacer()
                }

                if !plantMetrics.isEmpty {
                    HStack(spacing: 10) {
                        ForEach(plantMetrics, id: \.label) { metric in
                            HStack(spacing: 5) {
                                Image(systemName: metric.icon)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(Color.haSuccess)
                                Text("\(metric.label) \(metric.value)")
                                    .font(HATypography.overline)
                                    .foregroundStyle(Color.secondary)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.05), in: Capsule())
                        }
                    }
                }
            }
            .padding(HATVMetrics.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: isProblem ? .haWarning : .haSuccess))
    }

    private func extractPlantMetrics(from entity: HAEntitySnapshot?) -> [(label: String, value: String, icon: String)] {
        guard let entity else { return [] }
        var out: [(String, String, String)] = []
        if let moisture = entity.attributes["moisture"]?.intValue {
            out.append(("Moisture", "\(moisture)%", "drop.fill"))
        }
        if let temp = entity.attributes["temperature"]?.doubleValue {
            out.append(("Temp", "\(temp.formatted(.number.precision(.fractionLength(0...1))))°", "thermometer.medium"))
        }
        if let cond = entity.attributes["conductivity"]?.intValue {
            out.append(("Fertility", "\(cond) µS/cm", "bolt.fill"))
        }
        if let lux = entity.attributes["brightness"]?.intValue ?? entity.attributes["illuminance"]?.intValue {
            out.append(("Light", "\(lux) lx", "sun.max.fill"))
        }
        return out
    }

    // MARK: - 4. `hui-empty-state-card`

    private var emptyStateCard: some View {
        HACardSurface {
            VStack(alignment: .leading, spacing: 6) {
                Text(store.displayTemplateText(card.title) ?? "Empty Section")
                    .font(HATypography.cardTitle)
                if let content = store.displayTemplateText(card.content ?? card.subtitle) {
                    Text(content)
                        .font(HATypography.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .haFocusableReadingSurface()
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        MapAndCalendarCardView(
            card: LovelaceCardConfig(json: ["type": .string("calendar"), "title": .string("Family Agenda")], idPrefix: "cal"),
            store: AppStore()
        )
        .frame(width: 460)
    }
}
