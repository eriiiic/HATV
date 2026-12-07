import HATVDesignSystem
import HATVIconic
import HATVModels
import SwiftUI

/// Cinema-grade Apple TV Living-Room OLED Ambient / Wall-Display Mode.
/// Accessible directly from the main Apple TV menu (`Ambient` tab) AND as a zero-chrome full-bleed overlay.
/// Features OLED pixel-shift burn-in protection, Pure Black vs Wallpaper toggle, giant ultra-light clock,
/// live outdoor weather + 5-day mini forecast, indoor temperature, live active timers, Now Playing media,
/// people home avatars, and optional live camera preview.
struct AmbientDisplayView: View {
    @Environment(\.haTheme) private var theme
    @Bindable var store: AppStore
    var isEmbeddedInTab: Bool = false

    @FocusState private var isPrimaryActionFocused: Bool
    @FocusState private var isHiddenWakeFocused: Bool
    @State private var showControls: Bool = true
    @State private var hudActivityRevision: Int = 0

    private var primaryWeather: HAEntitySnapshot? {
        store.entities.values
            .filter { $0.domain == .weather && !$0.isUnavailable }
            .sorted { $0.friendlyName.localizedCaseInsensitiveCompare($1.friendlyName) == .orderedAscending }
            .first
    }

    private var indoorTemperatureLabel: String? {
        if let climate = store.entities.values.first(where: { $0.domain == .climate && $0.currentTemperature != nil }),
           let temp = climate.currentTemperature {
            return "\(temp.formatted(.number.precision(.fractionLength(0...1))))° Indoor"
        }
        if let sensor = store.entities.values.first(where: {
            $0.domain == .sensor && $0.deviceClass == "temperature" && !$0.isUnavailable && $0.numericState != nil
        }), let temp = sensor.numericState {
            let unit = sensor.unitOfMeasurement ?? "°"
            return "\(temp.formatted(.number.precision(.fractionLength(0...1))))\(unit) Indoor"
        }
        return nil
    }

    private var activeMediaPlayer: HAEntitySnapshot? {
        store.entities.values.first { $0.domain == .mediaPlayer && $0.state.lowercased() == "playing" }
    }

    private var activeTimers: [HAEntitySnapshot] {
        store.entities.values
            .filter { $0.domain == .timer && $0.state.lowercased() == "active" }
            .sorted { $0.friendlyName.localizedCaseInsensitiveCompare($1.friendlyName) == .orderedAscending }
    }

    private var homePersons: [HAEntitySnapshot] {
        store.entities.values
            .filter { $0.domain == .person && $0.state.lowercased() == "home" }
            .sorted { $0.friendlyName.localizedCaseInsensitiveCompare($1.friendlyName) == .orderedAscending }
    }

    private var activeAlerts: [HAEntitySnapshot] {
        store.entities.values
            .filter { snap in
                if snap.domain == .binarySensor, snap.isActive {
                    let dc = snap.deviceClass?.lowercased() ?? ""
                    return ["smoke", "gas", "moisture", "problem", "safety", "door", "garage_door", "window"].contains(dc)
                }
                return false
            }
            .prefix(4)
            .map { $0 }
    }

    private var featuredCamera: HAEntitySnapshot? {
        store.favoriteCameras.first ?? store.visibleCameras.first
    }

    var body: some View {
        let oledPureBlack = store.ambientPureBlack
        ZStack {
            if oledPureBlack {
                Color.black
                    .ignoresSafeArea()
            } else {
                HATVAppBackgroundView(store: store)

                // Cinema readability vignette
                LinearGradient(
                    colors: [
                        Color.black.opacity(0.42),
                        Color.black.opacity(0.14),
                        Color.black.opacity(0.68),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
            }

            VStack(alignment: .leading, spacing: 26) {
                // Top Bar: Home Location + OLED Pixel-Shift Badge + Live Status Pills + People Home
                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(store.instanceConfig?.locationName ?? "Home Assistant")
                            .font(HATypography.sectionTitle)
                            .foregroundStyle(Color.white.opacity(0.94))
                    }

                    Spacer()

                    if store.ambientShowStatusPills {
                        HStack(spacing: 10) {
                            if let indoor = indoorTemperatureLabel {
                                HATVStatusPill(title: indoor, symbolName: "thermometer.medium", tint: .haPrimary)
                            }
                            HATVStatusPill(
                                title: "\(store.lightsOnCount) Light\(store.lightsOnCount == 1 ? "" : "s")",
                                symbolName: "lightbulb.fill",
                                tint: store.lightsOnCount > 0 ? .haActiveAmber : .secondary
                            )
                            if store.activeClimateCount > 0 {
                                HATVStatusPill(
                                    title: "\(store.activeClimateCount) Climate",
                                    symbolName: "flame.fill",
                                    tint: .haClimateHeat
                                )
                            }
                            if !activeAlerts.isEmpty {
                                HATVStatusPill(
                                    title: "\(activeAlerts.count) Alert\(activeAlerts.count == 1 ? "" : "s")",
                                    symbolName: "exclamationmark.triangle.fill",
                                    tint: .haError
                                )
                            }
                        }
                    }

                    if store.ambientShowPeople, !homePersons.isEmpty {
                        HStack(spacing: 8) {
                            ForEach(homePersons.prefix(5)) { person in
                                HAAuthenticatedImageView(source: person.entityPicturePath, store: store) {
                                    Circle()
                                        .fill(Color.white.opacity(0.16))
                                        .overlay {
                                            Text(String(person.friendlyName.prefix(1)).uppercased())
                                                .font(HATypography.captionBold)
                                                .foregroundStyle(Color.white)
                                        }
                                }
                                .frame(width: 42, height: 42)
                                .clipShape(Circle())
                                .overlay {
                                    Circle().strokeBorder(Color.haSuccess, lineWidth: 2)
                                }
                            }
                        }
                    }
                }
                .padding(.top, isEmbeddedInTab ? 18 : 0)

                Spacer()

                // Center Hero: Giant OLED Pixel-Shifted Clock + Weather + 5-Day Forecast + Optional Camera
                HStack(alignment: .bottom, spacing: 40) {
                    VStack(alignment: .leading, spacing: 14) {
                        TimelineView(.everyMinute) { context in
                            let minuteBucket = Int(context.date.timeIntervalSince1970 / 120) % 8
                            let offsets: [CGSize] = [
                                .zero,
                                CGSize(width: 6, height: -4),
                                CGSize(width: 8, height: 3),
                                CGSize(width: 3, height: 7),
                                CGSize(width: -5, height: 6),
                                CGSize(width: -8, height: 2),
                                CGSize(width: -6, height: -5),
                                CGSize(width: 0, height: -7),
                            ]
                            let shift = offsets[minuteBucket]
                            VStack(alignment: .leading, spacing: 4) {
                                Text(context.date, format: .dateTime.hour().minute())
                                    .font(.system(size: 148, weight: .light, design: .rounded).monospacedDigit())
                                    .foregroundStyle(Color.white.opacity(oledPureBlack ? 0.88 : 0.96))
                                    .shadow(color: .black.opacity(0.38), radius: 20, y: 6)

                                if store.ambientShowDate {
                                    Text(context.date, format: .dateTime.weekday(.wide).day().month(.wide))
                                        .font(.system(size: 32, weight: .medium))
                                        .foregroundStyle(Color.white.opacity(0.78))
                                }
                            }
                            .offset(shift)
                            .animation(.easeInOut(duration: 2.0), value: minuteBucket)
                        }

                        // Live Active Countdown Timers Strip
                        if store.ambientShowTimers, !activeTimers.isEmpty {
                            TimelineView(.periodic(from: .now, by: 1)) { context in
                                HStack(spacing: 10) {
                                    ForEach(activeTimers.prefix(3)) { timer in
                                        let rem = timer.timerFormattedRemaining(at: context.date) ?? timer.formattedState
                                        HATVStatusPill(
                                            title: "\(timer.friendlyName) · \(rem)",
                                            symbolName: "timer",
                                            tint: .haActiveAmber
                                        )
                                    }
                                }
                            }
                        }

                        // Weather + 5-Day Mini Forecast
                        if store.ambientShowWeather, let weather = primaryWeather {
                            let dailySlots = store.weatherForecast(for: weather.entityID, preferredType: "daily")
                            let todaySlot = dailySlots.first

                            VStack(alignment: .leading, spacing: 14) {
                                HStack(spacing: 18) {
                                    Image(systemName: HAIconResolver.weatherSymbolName(for: weather.state))
                                        .font(.system(size: 48, weight: .semibold))
                                        .symbolRenderingMode(.multicolor)

                                    if let temp = weather.weatherTemperature {
                                        Text("\(temp.formatted(.number.precision(.fractionLength(0...1))))\(weather.temperatureUnit)")
                                            .font(.system(size: 50, weight: .semibold, design: .rounded).monospacedDigit())
                                            .foregroundStyle(Color.white)
                                    }

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(weather.secondaryStatus ?? HAEntitySnapshot.humanizedWeatherCondition(weather.state))
                                            .font(HATypography.cardTitle)
                                            .foregroundStyle(Color.white.opacity(0.92))
                                        HStack(spacing: 12) {
                                            if let hi = todaySlot?.temperature {
                                                Text("H: \(Int(hi.rounded()))°")
                                                    .font(HATypography.captionBold)
                                                    .foregroundStyle(Color.haActiveAmber)
                                            }
                                            if let lo = todaySlot?.lowTemperature {
                                                Text("L: \(Int(lo.rounded()))°")
                                                    .font(HATypography.captionBold)
                                                    .foregroundStyle(Color.haInfo)
                                            }
                                            if let hum = weather.humidity {
                                                Text("Humidity \(hum)%")
                                                    .font(HATypography.caption)
                                                    .foregroundStyle(Color.white.opacity(0.68))
                                            }
                                        }
                                    }
                                }

                                if dailySlots.count > 1 {
                                    HStack(spacing: 10) {
                                        ForEach(dailySlots.prefix(5)) { slot in
                                            VStack(spacing: 4) {
                                                Text(slot.datetime.formatted(.dateTime.weekday(.abbreviated)))
                                                    .font(HATypography.overline)
                                                    .foregroundStyle(Color.white.opacity(0.65))
                                                Image(systemName: HAIconResolver.weatherSymbolName(for: slot.condition ?? weather.state))
                                                    .font(.system(size: 18, weight: .semibold))
                                                    .symbolRenderingMode(.multicolor)
                                                if let t = slot.temperature {
                                                    Text("\(Int(t.rounded()))°")
                                                        .font(HATypography.captionBold.monospacedDigit())
                                                        .foregroundStyle(Color.white.opacity(0.92))
                                                }
                                            }
                                            .frame(width: 78)
                                            .padding(.vertical, 8)
                                            .background(Color.white.opacity(oledPureBlack ? 0.05 : 0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                        }
                                    }
                                }
                            }
                            .padding(.top, 4)
                            .task(id: weather.entityID) {
                                await store.loadWeatherForecastIfNeeded(for: weather.entityID, type: "daily")
                            }
                        }

                        // Now Playing Media Pill with Album Art
                        if store.ambientShowNowPlaying, let media = activeMediaPlayer {
                            Button {
                                Task { await store.callService(domain: "media_player", service: "media_play_pause", entityIDs: [media.entityID]) }
                            } label: {
                                HStack(spacing: 12) {
                                    if let pic = media.entityPicturePath, !pic.isEmpty {
                                        HAAuthenticatedImageView(source: pic, store: store) {
                                            Image(systemName: "music.note")
                                                .foregroundStyle(Color.haPrimary)
                                        }
                                        .frame(width: 36, height: 36)
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    } else {
                                        Image(systemName: "music.note")
                                            .font(.system(size: 18, weight: .semibold))
                                            .foregroundStyle(Color.haPrimary)
                                    }
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(media.mediaTitle ?? media.friendlyName)
                                            .font(HATypography.captionBold)
                                            .foregroundStyle(Color.white)
                                            .lineLimit(1)
                                        if let artist = media.mediaArtist ?? media.appName, !artist.isEmpty {
                                            Text(artist)
                                                .font(HATypography.overline)
                                                .foregroundStyle(Color.white.opacity(0.70))
                                                .lineLimit(1)
                                        }
                                    }
                                    Image(systemName: "pause.fill")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(Color.haPrimary)
                                        .padding(.leading, 4)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                            }
                            .buttonStyle(HAFocusableSurfaceButtonStyle(accent: .haPrimary, cornerRadius: 16, fillOpacity: 0.08))
                        }
                    }

                    Spacer()

                    if store.ambientShowCameras, let cam = featuredCamera {
                        Button {
                            store.presentCamera(
                                entityID: cam.entityID,
                                within: store.visibleCameras.map(\.entityID)
                            )
                        } label: {
                            VStack(alignment: .leading, spacing: 0) {
                                LiveCameraSnapshotView(
                                    entityID: cam.entityID,
                                    store: store,
                                    refreshInterval: store.cameraSnapshotInterval
                                )
                                .frame(width: 460, height: 258)
                                .overlay(alignment: .bottomLeading) {
                                    HStack {
                                        Circle().fill(Color.haSuccess).frame(width: 8, height: 8)
                                        Text(cam.friendlyName)
                                            .font(HATypography.captionBold)
                                            .foregroundStyle(Color.white)
                                            .lineLimit(1)
                                        Spacer()
                                        Text("Tap for Live")
                                            .font(HATypography.overline)
                                            .foregroundStyle(Color.white.opacity(0.75))
                                    }
                                    .padding(12)
                                    .background(
                                        LinearGradient(
                                            colors: [.clear, Color.black.opacity(0.84)],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                    )
                                }
                                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            }
                        }
                        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: .haPrimary, cornerRadius: 18, fillOpacity: 0.01))
                    }
                }

                // Bottom Controls Bar — Native Liquid Glass Dock (auto-hides in Full-Screen OLED mode)
                if isEmbeddedInTab || showControls {
                    HStack(spacing: 14) {
                        GlassEffectContainer(spacing: 12) {
                            HStack(spacing: 12) {
                                if isEmbeddedInTab {
                                    Button {
                                        store.activeOverlay = .ambientDisplay
                                    } label: {
                                        Label("Full Screen", systemImage: "arrow.up.left.and.arrow.down.right")
                                    }
                                    .buttonStyle(HATVPrimaryGlassButtonStyle(tint: theme.primaryAccent, minHeight: 60))
                                    .focused($isPrimaryActionFocused)
                                } else {
                                    Button {
                                        store.activeOverlay = nil
                                    } label: {
                                        Label("Exit Ambient", systemImage: "rectangle.3.group.fill")
                                    }
                                    .buttonStyle(HATVPrimaryGlassButtonStyle(tint: theme.primaryAccent, minHeight: 60))
                                    .focused($isPrimaryActionFocused)
                                }

                                Button {
                                    hudActivityRevision += 1
                                    withAnimation(.easeInOut(duration: 0.3)) {
                                        store.setAmbientPureBlack(!oledPureBlack)
                                    }
                                } label: {
                                    Label(oledPureBlack ? "OLED Black" : "Wallpaper", systemImage: oledPureBlack ? "moon.fill" : "photo.fill")
                                }
                                .buttonStyle(HATVGlassControlButtonStyle(isSelected: oledPureBlack, tint: .haPrimary, minHeight: 60))

                                if !store.visibleCameras.isEmpty {
                                    Button {
                                        store.presentMosaic(cameraList: store.visibleCameras.map(\.entityID))
                                    } label: {
                                        Label("Mosaic", systemImage: "square.grid.2x2.fill")
                                    }
                                    .buttonStyle(HATVGlassControlButtonStyle(minHeight: 60))
                                }

                                if isEmbeddedInTab {
                                    Button {
                                        store.selectedTab = .settings
                                    } label: {
                                        Label("Customize", systemImage: "slider.horizontal.3")
                                    }
                                    .buttonStyle(HATVGlassControlButtonStyle(minHeight: 60))
                                }
                            }
                        }

                        Spacer()

                        if !isEmbeddedInTab {
                            Text("Press Menu to exit")
                                .font(HATypography.caption)
                                .foregroundStyle(Color.white.opacity(0.55))
                        }
                    }
                    .focusSection()
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                } else {
                    Button {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            showControls = true
                            hudActivityRevision += 1
                        }
                        isPrimaryActionFocused = true
                    } label: {
                        Color.clear
                            .frame(width: 120, height: 48)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(HATVInvisibleResponderButtonStyle())
                    .focused($isHiddenWakeFocused)
                    .onMoveCommand { _ in
                        withAnimation(.easeInOut(duration: 0.25)) {
                            showControls = true
                            hudActivityRevision += 1
                        }
                        isPrimaryActionFocused = true
                    }
                }
            }
            .padding(.horizontal, 72)
            .padding(.vertical, 48)
        }
        .task {
            if !isEmbeddedInTab {
                isPrimaryActionFocused = true
            }
        }
        .task(id: "\(isEmbeddedInTab)-\(showControls)-\(hudActivityRevision)") {
            guard !isEmbeddedInTab, showControls else { return }
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.4)) {
                showControls = false
            }
            isHiddenWakeFocused = true
        }
        .modifier(AmbientExitModifier(isEnabled: !isEmbeddedInTab) {
            store.activeOverlay = nil
        })
    }
}

private struct AmbientExitModifier: ViewModifier {
    let isEnabled: Bool
    let onExit: () -> Void

    func body(content: Content) -> some View {
        if isEnabled {
            content.onExitCommand(perform: onExit)
        } else {
            content
        }
    }
}

#Preview {
    AmbientDisplayView(store: AppStore())
}
