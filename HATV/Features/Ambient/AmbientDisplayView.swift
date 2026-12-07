import HATVDesignSystem
import HATVIconic
import HATVModels
import SwiftUI

/// Full-bleed Apple TV Living-Room Ambient / Wall-Display Mode ("Kiosk Screensaver").
/// Displays a giant clock & date, live outdoor weather, people home avatars, active home alerts,
/// Now Playing media, optional favorite camera preview, and instant Siri Remote return.
struct AmbientDisplayView: View {
    @Environment(\.haTheme) private var theme
    @Bindable var store: AppStore
    @FocusState private var isReturnFocused: Bool

    private var primaryWeather: HAEntitySnapshot? {
        store.entities.values
            .filter { $0.domain == .weather && !$0.isUnavailable }
            .sorted { $0.friendlyName.localizedCaseInsensitiveCompare($1.friendlyName) == .orderedAscending }
            .first
    }

    private var activeMediaPlayer: HAEntitySnapshot? {
        store.entities.values.first { $0.domain == .mediaPlayer && $0.state.lowercased() == "playing" }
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
        ZStack {
            HATVAppBackgroundView(store: store)

            // Cinema readability vignette
            LinearGradient(
                colors: [
                    Color.black.opacity(0.45),
                    Color.black.opacity(0.15),
                    Color.black.opacity(0.62),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 28) {
                // Top Row: Location + Home Status Pills + People Home
                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(store.instanceConfig?.locationName ?? "Home Assistant")
                            .font(HATypography.sectionTitle)
                            .foregroundStyle(Color.white.opacity(0.92))
                        Text("Ambient Display")
                            .font(HATypography.caption)
                            .foregroundStyle(Color.white.opacity(0.60))
                    }

                    Spacer()

                    HStack(spacing: 10) {
                        HATVStatusPill(
                            title: "\(store.lightsOnCount) Lights",
                            symbolName: "lightbulb.fill",
                            tint: store.lightsOnCount > 0 ? .haActiveAmber : .secondary
                        )
                        if store.activeClimateCount > 0 {
                            HATVStatusPill(
                                title: "\(store.activeClimateCount) Heating",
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

                    if !homePersons.isEmpty {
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
                                .frame(width: 44, height: 44)
                                .clipShape(Circle())
                                .overlay {
                                    Circle().strokeBorder(Color.haSuccess, lineWidth: 2)
                                }
                            }
                        }
                    }
                }

                Spacer()

                // Center Hero: Giant Clock + Outdoor Weather + Optional Live Camera Preview
                HStack(alignment: .bottom, spacing: 36) {
                    VStack(alignment: .leading, spacing: 10) {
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
                            VStack(alignment: .leading, spacing: 6) {
                                Text(context.date, format: .dateTime.hour().minute())
                                    .font(.system(size: 132, weight: .bold, design: .rounded).monospacedDigit())
                                    .foregroundStyle(Color.white.opacity(0.92))
                                    .shadow(color: .black.opacity(0.35), radius: 16, y: 4)

                                Text(context.date, format: .dateTime.weekday(.wide).day().month(.wide))
                                    .font(.system(size: 34, weight: .medium))
                                    .foregroundStyle(Color.white.opacity(0.82))
                            }
                            .offset(shift)
                            .animation(.easeInOut(duration: 2.0), value: minuteBucket)
                        }

                        if let weather = primaryWeather {
                            let todaySlot = store.weatherForecast(for: weather.entityID, preferredType: "daily").first
                            HStack(spacing: 16) {
                                Image(systemName: HAIconResolver.weatherSymbolName(for: weather.state))
                                    .font(.system(size: 46, weight: .semibold))
                                    .symbolRenderingMode(.multicolor)

                                if let temp = weather.weatherTemperature {
                                    Text("\(temp.formatted(.number.precision(.fractionLength(0...1))))\(weather.temperatureUnit)")
                                        .font(.system(size: 48, weight: .bold, design: .rounded))
                                        .foregroundStyle(Color.white)
                                }

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(weather.secondaryStatus ?? HAEntitySnapshot.humanizedWeatherCondition(weather.state))
                                        .font(HATypography.cardTitle)
                                        .foregroundStyle(Color.white.opacity(0.92))
                                    HStack(spacing: 10) {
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
                                                .foregroundStyle(Color.white.opacity(0.70))
                                        }
                                    }
                                }
                            }
                            .padding(.top, 8)
                            .task(id: weather.entityID) {
                                await store.loadWeatherForecastIfNeeded(for: weather.entityID, type: "daily")
                            }
                        }

                        if let media = activeMediaPlayer {
                            HStack(spacing: 12) {
                                Image(systemName: "music.note")
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundStyle(Color.haMediaPurple)
                                Text(media.mediaTitle ?? media.friendlyName)
                                    .font(HATypography.bodyMedium)
                                    .foregroundStyle(Color.white)
                                    .lineLimit(1)
                                if let artist = media.mediaArtist, !artist.isEmpty {
                                    Text("· \(artist)")
                                        .font(HATypography.body)
                                        .foregroundStyle(Color.white.opacity(0.72))
                                        .lineLimit(1)
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(Color.black.opacity(0.45), in: Capsule())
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
                                .frame(width: 440, height: 248)
                                .overlay(alignment: .bottomLeading) {
                                    HStack {
                                        Circle().fill(Color.haSuccess).frame(width: 8, height: 8)
                                        Text(cam.friendlyName)
                                            .font(HATypography.captionBold)
                                            .foregroundStyle(Color.white)
                                            .lineLimit(1)
                                        Spacer()
                                    }
                                    .padding(12)
                                    .background(
                                        LinearGradient(
                                            colors: [.clear, Color.black.opacity(0.80)],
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

                // Bottom Action Bar
                HStack(spacing: 12) {
                    Button {
                        store.activeOverlay = nil
                    } label: {
                        Label("Return to Dashboard", systemImage: "rectangle.3.group.fill")
                    }
                    .buttonStyle(HAPillButtonStyle(isSelected: true, tint: theme.primaryAccent))
                    .focused($isReturnFocused)

                    if !store.visibleCameras.isEmpty {
                        Button {
                            store.presentMosaic(cameraList: store.visibleCameras.map(\.entityID))
                        } label: {
                            Label("Cameras Mosaic", systemImage: "square.grid.2x2.fill")
                        }
                        .buttonStyle(HAPillButtonStyle())
                    }

                    Spacer()

                    Text("Press Menu to exit Ambient Mode")
                        .font(HATypography.caption)
                        .foregroundStyle(Color.white.opacity(0.55))
                }
                .focusSection()
            }
            .padding(.horizontal, 72)
            .padding(.vertical, 52)
        }
        .task {
            isReturnFocused = true
        }
        .onExitCommand {
            store.activeOverlay = nil
        }
    }
}

#Preview {
    AmbientDisplayView(store: AppStore())
}
