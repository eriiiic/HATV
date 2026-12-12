import HATVDesignSystem
import HATVIconic
import HATVModels
import SwiftUI

/// Authentic Home Assistant `ha-more-info-dialog` for Apple TV (including `more-info-weather`
/// with `Daily` / `Hourly` / `Twice Daily` forecast tabs and atmospheric rows).
struct MoreInfoSheetView: View {
    @Environment(\.dismiss) private var dismiss

    private enum FocusRegion: Hashable {
        case header
        case controls
    }

    let entityID: String
    @Bindable var store: AppStore
    @State private var historyHours: Int = 24
    @State private var showAttributes = false
    @State private var selectedWeatherTab: String = "daily"
    @FocusState private var focusedRegion: FocusRegion?

    var body: some View {
        let entity = store.entity(for: entityID)
        let accent = entity.map(HAEntityColor.accent(for:)) ?? .haAccent
        let breadcrumb = [
            store.areaName(for: entityID),
            store.deviceName(for: entityID),
        ].compactMap { $0 }

        ZStack {
            Color.black.opacity(0.62)
                .ignoresSafeArea()

            HACardSurface(cornerRadius: 26, padding: 0) {
                VStack(spacing: 0) {
                    // Dialog Header (`ha-dialog-header`)
                    HStack(alignment: .center, spacing: 16) {
                        VStack(alignment: .leading, spacing: 3) {
                            if !breadcrumb.isEmpty {
                                Text(breadcrumb.joined(separator: " ▸ "))
                                    .font(HATypography.captionBold)
                                    .foregroundStyle(Color.secondary)
                                    .lineLimit(1)
                            }
                            Text(entity?.friendlyName ?? entityID)
                                .font(HATypography.pageTitle)
                                .foregroundStyle(Color.primary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }

                        Spacer()

                        GlassEffectContainer(spacing: 12) {
                            HStack(spacing: 12) {
                                let isFavorite = store.isFavoriteEntity(entityID)
                                Button {
                                    store.toggleFavoriteEntity(entityID)
                                } label: {
                                    Image(systemName: isFavorite ? "star.fill" : "star")
                                }
                                .buttonStyle(HATVGlassIconButtonStyle(isSelected: isFavorite, tint: .haActiveAmber, size: 60))
                                .accessibilityLabel(isFavorite ? "Remove from Favorites" : "Add to Favorites")

                                Button {
                                    showAttributes.toggle()
                                } label: {
                                    Image(systemName: "info.circle")
                                }
                                .buttonStyle(HATVGlassIconButtonStyle(isSelected: showAttributes, tint: .haAccent, size: 60))
                                .accessibilityLabel("Toggle Attributes")

                                Button {
                                    dismiss()
                                } label: {
                                    Image(systemName: "xmark")
                                }
                                .buttonStyle(HATVGlassIconButtonStyle(size: 60))
                                .accessibilityLabel("Close")
                            }
                        }
                    }
                    .padding(.horizontal, 28)
                    .padding(.vertical, 18)
                    .background(Color.white.opacity(0.03))
                    .overlay(alignment: .bottom) {
                        Rectangle()
                            .fill(Color.white.opacity(0.08))
                            .frame(height: 1)
                    }
                    .focused($focusedRegion, equals: .header)
                    .focusSection()

                    // Scrollable Dialog Body
                    ScrollView {
                        if let entity {
                            VStack(spacing: 24) {
                                // State Hero (`ha-more-info-state-header`)
                                HStack(spacing: 18) {
                                    Circle()
                                        .fill(entity.isActive ? accent.opacity(0.22) : Color.white.opacity(0.08))
                                        .frame(width: 60, height: 60)
                                        .overlay {
                                            if entity.domain == .weather {
                                                Image(systemName: HAIconResolver.weatherSymbolName(for: entity.state))
                                                    .font(.system(size: 30, weight: .semibold))
                                                    .symbolRenderingMode(.multicolor)
                                            } else {
                                                Image(systemName: HAIconResolver.symbolName(for: entity))
                                                    .font(.system(size: 28, weight: .semibold))
                                                    .foregroundStyle(entity.isActive ? accent : Color.secondary)
                                            }
                                        }

                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(entity.formattedState)
                                            .font(HATypography.bigState)
                                            .foregroundStyle(Color.primary)
                                            .lineLimit(1)

                                        HStack(spacing: 12) {
                                            if let secondary = entity.secondaryStatus, !secondary.isEmpty {
                                                Text(secondary)
                                                    .font(HATypography.callout)
                                                    .foregroundStyle(accent)
                                            }
                                            if let updated = entity.lastUpdated {
                                                Text("Updated \(updated, style: .relative) ago")
                                                    .font(HATypography.caption)
                                                    .foregroundStyle(Color.secondary)
                                            }
                                        }
                                    }

                                    Spacer()
                                }
                                .padding(.horizontal, 4)

                                // Domain-Specific Graphical Controls
                                domainControls(for: entity)
                                    .focused($focusedRegion, equals: .controls)

                                // 24h / 7d History Graph & State Timeline
                                if entity.domain != .weather {
                                    VStack(alignment: .leading, spacing: 12) {
                                        HStack {
                                            Text("History")
                                                .font(HATypography.sectionTitle)
                                                .foregroundStyle(Color.primary)
                                            Spacer()
                                            GlassEffectContainer(spacing: 10) {
                                                HStack(spacing: 10) {
                                                    Button("24 Hours") {
                                                        historyHours = 24
                                                    }
                                                    .buttonStyle(HATVGlassControlButtonStyle(isSelected: historyHours == 24, tint: .haPrimary, minHeight: 52))

                                                    Button("7 Days") {
                                                        historyHours = 168
                                                    }
                                                    .buttonStyle(HATVGlassControlButtonStyle(isSelected: historyHours == 168, tint: .haPrimary, minHeight: 52))
                                                }
                                            }
                                        }

                                        EntityHistoryChartView(
                                            entity: entity,
                                            hours: historyHours,
                                            store: store
                                        )
                                        .haFocusableReadingSurface(cornerRadius: 16)
                                    }
                                }

                                // Entity Attributes Inspector
                                if showAttributes {
                                    attributesInspector(for: entity)
                                        .haFocusableReadingSurface(cornerRadius: 16)
                                }
                            }
                            .padding(28)
                        } else {
                            HATVEmptyStateView(
                                symbolName: "questionmark.circle",
                                title: "Entity Unavailable",
                                message: entityID
                            )
                        }
                    }
                }
            }
            .frame(width: 1060)
            .frame(maxHeight: 920)
        }
        .onAppear {
            if let dom = store.entity(for: entityID)?.domain,
               dom != .sensor && dom != .binarySensor {
                focusedRegion = .controls
            } else {
                focusedRegion = .header
            }
        }
        .onPlayPauseCommand {
            if let entity = store.entity(for: entityID), entity.domain == .mediaPlayer {
                Task {
                    await store.callService(domain: "media_player", service: "media_play_pause", entityIDs: [entity.entityID])
                }
            }
        }
        .onExitCommand {
            dismiss()
        }
    }

    @ViewBuilder
    private func domainControls(for entity: HAEntitySnapshot) -> some View {
        switch entity.domain {
        case .weather:
            weatherMoreInfoControl(for: entity)
        case .light:
            LightControlView(entity: entity, store: store)
        case .climate, .waterHeater:
            ClimateControlView(entity: entity, store: store)
        case .mediaPlayer:
            MediaPlayerControlView(entity: entity, store: store)
        case .cover:
            CoverControlView(entity: entity, store: store)
        case .lock:
            LockControlView(entity: entity, store: store)
        case .alarmControlPanel:
            AlarmControlView(entity: entity, store: store)
        case .timer:
            timerMoreInfoControl(for: entity)
        case .vacuum:
            VacuumControlView(entity: entity, store: store)
        case .camera:
            let cameraEvents = store.recentEvents(forCameraEntityID: entity.entityID)
            VStack(spacing: 14) {
                LiveCameraSnapshotView(entityID: entity.entityID, store: store, refreshInterval: 3.0)
                    .frame(height: 320)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                Button {
                    store.presentCamera(entityID: entity.entityID)
                } label: {
                    Label("Open Fullscreen Live Stream", systemImage: "play.fill")
                }
                .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haPrimary))

                if !cameraEvents.isEmpty {
                    HACardSurface(cornerRadius: 14, padding: 14) {
                        VStack(alignment: .leading, spacing: 10) {
                            Label("Recent Camera Activity", systemImage: "clock.arrow.circlepath")
                                .font(HATypography.cardTitle)
                            ForEach(cameraEvents.prefix(5)) { event in
                                HStack(spacing: 10) {
                                    Image(systemName: event.symbol)
                                        .foregroundStyle(event.isActive ? Color.haActiveAmber : Color.secondary)
                                    Text(event.title)
                                        .font(HATypography.tilePrimary)
                                        .lineLimit(1)
                                    Spacer()
                                    Text(event.stateText)
                                        .font(HATypography.captionBold)
                                        .foregroundStyle(event.isActive ? Color.haActiveAmber : Color.secondary)
                                    if let ts = event.timestamp {
                                        Text(ts, style: .relative)
                                            .font(HATypography.overline)
                                            .foregroundStyle(Color.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .focusSection()
        default:
            DomainStateControlView(entity: entity, store: store)
        }
    }

    // MARK: - Live Timer Countdown Controls

    private func timerMoreInfoControl(for entity: HAEntitySnapshot) -> some View {
        let state = entity.state.lowercased()
        let isActive = state == "active"
        let isPaused = state == "paused"

        return HACardSurface(cornerRadius: 14, padding: 20) {
            VStack(spacing: 18) {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(entity.timerFormattedRemaining(at: context.date) ?? entity.timerDurationAttribute ?? "00:00")
                        .font(.system(size: 56, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(isActive ? Color.haActiveAmber : Color.primary)
                }

                if let duration = entity.timerDurationAttribute {
                    Text("Duration: \(duration)")
                        .font(HATypography.caption)
                        .foregroundStyle(Color.secondary)
                }

                HStack(spacing: 12) {
                    if !isActive {
                        Button {
                            Task { await store.callService(domain: "timer", service: "start", entityIDs: [entity.entityID]) }
                        } label: {
                            Label(isPaused ? "Resume" : "Start", systemImage: "play.fill")
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haSuccess))
                    }

                    if isActive {
                        Button {
                            Task { await store.callService(domain: "timer", service: "pause", entityIDs: [entity.entityID]) }
                        } label: {
                            Label("Pause", systemImage: "pause.fill")
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haWarning))
                    }

                    if isActive || isPaused {
                        Button {
                            Task { await store.callService(domain: "timer", service: "cancel", entityIDs: [entity.entityID]) }
                        } label: {
                            Label("Cancel", systemImage: "xmark.circle.fill")
                        }
                        .buttonStyle(HAPillButtonStyle(tint: .haError))

                        Button {
                            Task { await store.callService(domain: "timer", service: "finish", entityIDs: [entity.entityID]) }
                        } label: {
                            Label("Finish", systemImage: "checkmark.circle.fill")
                        }
                        .buttonStyle(HAPillButtonStyle())
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
        .focusSection()
    }

    // MARK: - Official `more-info-weather` Forecast & Atmospheric Details

    private func weatherMoreInfoControl(for entity: HAEntitySnapshot) -> some View {
        let supportedTypes = supportedWeatherForecastTypes(for: entity)
        let activeType = supportedTypes.contains(selectedWeatherTab) ? selectedWeatherTab : (supportedTypes.first ?? "daily")
        let slots = store.weatherForecast(for: entity.entityID, preferredType: activeType)
        let isHourly = activeType == "hourly"
        let isTwiceDaily = activeType == "twice_daily"

        return VStack(alignment: .leading, spacing: 18) {
            HACardSurface(cornerRadius: 14, padding: 18) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Forecast")
                            .font(HATypography.cardTitle)
                        Spacer()
                        HStack(spacing: 8) {
                            ForEach(supportedTypes, id: \.self) { fType in
                                let label: String = switch fType {
                                case "hourly": "Hourly"
                                case "twice_daily": "Day / Night"
                                default: "Daily"
                                }
                                Button(label) {
                                    selectedWeatherTab = fType
                                }
                                .buttonStyle(HAPillButtonStyle(isSelected: activeType == fType, tint: .haPrimary))
                            }
                        }
                    }

                    if slots.isEmpty {
                        HStack(spacing: 10) {
                            ProgressView().tint(.haAccent)
                            Text("Loading forecast…")
                                .font(HATypography.caption)
                                .foregroundStyle(Color.secondary)
                        }
                        .padding(.vertical, 12)
                    } else {
                        ScrollView(.horizontal) {
                            HStack(spacing: 10) {
                                ForEach(slots.prefix(12)) { slot in
                                    VStack(spacing: 6) {
                                        Text(
                                            isHourly
                                                ? slot.datetime.formatted(.dateTime.hour().minute())
                                                : (isTwiceDaily
                                                   ? "\(slot.datetime.formatted(.dateTime.weekday(.abbreviated))) \((slot.isDaytime == false) ? "Night" : "Day")"
                                                   : slot.datetime.formatted(.dateTime.weekday(.abbreviated).day()))
                                        )
                                        .font(HATypography.captionBold)
                                        .foregroundStyle(Color.secondary)

                                        Image(systemName: HAIconResolver.weatherSymbolName(for: slot.condition))
                                            .font(.system(size: 22, weight: .semibold))
                                            .symbolRenderingMode(.multicolor)
                                            .frame(height: 26)

                                        if let high = slot.temperature {
                                            Text("\(Int(high.rounded()))°")
                                                .font(HATypography.callout)
                                                .foregroundStyle(Color.primary)
                                        }
                                        if !isHourly, let low = slot.lowTemperature {
                                            Text("\(Int(low.rounded()))°")
                                                .font(HATypography.caption)
                                                .foregroundStyle(Color.secondary)
                                        }
                                        if let mm = slot.precipitation, mm >= 0.1 {
                                            Text("\(mm.formatted(.number.precision(.fractionLength(0...1)))) mm")
                                                .font(HATypography.overline)
                                                .foregroundStyle(Color.haInfo)
                                        } else if let prob = slot.precipitationProbability, prob > 0 {
                                            Text("\(prob)%")
                                                .font(HATypography.overline)
                                                .foregroundStyle(Color.haInfo)
                                        }
                                    }
                                    .frame(width: 96)
                                    .padding(.vertical, 10)
                                    .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .haFocusableReadingSurface(cornerRadius: 12)
                                }
                            }
                        }
                        .scrollIndicators(.hidden)
                    }
                }
            }
            .focusSection()

            // Atmospheric rows (`more-info-weather.ts` rows)
            HACardSurface(cornerRadius: 14, padding: 18) {
                let rows = weatherDetailRows(for: entity)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)], spacing: 12) {
                    ForEach(rows, id: \.title) { row in
                        HStack(spacing: 10) {
                            Image(systemName: row.icon)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(Color.haAccent)
                                .frame(width: 24)
                            Text(row.title)
                                .font(HATypography.caption)
                                .foregroundStyle(Color.secondary)
                            Spacer()
                            Text(row.value)
                                .font(HATypography.captionBold)
                                .foregroundStyle(Color.primary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }
            .haFocusableReadingSurface(cornerRadius: 14)
        }
        .task(id: "\(entity.entityID)#\(activeType)") {
            await store.loadWeatherForecastIfNeeded(for: entity.entityID, type: activeType)
        }
    }

    private func supportedWeatherForecastTypes(for entity: HAEntitySnapshot) -> [String] {
        guard let features = entity.attributes["supported_features"]?.intValue, features > 0 else {
            return ["daily", "hourly"]
        }
        var result: [String] = []
        if (features & 1) != 0 { result.append("daily") }
        if (features & 2) != 0 { result.append("hourly") }
        if (features & 4) != 0 { result.append("twice_daily") }
        return result.isEmpty ? ["daily", "hourly"] : result
    }

    private func weatherDetailRows(for entity: HAEntitySnapshot) -> [(icon: String, title: String, value: String)] {
        var rows: [(String, String, String)] = []
        if let feels = entity.apparentTemperature {
            rows.append(("thermometer.medium", "Feels like", "\(feels.formatted(.number.precision(.fractionLength(0...1)))) \(entity.temperatureUnit)"))
        }
        if let hum = entity.humidity {
            rows.append(("humidity.fill", "Humidity", "\(hum)%"))
        }
        if let pres = entity.pressure {
            rows.append(("gauge.with.dots.needle.50percent", "Barometric pressure", "\(Int(pres.rounded())) \(entity.pressureUnit ?? "hPa")"))
        }
        if let wind = entity.windSpeed {
            let dir = entity.windCardinalDirection.map { " (\($0))" } ?? ""
            rows.append(("wind", "Wind speed", "\(wind.formatted(.number.precision(.fractionLength(0...1)))) \(entity.windSpeedUnit ?? "")\(dir)"))
        }
        if let gust = entity.windGustSpeed {
            rows.append(("wind.snow", "Wind gust", "\(gust.formatted(.number.precision(.fractionLength(0...1)))) \(entity.windSpeedUnit ?? "")"))
        }
        if let dew = entity.dewPoint {
            rows.append(("drop.degreesign.fill", "Dew point", "\(dew.formatted(.number.precision(.fractionLength(0...1)))) \(entity.temperatureUnit)"))
        }
        if let vis = entity.visibility {
            rows.append(("eye.fill", "Visibility", "\(vis.formatted(.number.precision(.fractionLength(0...1)))) \(entity.visibilityUnit ?? "km")"))
        }
        if let uv = entity.uvIndex {
            rows.append(("sun.max.fill", "UV Index", uv.formatted(.number.precision(.fractionLength(0...1)))))
        }
        return rows
    }

    private func attributesInspector(for entity: HAEntitySnapshot) -> some View {
        let sortedKeys = entity.attributes.keys
            .filter { $0 != "friendly_name" && $0 != "icon" && $0 != "entity_picture" }
            .sorted()

        return HACardSurface(cornerRadius: 14, padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Attributes")
                    .font(HATypography.cardTitle)

                ForEach(sortedKeys, id: \.self) { key in
                    HStack(alignment: .top, spacing: 16) {
                        Text(key.replacingOccurrences(of: "_", with: " ").capitalized)
                            .font(HATypography.captionBold)
                            .foregroundStyle(Color.secondary)
                            .frame(width: 220, alignment: .leading)

                        Text(formatAttributeValue(entity.attributes[key]))
                            .font(HATypography.caption)
                            .foregroundStyle(Color.primary)
                            .lineLimit(2)

                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    private func formatAttributeValue(_ val: HAJSONValue?) -> String {
        guard let val else { return "—" }
        switch val {
        case .string(let s): return s
        case .number(let n): return n.formatted(.number.precision(.fractionLength(0...2)))
        case .bool(let b): return b ? "True" : "False"
        case .array(let arr): return arr.compactMap { $0.stringValue ?? $0.doubleValue.map { "\($0)" } }.joined(separator: ", ")
        case .object: return "{…}"
        case .null: return "null"
        }
    }
}

#Preview {
    MoreInfoSheetView(entityID: "weather.home", store: AppStore())
}
