import HATVDesignSystem
import HATVLovelace
import HATVModels
import SwiftUI

/// Native tvOS renderer for `custom:sun-card`, `custom:moon-card`, and `custom:lunar-phase-card`,
/// drawing a glowing solar horizon arc with live sun position, sunrise/sunset times, elevation, and lunar phase.
struct SunMoonCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    private var isMoonMode: Bool {
        let raw = card.rawType.lowercased()
        return raw.contains("moon") || raw.contains("lunar")
    }

    private func parseISODate(_ value: String?) -> Date? {
        guard let value else { return nil }
        let isoFrac = ISO8601DateFormatter()
        isoFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = isoFrac.date(from: value) { return d }
        return ISO8601DateFormatter().date(from: value)
    }

    private func moonSymbol(for phase: String) -> String {
        switch phase.lowercased() {
        case "new_moon": return "moonphase.new.moon"
        case "waxing_crescent": return "moonphase.waxing.crescent"
        case "first_quarter": return "moonphase.first.quarter"
        case "waxing_gibbous": return "moonphase.waxing.gibbous"
        case "full_moon": return "moonphase.full.moon"
        case "waning_gibbous": return "moonphase.waning.gibbous"
        case "last_quarter": return "moonphase.last.quarter"
        case "waning_crescent": return "moonphase.waning.crescent"
        default: return "moon.stars.fill"
        }
    }

    var body: some View {
        let sunEntity = store.entity(for: card.entityID ?? "sun.sun") ?? store.entity(for: "sun.sun")
        let moonEntity = store.entity(for: card.entityID ?? "sensor.moon_phase")
            ?? store.entity(for: "sensor.moon_phase")
            ?? store.entity(for: "sensor.moon")

        if isMoonMode, let moon = moonEntity {
            let phaseText = moon.formattedState
            HACardSurface(tint: .haMediaPurple, cornerRadius: 18, padding: 18) {
                HStack(spacing: 18) {
                    Image(systemName: moonSymbol(for: moon.state))
                        .font(.system(size: 46, weight: .regular))
                        .foregroundStyle(Color.haMediaPurple)
                        .symbolRenderingMode(.hierarchical)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(card.title ?? moon.friendlyName)
                            .font(HATypography.captionBold)
                            .foregroundStyle(Color.secondary)
                        Text(phaseText)
                            .font(HATypography.sectionTitle)
                            .foregroundStyle(Color.primary)
                        if let sun = sunEntity, let elev = sun.attributes["elevation"]?.doubleValue {
                            Text("Sun elevation: \(elev.formatted(.number.precision(.fractionLength(1))))°")
                                .font(HATypography.caption)
                                .foregroundStyle(Color.secondary)
                        }
                    }
                    Spacer()
                }
            }
            .haFocusableReadingSurface(cornerRadius: 18)
        } else {
            let isAboveHorizon = sunEntity?.state.lowercased() == "above_horizon"
            let elevation = sunEntity?.attributes["elevation"]?.doubleValue ?? 0
            let nextRising = parseISODate(sunEntity?.attributes["next_rising"]?.stringValue)
            let nextSetting = parseISODate(sunEntity?.attributes["next_setting"]?.stringValue)
            let progress: Double = {
                if !isAboveHorizon { return 0.0 }
                // Approximate solar arc progress from elevation (-10..65 deg)
                return min(0.95, max(0.08, (elevation + 5.0) / 70.0))
            }()
            let accent: Color = isAboveHorizon ? .haActiveAmber : .haMediaPurple

            HACardSurface(tint: accent, cornerRadius: 18, padding: 18) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Label(card.title ?? "Sun & Daylight", systemImage: isAboveHorizon ? "sun.max.fill" : "moon.stars.fill")
                            .font(HATypography.cardTitle)
                        Spacer()
                        HATVStatusPill(
                            title: "\(elevation.formatted(.number.precision(.fractionLength(1))))°",
                            symbolName: isAboveHorizon ? "sun.horizon.fill" : "moon.fill",
                            tint: accent
                        )
                    }

                    // Golden-hour horizon arc
                    Canvas { context, size in
                        let w = size.width
                        let h = size.height
                        let horizonY = h * 0.78

                        // Horizon line
                        var horizon = Path()
                        horizon.move(to: CGPoint(x: 12, y: horizonY))
                        horizon.addLine(to: CGPoint(x: w - 12, y: horizonY))
                        context.stroke(horizon, with: .color(Color.white.opacity(0.18)), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

                        // Solar arc
                        var arc = Path()
                        arc.move(to: CGPoint(x: 24, y: horizonY))
                        arc.addQuadCurve(to: CGPoint(x: w - 24, y: horizonY), control: CGPoint(x: w / 2, y: -h * 0.12))
                        context.stroke(arc, with: .color(accent.opacity(0.55)), style: StrokeStyle(lineWidth: 3, lineCap: .round))

                        // Current sun dot on quadratic Bezier
                        let t = CGFloat(progress)
                        let p0 = CGPoint(x: 24, y: horizonY)
                        let p1 = CGPoint(x: w / 2, y: -h * 0.12)
                        let p2 = CGPoint(x: w - 24, y: horizonY)
                        let bx = (1 - t) * (1 - t) * p0.x + 2 * (1 - t) * t * p1.x + t * t * p2.x
                        let by = (1 - t) * (1 - t) * p0.y + 2 * (1 - t) * t * p1.y + t * t * p2.y
                        context.fill(Path(ellipseIn: CGRect(x: bx - 10, y: by - 10, width: 20, height: 20)), with: .color(accent.opacity(0.30)))
                        context.fill(Path(ellipseIn: CGRect(x: bx - 6, y: by - 6, width: 12, height: 12)), with: .color(accent))
                    }
                    .frame(height: 82)

                    HStack {
                        if let nextRising {
                            Label(nextRising.formatted(.dateTime.hour().minute()), systemImage: "sunrise.fill")
                                .font(HATypography.captionBold.monospacedDigit())
                                .foregroundStyle(Color.haActiveAmber)
                        }
                        Spacer()
                        Text(isAboveHorizon ? "Above Horizon" : "Below Horizon")
                            .font(HATypography.caption)
                            .foregroundStyle(Color.secondary)
                        Spacer()
                        if let nextSetting {
                            Label(nextSetting.formatted(.dateTime.hour().minute()), systemImage: "sunset.fill")
                                .font(HATypography.captionBold.monospacedDigit())
                                .foregroundStyle(Color.haClimateHeat)
                        }
                    }
                }
            }
            .haFocusableReadingSurface(cornerRadius: 18)
        }
    }
}
