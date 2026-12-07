import HATVDesignSystem
import HATVIconic
import HATVLovelace
import HATVModels
import SwiftUI

/// Native tvOS renderer for HACS `custom:bubble-card` (button, slider, separator, and sub-buttons).
struct BubbleCardView: View {
    @Environment(\.haTheme) private var theme
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    private var entity: HAEntitySnapshot? {
        card.entityID.flatMap(store.entity(for:))
    }

    private var cardType: String {
        card.raw["card_type"]?.stringValue?.lowercased() ?? "button"
    }

    var body: some View {
        if cardType == "separator" {
            separatorView
        } else {
            bubbleButtonOrSliderView
        }
    }

    private var separatorView: some View {
        HStack(spacing: 12) {
            if let icon = card.icon {
                Image(systemName: HAIconResolver.symbolName(forRawIcon: icon))
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(theme.primaryAccent)
            }
            if let title = card.title.flatMap({ store.displayTemplateText($0) }) ?? card.title {
                Text(title)
                    .font(HATypography.sectionTitle)
                    .foregroundStyle(Color.primary)
            }
            Rectangle()
                .fill(Color.white.opacity(0.14))
                .frame(height: 1)
        }
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private var bubbleButtonOrSliderView: some View {
        let resolvedTitle = card.title.flatMap { store.displayTemplateText($0) }
            ?? card.title
            ?? entity?.friendlyName
            ?? "Bubble"
        let resolvedIcon = card.icon.flatMap { HAIconResolver.symbolName(forRawIcon: $0) }
            ?? entity.map(HAIconResolver.symbolName(for:))
            ?? "circle.fill"
        let accent = entity.map(HAEntityColor.accent(for:)) ?? theme.primaryAccent
        let subButtons = card.bubbleSubButtons
        let sliderFraction = currentSliderFraction(for: entity)

        HACardSurface(cornerRadius: 24, padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    Button {
                        if let tap = card.tapAction {
                            Task { await store.executeLovelaceAction(tap, fallbackEntityID: entity?.entityID) }
                        } else if let entity {
                            Task { await store.performPrimaryAction(for: entity) }
                        }
                    } label: {
                        HStack(spacing: 12) {
                            Circle()
                                .fill(accent.opacity(entity?.isActive == true ? 0.28 : 0.14))
                                .frame(width: 44, height: 44)
                                .overlay {
                                    Image(systemName: resolvedIcon)
                                        .font(.system(size: 20, weight: .semibold))
                                        .foregroundStyle(entity?.isActive == true ? accent : .secondary)
                                }

                            VStack(alignment: .leading, spacing: 2) {
                                Text(resolvedTitle)
                                    .font(HATypography.tilePrimary)
                                    .foregroundStyle(Color.primary)
                                    .lineLimit(1)
                                if let entity {
                                    Text(entity.formattedState)
                                        .font(HATypography.tileSecondary)
                                        .foregroundStyle(entity.isActive ? accent : .secondary)
                                        .lineLimit(1)
                                }
                            }
                            Spacer(minLength: 4)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(HAFocusableSurfaceButtonStyle(accent: accent, cornerRadius: 18, fillOpacity: 0.04))
                    .onPlayPauseCommand {
                        if let doubleTap = card.doubleTapAction {
                            Task { await store.executeLovelaceAction(doubleTap, fallbackEntityID: entity?.entityID) }
                        } else if let eid = entity?.entityID {
                            store.moreInfoPresentation = .init(entityID: eid)
                        }
                    }

                    if !subButtons.isEmpty {
                        HStack(spacing: 8) {
                            ForEach(subButtons) { sub in
                                subButtonPill(sub)
                            }
                        }
                    }
                }

                if card.bubbleIsSlider, let entity, let fraction = sliderFraction {
                    HStack(spacing: 10) {
                        Button {
                            adjustSlider(for: entity, delta: -0.1)
                        } label: {
                            Image(systemName: "minus")
                                .font(.system(size: 14, weight: .bold))
                                .frame(width: 34, height: 34)
                        }
                        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: accent, cornerRadius: 17))
                        .accessibilityLabel("Decrease \(resolvedTitle)")

                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(Color.white.opacity(0.12))
                                Capsule()
                                    .fill(accent.opacity(0.85))
                                    .frame(width: max(8, geo.size.width * CGFloat(min(max(fraction, 0), 1))))
                            }
                        }
                        .frame(height: 12)

                        Text("\(Int((fraction * 100).rounded()))%")
                            .font(HATypography.captionBold.monospacedDigit())
                            .foregroundStyle(Color.secondary)
                            .frame(width: 48, alignment: .trailing)

                        Button {
                            adjustSlider(for: entity, delta: 0.1)
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 14, weight: .bold))
                                .frame(width: 34, height: 34)
                        }
                        .buttonStyle(HAFocusableSurfaceButtonStyle(accent: accent, cornerRadius: 17))
                        .accessibilityLabel("Increase \(resolvedTitle)")
                    }
                    .padding(.horizontal, 4)
                    .onMoveCommand { direction in
                        switch direction {
                        case .left, .down:
                            adjustSlider(for: entity, delta: -0.1)
                        case .right, .up:
                            adjustSlider(for: entity, delta: 0.1)
                        @unknown default:
                            break
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func subButtonPill(_ sub: LovelaceBubbleSubButton) -> some View {
        let subEntity = sub.entityID.flatMap(store.entity(for:))
        let symbol = sub.icon.flatMap { HAIconResolver.symbolName(forRawIcon: $0) }
            ?? subEntity.map(HAIconResolver.symbolName(for:))
            ?? "circle.fill"
        let tint = subEntity.map(HAEntityColor.accent(for:)) ?? theme.primaryAccent
        let isActive = subEntity?.isActive == true

        Button {
            if let tap = sub.tapAction {
                Task { await store.executeLovelaceAction(tap, fallbackEntityID: sub.entityID) }
            } else if let subEntity {
                Task { await store.performPrimaryAction(for: subEntity) }
            }
        } label: {
            HStack(spacing: 6) {
                if sub.showIcon {
                    Image(systemName: symbol)
                        .font(.system(size: 15, weight: .semibold))
                }
                if sub.showName, let name = sub.name ?? subEntity?.friendlyName {
                    Text(name)
                        .font(HATypography.captionBold)
                        .lineLimit(1)
                }
                if sub.showState, let subEntity {
                    Text(subEntity.formattedState)
                        .font(HATypography.caption)
                        .lineLimit(1)
                }
            }
        }
        .buttonStyle(HAPillButtonStyle(isSelected: isActive, tint: tint, cornerRadius: 16))
    }

    private func currentSliderFraction(for entity: HAEntitySnapshot?) -> Double? {
        guard let entity else { return nil }
        switch entity.domain {
        case .light:
            if let pct = entity.brightnessPercent { return Double(pct) / 100.0 }
            return entity.isActive ? 1.0 : 0.0
        case .cover:
            if let pos = entity.currentPosition { return Double(pos) / 100.0 }
            return entity.isActive ? 1.0 : 0.0
        case .fan:
            if let pct = entity.attributes["percentage"]?.doubleValue { return pct / 100.0 }
            return entity.isActive ? 1.0 : 0.0
        case .mediaPlayer:
            if let vol = entity.volumePercent { return Double(vol) / 100.0 }
            return 0.5
        case .number, .inputNumber:
            if let cur = entity.numericState {
                let minV = entity.attributes["min"]?.doubleValue ?? 0
                let maxV = entity.attributes["max"]?.doubleValue ?? 100
                guard maxV > minV else { return nil }
                return (cur - minV) / (maxV - minV)
            }
            return nil
        default:
            return nil
        }
    }

    private func adjustSlider(for entity: HAEntitySnapshot, delta: Double) {
        let current = currentSliderFraction(for: entity) ?? 0
        let next = min(max(current + delta, 0), 1)
        Task {
            switch entity.domain {
            case .light:
                let pct = Int((next * 100).rounded())
                if pct <= 0 {
                    await store.callService(domain: "light", service: "turn_off", entityIDs: [entity.entityID])
                } else {
                    await store.callService(domain: "light", service: "turn_on", entityIDs: [entity.entityID], data: ["brightness_pct": .number(Double(pct))])
                }
            case .cover:
                await store.callService(domain: "cover", service: "set_cover_position", entityIDs: [entity.entityID], data: ["position": .number(Double(Int((next * 100).rounded())))])
            case .fan:
                await store.callService(domain: "fan", service: "set_percentage", entityIDs: [entity.entityID], data: ["percentage": .number(Double(Int((next * 100).rounded())))])
            case .mediaPlayer:
                await store.callService(domain: "media_player", service: "volume_set", entityIDs: [entity.entityID], data: ["volume_level": .number(next)])
            case .number, .inputNumber:
                let minV = entity.attributes["min"]?.doubleValue ?? 0
                let maxV = entity.attributes["max"]?.doubleValue ?? 100
                let value = minV + (maxV - minV) * next
                await store.callService(domain: entity.domain.rawValue, service: "set_value", entityIDs: [entity.entityID], data: ["value": .number(value)])
            default:
                break
            }
        }
    }
}
