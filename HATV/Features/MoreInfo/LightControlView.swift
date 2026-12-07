import HATVDesignSystem
import HATVModels
import SwiftUI

/// Home Assistant Light More-Info panel featuring the signature vertical brightness pill bar
/// (`ha-state-control-light-brightness`) alongside power, brightness presets, Kelvin warmth, and RGB swatches.
struct LightControlView: View {
    let entity: HAEntitySnapshot
    @Bindable var store: AppStore

    private let brightnessPresets = [1, 25, 50, 75, 100]
    private let kelvinPresets: [(label: String, kelvin: Int)] = [
        ("2200K", 2200),
        ("2700K", 2700),
        ("4000K", 4000),
        ("5500K", 5500),
    ]
    private let colorPresets: [(name: String, rgb: [Int], color: Color)] = [
        ("Warm", [255, 214, 170], Color(red: 1.0, green: 0.84, blue: 0.67)),
        ("Amber", [255, 160, 40], .orange),
        ("Red", [255, 82, 82], .red),
        ("Pink", [236, 64, 122], .pink),
        ("Purple", [156, 39, 176], .purple),
        ("Cyan", [24, 188, 242], .haAccent),
        ("Green", [67, 160, 71], .haSuccess),
    ]

    var body: some View {
        let accent = HAEntityColor.accent(for: entity)
        let brightness = Double(entity.brightnessPercent ?? (entity.isActive ? 100 : 0))
        let clampedKelvins = resolvedKelvinPresets
        let effects = entity.attributes["effect_list"]?.arrayValue?.compactMap(\.stringValue) ?? []
        let activeEffect = entity.attributes["effect"]?.stringValue

        HACardSurface(cornerRadius: 14, padding: 20) {
            HStack(alignment: .center, spacing: 28) {
                // HA Vertical Brightness Pill (`ha-state-control-light-brightness`)
                GeometryReader { geo in
                    let fillHeight = geo.size.height * CGFloat(min(max(brightness / 100.0, 0), 1))
                    ZStack(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .fill(Color.white.opacity(0.08))

                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .fill(entity.isActive ? accent : Color.white.opacity(0.14))
                            .frame(height: fillHeight)

                        VStack {
                            Image(systemName: entity.isActive ? "lightbulb.fill" : "lightbulb")
                                .font(.system(size: 24, weight: .semibold))
                                .foregroundStyle(entity.isActive ? Color.white : Color.secondary)
                                .padding(.top, 18)
                            Spacer()
                            Text(entity.isActive ? "\(Int(brightness))%" : "Off")
                                .font(HATypography.captionBold)
                                .foregroundStyle(Color.white)
                                .padding(.bottom, 16)
                        }
                    }
                }
                .frame(width: 96, height: 210)

                // Interactive Controls Column
                VStack(alignment: .leading, spacing: 16) {
                    GlassEffectContainer(spacing: 12) {
                        HStack(spacing: 12) {
                            Button {
                                Task {
                                    await store.callService(
                                        domain: "light",
                                        service: entity.isActive ? "turn_off" : "turn_on",
                                        entityIDs: [entity.entityID]
                                    )
                                }
                            } label: {
                                Label(entity.isActive ? "Turn Off" : "Turn On", systemImage: "power")
                            }
                            .buttonStyle(HATVPrimaryGlassButtonStyle(tint: entity.isActive ? accent : .secondary, minHeight: 64))

                            if entity.supportsBrightness {
                                Button {
                                    setBrightness(max(1, Int(brightness) - 10))
                                } label: {
                                    Image(systemName: "sun.min")
                                }
                                .buttonStyle(HATVGlassIconButtonStyle(size: 64))
                                .accessibilityLabel("Decrease Brightness 10%")

                                Button {
                                    setBrightness(min(100, Int(brightness) + 10))
                                } label: {
                                    Image(systemName: "sun.max.fill")
                                }
                                .buttonStyle(HATVGlassIconButtonStyle(size: 64))
                                .accessibilityLabel("Increase Brightness 10%")
                            }
                        }
                    }

                    if entity.supportsBrightness {
                        GlassEffectContainer(spacing: 10) {
                            HStack(spacing: 10) {
                                ForEach(brightnessPresets, id: \.self) { level in
                                    Button("\(level)%") {
                                        setBrightness(level)
                                    }
                                    .buttonStyle(HATVGlassControlButtonStyle(isSelected: entity.brightnessPercent == level, tint: accent, minHeight: 54))
                                }
                            }
                        }
                    }

                    if entity.supportsColorTemp, !clampedKelvins.isEmpty {
                        HStack(spacing: 10) {
                            Text("Warmth")
                                .font(HATypography.callout)
                                .foregroundStyle(Color.secondary)
                            GlassEffectContainer(spacing: 10) {
                                HStack(spacing: 10) {
                                    ForEach(clampedKelvins, id: \.kelvin) { preset in
                                        let isCurrent = entity.colorTempKelvin.map { abs($0 - preset.kelvin) <= 120 } ?? false
                                        Button(preset.label) {
                                            Task {
                                                await store.callService(
                                                    domain: "light",
                                                    service: "turn_on",
                                                    entityIDs: [entity.entityID],
                                                    data: ["color_temp_kelvin": .number(Double(preset.kelvin))]
                                                )
                                            }
                                        }
                                        .buttonStyle(HATVGlassControlButtonStyle(isSelected: isCurrent, tint: .haActiveAmber, minHeight: 52))
                                    }
                                }
                            }
                        }
                    }

                    if entity.supportsRGBColor {
                        ScrollView(.horizontal, showsIndicators: false) {
                            GlassEffectContainer(spacing: 10) {
                                HStack(spacing: 10) {
                                    ForEach(colorPresets, id: \.name) { swatch in
                                        Button {
                                            Task {
                                                await store.callService(
                                                    domain: "light",
                                                    service: "turn_on",
                                                    entityIDs: [entity.entityID],
                                                    data: ["rgb_color": .array(swatch.rgb.map { .number(Double($0)) })]
                                                )
                                            }
                                        } label: {
                                            Circle()
                                                .fill(swatch.color)
                                                .frame(width: 28, height: 28)
                                        }
                                        .buttonStyle(HATVGlassIconButtonStyle(tint: swatch.color, size: 54))
                                        .accessibilityLabel(swatch.name)
                                    }
                                }
                            }
                        }
                    }

                    if !effects.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            GlassEffectContainer(spacing: 10) {
                                HStack(spacing: 10) {
                                    ForEach(effects, id: \.self) { effect in
                                        Button(effect.replacingOccurrences(of: "_", with: " ").capitalized) {
                                            Task {
                                                await store.callService(
                                                    domain: "light",
                                                    service: "turn_on",
                                                    entityIDs: [entity.entityID],
                                                    data: ["effect": .string(effect)]
                                                )
                                            }
                                        }
                                        .buttonStyle(HATVGlassControlButtonStyle(isSelected: activeEffect == effect, tint: .haPrimary, minHeight: 52))
                                    }
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .focusSection()
    }

    private var resolvedKelvinPresets: [(label: String, kelvin: Int)] {
        let minK = max(1500, entity.minColorTempKelvin)
        let maxK = max(minK, entity.maxColorTempKelvin)
        var seen: Set<Int> = []
        var list: [(String, Int)] = []
        for candidate in kelvinPresets {
            let clamped = min(max(candidate.kelvin, minK), maxK)
            // Round to nearest 50K for clean display
            let rounded = Int((Double(clamped) / 50.0).rounded() * 50.0)
            if seen.insert(rounded).inserted {
                list.append(("\(rounded)K", rounded))
            }
        }
        return list
    }

    private func setBrightness(_ pct: Int) {
        Task {
            await store.callService(
                domain: "light",
                service: "turn_on",
                entityIDs: [entity.entityID],
                data: ["brightness_pct": .number(Double(pct))]
            )
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        LightControlView(
            entity: HAEntitySnapshot(
                entityID: "light.living",
                state: "on",
                attributes: [
                    "brightness": .number(180),
                    "supported_color_modes": .array([.string("color_temp"), .string("rgb")]),
                ]
            ),
            store: AppStore()
        )
        .padding(32)
    }
}
