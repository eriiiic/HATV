import HATVDesignSystem
import HATVModels
import SwiftUI

/// Centered Home Assistant Appearance & Theme modal allowing users to pick Home Assistant's
/// default dark `#111111` / Lovelace view wallpaper or curated living-room backgrounds and accent palettes.
struct ThemePickerSheetView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: AppStore

    private let gridColumns = [
        GridItem(.adaptive(minimum: 250, maximum: 320), spacing: 12),
    ]

    var body: some View {
        ZStack {
            Color.black.opacity(0.76)
                .ignoresSafeArea()

            HACardSurface(cornerRadius: 22, padding: 26) {
                VStack(alignment: .leading, spacing: 20) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Dashboard Background & Color Theme")
                                .font(HATypography.dialogTitle)
                            Text("Use Home Assistant's view wallpaper / #111111 dark canvas or customize your Apple TV theme.")
                                .font(HATypography.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            dismiss()
                        } label: {
                            Label("Done", systemImage: "checkmark")
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haPrimary))
                    }
                    .focusSection()

                    ScrollView {
                        VStack(alignment: .leading, spacing: 22) {
                            // 1. Background Presets
                            VStack(alignment: .leading, spacing: 10) {
                                HATVSectionHeader(
                                    title: "Background Backdrop",
                                    subtitle: store.activeLovelaceBackgroundURL != nil ? "HA View Wallpaper Detected" : nil,
                                    symbolName: "photo.on.rectangle.angled"
                                )

                                LazyVGrid(columns: gridColumns, spacing: 12) {
                                    ForEach(HATVBackgroundPreset.allCases, id: \.self) { bg in
                                        let isSelected = store.backgroundPreset == bg
                                        Button {
                                            store.setBackgroundPreset(bg)
                                        } label: {
                                            HStack(spacing: 12) {
                                                swatchCircle(for: bg)

                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(bg.shortTitle)
                                                        .font(HATypography.tilePrimary)
                                                        .foregroundStyle(.primary)
                                                        .lineLimit(1)
                                                    Text(bg == .haDefault ? "HA #111111 / Wallpaper" : "Ambient Preset")
                                                        .font(HATypography.overline)
                                                        .foregroundStyle(.secondary)
                                                        .lineLimit(1)
                                                }

                                                Spacer(minLength: 4)

                                                if isSelected {
                                                    Image(systemName: "checkmark.circle.fill")
                                                        .foregroundStyle(.haSuccess)
                                                }
                                            }
                                            .padding(12)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                        }
                                        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: isSelected ? .haSuccess : nil))
                                    }
                                }
                            }
                            .focusSection()

                            // 2. Color & Card Surface Themes
                            VStack(alignment: .leading, spacing: 10) {
                                HATVSectionHeader(
                                    title: "Card Surface & Accent Theme",
                                    symbolName: "paintpalette.fill"
                                )

                                LazyVGrid(columns: gridColumns, spacing: 12) {
                                    ForEach(HATVColorThemePreset.allCases, id: \.self) { colorPreset in
                                        let isSelected = store.colorThemePreset == colorPreset
                                        let previewConfig = HAThemeConfiguration(
                                            backgroundPreset: store.backgroundPreset,
                                            colorPreset: colorPreset
                                        )

                                        Button {
                                            store.setColorThemePreset(colorPreset)
                                        } label: {
                                            HStack(spacing: 12) {
                                                Circle()
                                                    .fill(previewConfig.primaryAccent)
                                                    .frame(width: 34, height: 34)
                                                    .overlay {
                                                        Circle()
                                                            .strokeBorder(Color.white.opacity(0.25), lineWidth: 1)
                                                    }

                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(colorPreset.shortTitle)
                                                        .font(HATypography.tilePrimary)
                                                        .foregroundStyle(.primary)
                                                        .lineLimit(1)
                                                    Text(colorPreset == .haClassic ? "HA #1C1C1C + Cyan" : "Theme Palette")
                                                        .font(HATypography.overline)
                                                        .foregroundStyle(.secondary)
                                                        .lineLimit(1)
                                                }

                                                Spacer(minLength: 4)

                                                if isSelected {
                                                    Image(systemName: "checkmark.circle.fill")
                                                        .foregroundStyle(previewConfig.primaryAccent)
                                                }
                                            }
                                            .padding(12)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                        }
                                        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: previewConfig.primaryAccent))
                                    }
                                }
                            }
                            .focusSection()
                        }
                    }
                }
            }
            .frame(width: 980, height: 680)
        }
        .onExitCommand {
            dismiss()
        }
    }

    private func swatchCircle(for bg: HATVBackgroundPreset) -> some View {
        let colors: [Color] = switch bg {
        case .haDefault, .unknown:
            [Color(red: 0.07, green: 0.07, blue: 0.07), Color(red: 0.14, green: 0.14, blue: 0.15)]
        case .midnightCyan:
            [Color(red: 0.05, green: 0.12, blue: 0.20), .haPrimary]
        case .oledBlack:
            [.black, Color(red: 0.10, green: 0.10, blue: 0.12)]
        case .mountainHearth:
            [Color(red: 0.18, green: 0.10, blue: 0.06), .haClimateHeat]
        case .northernAurora:
            [Color(red: 0.04, green: 0.18, blue: 0.16), .haSuccess]
        case .alpineTwilight:
            [Color(red: 0.10, green: 0.10, blue: 0.24), .haMediaPurple]
        case .frostedGraphite:
            [Color(red: 0.15, green: 0.16, blue: 0.18), Color(red: 0.24, green: 0.26, blue: 0.30)]
        }

        return Circle()
            .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: 34, height: 34)
            .overlay {
                Image(systemName: bg.symbolName)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
            }
            .overlay {
                Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
            }
    }
}

#Preview {
    ThemePickerSheetView(store: AppStore())
}
