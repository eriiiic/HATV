import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import MapKit
import SwiftUI
import UIKit

/// Native tvOS implementation of `custom:weather-radar-card`.
/// Renders a dark `MapKit` canvas centered on the card's coordinates or Home Assistant's configured home
/// (`store.instanceConfig?.latitude` / `longitude` or `zone.home`), overlaid with live RainViewer precipitation
/// radar tiles (`api.rainviewer.com`) and an hourly precipitation forecast bar strip.
struct WeatherRadarCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    @State private var radarTileImage: UIImage?
    @State private var radarTimestamp: Date?
    @State private var isLoadingRadar = false

    private var weatherEntityID: String? {
        if let id = card.entityID, id.hasPrefix("weather.") {
            return id
        }
        return store.entities.values.first(where: { $0.domain == .weather })?.entityID
    }

    private var centerCoordinate: CLLocationCoordinate2D {
        if let lat = card.raw["center_latitude"]?.doubleValue ?? card.raw["latitude"]?.doubleValue,
           let lon = card.raw["center_longitude"]?.doubleValue ?? card.raw["longitude"]?.doubleValue {
            return CLLocationCoordinate2D(latitude: lat, longitude: lon)
        }
        if let lat = store.instanceConfig?.latitude,
           let lon = store.instanceConfig?.longitude,
           (abs(lat) > 0.001 || abs(lon) > 0.001) {
            return CLLocationCoordinate2D(latitude: lat, longitude: lon)
        }
        if let home = store.entity(for: "zone.home"),
           let lat = home.attributes["latitude"]?.doubleValue,
           let lon = home.attributes["longitude"]?.doubleValue {
            return CLLocationCoordinate2D(latitude: lat, longitude: lon)
        }
        return CLLocationCoordinate2D(latitude: 42.56, longitude: 2.12)
    }

    private var zoomLevel: Int {
        let configured = card.raw["zoom_level"]?.intValue ?? card.raw["zoom"]?.intValue ?? 7
        return min(max(configured, 4), 10)
    }

    private var mapSpanDegrees: Double {
        360.0 / pow(2.0, Double(zoomLevel)) * 1.35
    }

    var body: some View {
        let coord = centerCoordinate
        let region = MKCoordinateRegion(
            center: coord,
            span: MKCoordinateSpan(latitudeDelta: mapSpanDegrees, longitudeDelta: mapSpanDegrees * 1.4)
        )
        let hourlyForecast = weatherEntityID.map { store.weatherForecast(for: $0, preferredType: "hourly") } ?? []

        HACardSurface(padding: 0) {
            VStack(spacing: 0) {
                Button {
                    if let weatherEntityID {
                        store.moreInfoPresentation = .init(entityID: weatherEntityID)
                    }
                } label: {
                    ZStack(alignment: .bottomLeading) {
                        Color(red: 0.05, green: 0.08, blue: 0.13)
                            .overlay {
                                Map(initialPosition: .region(region), interactionModes: []) {
                                    Annotation(store.instanceConfig?.locationName ?? "Home", coordinate: coord) {
                                        Circle()
                                            .fill(Color.haPrimary)
                                            .frame(width: 12, height: 12)
                                            .overlay {
                                                Circle()
                                                    .strokeBorder(Color.white, lineWidth: 2)
                                            }
                                            .shadow(radius: 4)
                                    }
                                }
                                .mapStyle(.standard(elevation: .flat, emphasis: .muted))
                            }
                            .overlay {
                                if let radarTileImage {
                                    Image(uiImage: radarTileImage)
                                        .resizable()
                                        .interpolation(.high)
                                        .scaledToFill()
                                        .opacity(0.68)
                                        .allowsHitTesting(false)
                                }
                            }
                            .clipped()

                        LinearGradient(
                            colors: [.clear, Color.black.opacity(0.84)],
                            startPoint: .center,
                            endPoint: .bottom
                        )

                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                HStack(spacing: 6) {
                                    Image(systemName: "cloud.rain.fill")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(Color.haAccent)
                                    Text(card.title ?? card.raw["card_title"]?.stringValue ?? "Weather Radar")
                                        .font(HATypography.cardTitle)
                                        .foregroundStyle(Color.white)
                                        .lineLimit(1)
                                }

                                Spacer()

                                if let radarTimestamp {
                                    Text("Radar \(radarTimestamp.formatted(.dateTime.hour().minute()))")
                                        .font(HATypography.overline.monospacedDigit())
                                        .foregroundStyle(Color.white)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 4)
                                        .background(Color.black.opacity(0.60), in: Capsule())
                                } else if isLoadingRadar {
                                    ProgressView()
                                        .scaleEffect(0.7)
                                        .tint(Color.white)
                                }
                            }

                            radarIntensityScale
                        }
                        .padding(14)
                    }
                    .frame(height: 250)
                }
                .buttonStyle(
                    HAFocusableSurfaceButtonStyle(
                        accent: .haAccent,
                        cornerRadius: HATVMetrics.cardCornerRadius,
                        fillOpacity: 0.01
                    )
                )

                if !hourlyForecast.isEmpty {
                    Divider()
                        .overlay(Color.white.opacity(0.08))

                    HStack(spacing: 8) {
                        ForEach(hourlyForecast.prefix(6)) { slot in
                            let prob = slot.precipitationProbability ?? 0
                            let mm = slot.precipitation ?? 0
                            VStack(spacing: 3) {
                                Text(slot.datetime.formatted(.dateTime.hour().minute()))
                                    .font(HATypography.overline.monospacedDigit())
                                    .foregroundStyle(Color.secondary)
                                Image(systemName: HAIconResolver.weatherSymbolName(for: slot.condition))
                                    .font(.system(size: 15, weight: .semibold))
                                    .symbolRenderingMode(.multicolor)
                                if mm > 0 {
                                    Text("\(mm.formatted(.number.precision(.fractionLength(0...1)))) mm")
                                        .font(HATypography.overline)
                                        .foregroundStyle(Color.haInfo)
                                } else {
                                    Text("\(prob)%")
                                        .font(HATypography.overline)
                                        .foregroundStyle(prob > 25 ? Color.haInfo : Color.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                }
            }
        }
        .task(id: "\(coord.latitude.formatted())#\(coord.longitude.formatted())#\(zoomLevel)") {
            if let weatherEntityID {
                await store.loadWeatherForecastIfNeeded(for: weatherEntityID, type: "hourly")
            }
            await fetchRainViewerTile(coordinate: coord, zoom: min(zoomLevel, 7))
        }
    }

    private var radarIntensityScale: some View {
        HStack(spacing: 6) {
            Text("Light")
                .font(HATypography.overline)
                .foregroundStyle(Color.white.opacity(0.75))
            LinearGradient(
                colors: [
                    Color(red: 0.20, green: 0.72, blue: 0.98),
                    Color(red: 0.16, green: 0.82, blue: 0.48),
                    Color(red: 0.98, green: 0.80, blue: 0.15),
                    Color(red: 0.95, green: 0.30, blue: 0.24),
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: 96, height: 5)
            .clipShape(Capsule())
            Text("Heavy")
                .font(HATypography.overline)
                .foregroundStyle(Color.white.opacity(0.75))
            Spacer()
        }
    }

    private func fetchRainViewerTile(coordinate: CLLocationCoordinate2D, zoom: Int) async {
        isLoadingRadar = true
        defer { isLoadingRadar = false }

        guard let mapsURL = URL(string: "https://api.rainviewer.com/public/weather-maps.json") else { return }
        var metaRequest = URLRequest(url: mapsURL)
        metaRequest.timeoutInterval = 8

        guard let (metaData, metaResp) = try? await URLSession.shared.data(for: metaRequest),
              let metaHTTP = metaResp as? HTTPURLResponse,
              (200..<300).contains(metaHTTP.statusCode),
              let json = try? JSONSerialization.jsonObject(with: metaData) as? [String: Any],
              let host = json["host"] as? String,
              let radar = json["radar"] as? [String: Any],
              let past = radar["past"] as? [[String: Any]],
              let latest = past.last,
              let path = latest["path"] as? String else {
            return
        }

        if let ts = (latest["time"] as? NSNumber)?.doubleValue {
            radarTimestamp = Date(timeIntervalSince1970: ts)
        }

        // Convert lat/lon to slippy-map XYZ tile at `zoom`
        let n = pow(2.0, Double(zoom))
        let x = Int(floor((coordinate.longitude + 180.0) / 360.0 * n))
        let latRad = coordinate.latitude * .pi / 180.0
        let y = Int(floor((1.0 - log(tan(latRad) + 1.0 / cos(latRad)) / .pi) / 2.0 * n))

        guard let tileURL = URL(string: "\(host)\(path)/512/\(zoom)/\(x)/\(y)/2/1_1.png") else { return }
        var tileReq = URLRequest(url: tileURL)
        tileReq.timeoutInterval = 8
        if let (tileData, tileResp) = try? await URLSession.shared.data(for: tileReq),
           let tileHTTP = tileResp as? HTTPURLResponse,
           (200..<300).contains(tileHTTP.statusCode),
           let img = UIImage(data: tileData) {
            radarTileImage = img
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        WeatherRadarCardView(
            card: LovelaceCardConfig(
                json: ["type": .string("custom:weather-radar-card"), "card_title": .string("Radar Pyrénées")],
                idPrefix: "radar"
            ),
            store: AppStore()
        )
        .frame(width: 560)
    }
}
