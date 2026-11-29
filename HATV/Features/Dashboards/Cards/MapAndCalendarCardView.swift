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

        HACardSurface(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .topLeading) {
                    if let first = pins.first {
                        Map(
                            initialPosition: .region(
                                MKCoordinateRegion(
                                    center: first.coordinate,
                                    span: MKCoordinateSpan(latitudeDelta: 0.04, longitudeDelta: 0.04)
                                )
                            ),
                            interactionModes: []
                        ) {
                            ForEach(pins) { pin in
                                Marker(pin.title, coordinate: pin.coordinate)
                                    .tint(pin.tint)
                            }
                        }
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

                    if let title = card.title, !title.isEmpty {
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
                    Text(card.title ?? "Calendar")
                        .font(HATypography.cardTitle)
                        .lineLimit(1)
                    Spacer()
                }

                if events.isEmpty {
                    // Fallback to active calendar entity `message` attribute if REST calendar endpoint is empty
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
                                .frame(width: 44, height: 42)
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

        Button {
            if let entityID = card.entityID {
                store.moreInfoPresentation = .init(entityID: entityID)
            }
        } label: {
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
                    Text(card.title ?? entity?.friendlyName ?? "Plant")
                        .font(HATypography.cardTitle)
                    Text(entity?.formattedState ?? "Healthy")
                        .font(HATypography.tileSecondary)
                        .foregroundStyle(isProblem ? Color.haWarning : Color.secondary)
                }
                Spacer()
            }
            .padding(HATVMetrics.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: isProblem ? .haWarning : .haSuccess))
    }

    // MARK: - 4. `hui-empty-state-card`

    private var emptyStateCard: some View {
        HACardSurface {
            VStack(alignment: .leading, spacing: 6) {
                Text(card.title ?? "Empty Section")
                    .font(HATypography.cardTitle)
                if let content = card.content ?? card.subtitle {
                    Text(content)
                        .font(HATypography.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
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
