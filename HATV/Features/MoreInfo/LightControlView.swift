import HATVDesignSystem
import HATVModels
import SwiftUI

/// Rich tvOS Light control panel: Power toggle, brightness presets, color temperature, and RGB color swatches.
struct LightControlView: View {
    let entity: HAEntitySnapshot
    @Bindable var store: AppStore

    private let brightnessPresets = [10, 25, 50, 75, 100]
    private let kelvinPresets: [(label: String, kelvin: Int)] = [
        ("Candle", 2200),
        ("Warm", 2700),
        ("Neutral", 4000),
        ("Daylight", 5500),
    ]
    private let colorPresets: [(name: String, rgb: [Int], color: Color)] = [
        ("Warm White", [255, 214, 170], Color(red: 1.0, green: 0.84, blue: 0.67)),
        ("Amber", [255, 160, 40], .orange),
        ("Coral", [255, 92, 92], .red),
        ("Magenta", [220, 70, 210], .pink),
        ("Violet", [130, 80, 255], .purple),
        ("Sky", [24, 188, 242], .haAccent),
        ("Mint", [60, 220, 140], .green),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            HATVGlassPanel(tint: entity.isActive ? .haActiveAmber : nil) {
                HStack(spacing: 20) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Power")
                            .font(.headline)
                        Text(entity.isActive ? "Currently On" : "Currently Off")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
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
                    .buttonStyle(.glassProminent)
                    .tint(entity.isActive ? .haActiveAmber : .haPrimary)
                }
            }
            .focusSection()

            if entity.supportsBrightness {
                HATVGlassPanel {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack {
                            Text("Brightness")
                                .font(.headline)
                            Spacer()
                            if let pct = entity.brightnessPercent {
                                Text("\(pct)%")
                                    .font(.headline.monospacedDigit())
                                    .foregroundStyle(.haActiveAmber)
                            }
                        }

                        HStack(spacing: 16) {
                            ForEach(brightnessPresets, id: \.self) { level in
                                Button("\(level)%") {
                                    Task {
                                        await store.callService(
                                            domain: "light",
                                            service: "turn_on",
                                            entityIDs: [entity.entityID],
                                            data: ["brightness_pct": .number(Double(level))]
                                        )
                                    }
                                }
                                .buttonStyle(.glass)
                                .tint(entity.brightnessPercent == level ? .haActiveAmber : .clear)
                            }
                        }
                    }
                }
                .focusSection()
            }

            if entity.supportsColorTemp {
                HATVGlassPanel {
                    VStack(alignment: .leading, spacing: 18) {
                        Text("Color Temperature")
                            .font(.headline)

                        HStack(spacing: 16) {
                            ForEach(kelvinPresets, id: \.kelvin) { preset in
                                Button("\(preset.label) · \(preset.kelvin)K") {
                                    Task {
                                        await store.callService(
                                            domain: "light",
                                            service: "turn_on",
                                            entityIDs: [entity.entityID],
                                            data: ["color_temp_kelvin": .number(Double(preset.kelvin))]
                                        )
                                    }
                                }
                                .buttonStyle(.glass)
                            }
                        }
                    }
                }
                .focusSection()
            }

            if entity.supportsRGBColor {
                HATVGlassPanel {
                    VStack(alignment: .leading, spacing: 18) {
                        Text("Color")
                            .font(.headline)

                        HStack(spacing: 16) {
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
                                    HStack(spacing: 10) {
                                        Circle()
                                            .fill(swatch.color)
                                            .frame(width: 22, height: 22)
                                        Text(swatch.name)
                                    }
                                }
                                .buttonStyle(.glass)
                            }
                        }
                    }
                }
                .focusSection()
            }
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
        .padding(40)
    }
}
