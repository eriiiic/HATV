import HATVDesignSystem
import HATVLovelace
import HATVModels
import SwiftUI

/// Home Assistant Appearance, Server Theme & Wallpaper modal allowing users to:
/// 1. Pick any **installed Home Assistant / HACS server theme** (`frontend/get_themes`), follow the HA view/default theme, or use an Apple TV palette.
/// 2. Use the **Home Assistant View / Theme Wallpaper** (with live authenticated preview) or curated ambient TV backdrops.
/// 3. Customize card surfaces & accent colors.
struct ThemePickerSheetView: View {
    @Bindable var store: AppStore
    @FocusState private var isDoneFocused: Bool

    private let gridColumns = [
        GridItem(.adaptive(minimum: 270, maximum: 340), spacing: 12),
    ]

    private var detectedHAThemeLabel: String {
        if let viewTheme = store.currentLovelaceView?.themeName, !viewTheme.isEmpty {
            return "View: \(viewTheme)"
        }
        if let dashTheme = store.lovelaceConfig?.themeName, !dashTheme.isEmpty {
            return "Dashboard: \(dashTheme)"
        }
        if let defTheme = store.themesCatalog.activeDefaultTheme?.name {
            return "Server Default: \(defTheme)"
        }
        return "Home Assistant Default (#111111)"
    }

    var body: some View {
        let bgSource = store.effectiveBackgroundImageSource

        ZStack {
            Color.black.opacity(0.80)
                .ignoresSafeArea()

            HACardSurface(cornerRadius: 22, padding: 26) {
                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Dashboard Theme, Wallpaper & Text Size")
                                .font(HATypography.dialogTitle)
                            Text("Apply installed Home Assistant themes & wallpapers, adjust 10-foot TV text size, or pick a custom palette.")
                                .font(HATypography.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            store.activeOverlay = nil
                        } label: {
                            Label("Done", systemImage: "checkmark")
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haPrimary))
                        .focused($isDoneFocused)
                        .accessibilityLabel("Done customizing appearance")
                    }
                    .focusSection()

                    ScrollView {
                        VStack(alignment: .leading, spacing: 24) {
                            // 0. 10-Foot TV Text Size
                            textSizeSection
                                .focusSection()

                            // 1. Home Assistant Server Themes (`frontend/get_themes`)
                            serverThemesSection
                                .focusSection()

                            // 2. Background Wallpaper & Ambient Backdrops
                            backgroundSection(bgSource: bgSource)
                                .focusSection()

                            // 3. Apple TV Custom Palettes
                            appleTVPalettesSection
                                .focusSection()
                        }
                        .padding(.bottom, 8)
                    }
                }
            }
            .frame(width: 1200, height: 860)
        }
        .task {
            isDoneFocused = true
        }
        .onExitCommand {
            store.activeOverlay = nil
        }
    }

    // MARK: - Section 0: 10-Foot TV Text Size

    private var textSizeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HATVSectionHeader(
                title: "Text Size",
                subtitle: "Active: \(store.textScalePreset.title) (\(Int((store.textScalePreset.multiplier * 100).rounded()))%)",
                symbolName: "textformat.size"
            )

            LazyVGrid(columns: gridColumns, spacing: 12) {
                ForEach(HATVTextScalePreset.allCases, id: \.self) { preset in
                    let isSelected = store.textScalePreset == preset
                    Button {
                        store.setTextScalePreset(preset)
                    } label: {
                        HStack(spacing: 12) {
                            Circle()
                                .fill(Color.haPrimary.opacity(isSelected ? 0.28 : 0.14))
                                .frame(width: 36, height: 36)
                                .overlay {
                                    Image(systemName: preset.symbolName)
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(isSelected ? Color.haPrimary : Color.secondary)
                                }

                            VStack(alignment: .leading, spacing: 2) {
                                Text(preset.shortTitle)
                                    .font(HATypography.tilePrimary)
                                    .foregroundStyle(Color.primary)
                                    .lineLimit(1)
                                Text("\(Int((preset.multiplier * 100).rounded()))% scale")
                                    .font(HATypography.overline)
                                    .foregroundStyle(Color.secondary)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 4)

                            if isSelected {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(Color.haSuccess)
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(HAFocusableSurfaceButtonStyle(accent: isSelected ? .haSuccess : nil))
                    .accessibilityValue(isSelected ? "Selected" : "")
                }
            }
        }
    }

    // MARK: - Section 1: Installed Home Assistant Themes

    private var serverThemesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HATVSectionHeader(
                title: "Home Assistant Themes",
                subtitle: store.themesCatalog.themes.isEmpty
                    ? "Using built-in Home Assistant Default"
                    : "\(store.themesCatalog.themes.count) installed on server",
                symbolName: "paintbrush.pointed.fill"
            )

            LazyVGrid(columns: gridColumns, spacing: 12) {
                // Option A: Follow HA Default / View Theme
                let isFollowingHA = store.selectedServerThemeName == AppStore.followHAServerThemeSentinel
                Button {
                    store.setServerThemeSelection(AppStore.followHAServerThemeSentinel)
                    store.setBackgroundPreset(.haDefault)
                } label: {
                    HStack(spacing: 12) {
                        Circle()
                            .fill(Color.haPrimary.opacity(0.22))
                            .frame(width: 36, height: 36)
                            .overlay {
                                Image(systemName: "house.fill")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(Color.haPrimary)
                            }

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Follow Home Assistant")
                                .font(HATypography.tilePrimary)
                                .foregroundStyle(Color.primary)
                                .lineLimit(1)
                            Text(detectedHAThemeLabel)
                                .font(HATypography.overline)
                                .foregroundStyle(Color.secondary)
                                .lineLimit(1)
                        }

                        Spacer(minLength: 4)

                        if isFollowingHA {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Color.haSuccess)
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(HAFocusableSurfaceButtonStyle(accent: isFollowingHA ? .haSuccess : nil))

                // Option B: Every installed theme from `frontend/get_themes`
                ForEach(store.themesCatalog.themes) { serverTheme in
                    let isSelected = store.selectedServerThemeName.caseInsensitiveCompare(serverTheme.name) == .orderedSame
                    let accent = (serverTheme.primaryColor ?? serverTheme.accentColor)
                        .flatMap { HAEntityColor.resolveLovelaceColor($0) } ?? .haPrimary
                    let bgSwatch = serverTheme.primaryBackgroundColor
                        .flatMap { HAEntityColor.resolveLovelaceColor($0) }
                        ?? Color(red: 0.08, green: 0.08, blue: 0.09)
                    let cardSwatch = serverTheme.cardBackgroundColor
                        .flatMap { HAEntityColor.resolveLovelaceColor($0) }
                        ?? Color(red: 0.14, green: 0.14, blue: 0.16)
                    let hasThemeWallpaper = serverTheme.lovelaceBackground.flatMap(LovelaceViewConfig.cleanCSSURL) != nil

                    Button {
                        store.setServerThemeSelection(serverTheme.name)
                        store.setBackgroundPreset(.haDefault)
                    } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill(bgSwatch)
                                    .frame(width: 36, height: 36)
                                Circle()
                                    .trim(from: 0.5, to: 1.0)
                                    .fill(cardSwatch)
                                    .frame(width: 36, height: 36)
                                Circle()
                                    .fill(accent)
                                    .frame(width: 14, height: 14)
                                Circle()
                                    .strokeBorder(Color.white.opacity(0.24), lineWidth: 1)
                                    .frame(width: 36, height: 36)
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text(serverTheme.name)
                                    .font(HATypography.tilePrimary)
                                    .foregroundStyle(Color.primary)
                                    .lineLimit(1)
                                Text(hasThemeWallpaper ? "HA Theme + Wallpaper" : "HA Server Theme")
                                    .font(HATypography.overline)
                                    .foregroundStyle(Color.secondary)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 4)

                            if isSelected {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(accent)
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(HAFocusableSurfaceButtonStyle(accent: isSelected ? accent : nil))
                }
            }
        }
    }

    // MARK: - Section 2: Wallpaper & Backdrop

    private func backgroundSection(bgSource: String?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HATVSectionHeader(
                title: "Background & Wallpaper",
                subtitle: bgSource != nil ? "Home Assistant Background Image Active" : "No custom wallpaper on current view",
                symbolName: "photo.on.rectangle.angled"
            )

            if let bgSource {
                HStack(spacing: 14) {
                    HAAuthenticatedImageView(source: bgSource, store: store) {
                        Color.white.opacity(0.06)
                    }
                    .frame(width: 128, height: 72)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Detected Home Assistant Background Image")
                            .font(HATypography.tilePrimary)
                            .foregroundStyle(Color.primary)
                        Text(bgSource)
                            .font(HATypography.caption)
                            .foregroundStyle(Color.secondary)
                            .lineLimit(1)
                    }

                    Spacer()

                    if store.backgroundPreset != .haDefault {
                        Button {
                            store.setBackgroundPreset(.haDefault)
                        } label: {
                            Text("Use HA Wallpaper")
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haPrimary))
                    } else if store.pinnedGlobalWallpaperSource != bgSource {
                        Button {
                            store.setPinnedGlobalWallpaper(bgSource)
                        } label: {
                            Label("Pin to All Dashboards", systemImage: "pin.fill")
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haAccent))
                    } else {
                        Label("Pinned Globally", systemImage: "checkmark.circle.fill")
                            .font(HATypography.captionBold)
                            .foregroundStyle(Color.haSuccess)
                    }
                }
                .padding(12)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            HStack {
                Button {
                    store.activeOverlay = .advancedSetup
                } label: {
                    Label("Advanced Setup (Global Wallpaper, Glass & Diagnostics)", systemImage: "slider.horizontal.3")
                }
                .buttonStyle(HAPillButtonStyle(tint: .haAccent))
                Spacer()
            }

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
                                    .foregroundStyle(Color.primary)
                                    .lineLimit(1)
                                Text(bg == .haDefault
                                     ? (bgSource != nil ? "HA Wallpaper / Theme BG" : "HA #111111 / Theme BG")
                                     : "Ambient TV Backdrop")
                                    .font(HATypography.overline)
                                    .foregroundStyle(Color.secondary)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 4)

                            if isSelected {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(Color.haSuccess)
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(HAFocusableSurfaceButtonStyle(accent: isSelected ? .haSuccess : nil))
                }
            }
        }
    }

    // MARK: - Section 3: Apple TV Custom Palettes

    private var appleTVPalettesSection: some View {
        let usingCustomPalette = store.selectedServerThemeName == AppStore.appleTVPaletteSentinel

        return VStack(alignment: .leading, spacing: 10) {
            HATVSectionHeader(
                title: "Apple TV Custom Card & Accent Palettes",
                subtitle: usingCustomPalette ? "Active override" : "Select any palette to override server theme colors",
                symbolName: "paintpalette.fill"
            )

            LazyVGrid(columns: gridColumns, spacing: 12) {
                ForEach(HATVColorThemePreset.allCases, id: \.self) { colorPreset in
                    let isSelected = usingCustomPalette && store.colorThemePreset == colorPreset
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
                                    .foregroundStyle(Color.primary)
                                    .lineLimit(1)
                                Text(colorPreset == .haClassic ? "HA #1C1C1C + Cyan" : "Apple TV Palette")
                                    .font(HATypography.overline)
                                    .foregroundStyle(Color.secondary)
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
        case .sunsetHorizon:
            [Color(red: 0.26, green: 0.10, blue: 0.18), Color(red: 0.88, green: 0.42, blue: 0.24)]
        case .forestMist:
            [Color(red: 0.05, green: 0.15, blue: 0.11), Color(red: 0.18, green: 0.46, blue: 0.34)]
        }

        return Circle()
            .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: 34, height: 34)
            .overlay {
                Image(systemName: bg.symbolName)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color.white)
            }
            .overlay {
                Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
            }
    }
}

#Preview {
    ThemePickerSheetView(store: AppStore())
}
