import HATVDesignSystem
import HATVLovelace
import HATVModels
import SwiftUI

/// Native tvOS renderer for `custom:timer-bar-card` displaying a live 1-second draining horizontal progress bar,
/// ticking countdown, and quick Start / Pause / Cancel controls.
struct TimerBarCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    private func parseDurationSeconds(_ raw: String?) -> Double? {
        guard let raw else { return nil }
        let parts = raw.split(separator: ":").compactMap { Double($0) }
        if parts.count == 3 { return parts[0] * 3600 + parts[1] * 60 + parts[2] }
        if parts.count == 2 { return parts[0] * 60 + parts[1] }
        return parts.first
    }

    var body: some View {
        let entityID = card.entityID ?? card.entityItems.first?.entityID
        if let entityID, let entity = store.entity(for: entityID) {
            let state = entity.state.lowercased()
            let isActive = state == "active"
            let isPaused = state == "paused"
            let title = card.title.flatMap { store.displayTemplateText($0) } ?? card.title ?? entity.friendlyName
            let accent: Color = isActive ? .haActiveAmber : (isPaused ? .haWarning : .haPrimary)

            TimelineView(.periodic(from: .now, by: isActive ? 1 : 30)) { context in
                let remaining = Double(entity.timerRemainingSeconds(at: context.date) ?? 0)
                let total = max(1.0, parseDurationSeconds(entity.timerDurationAttribute) ?? max(remaining, 1.0))
                let fraction = isActive || isPaused ? min(1.0, max(0.0, remaining / total)) : 0.0
                let timeLabel = entity.timerFormattedRemaining(at: context.date) ?? entity.formattedState

                HACardSurface(tint: isActive ? .haActiveAmber : nil, cornerRadius: 16, padding: 14) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 12) {
                            Image(systemName: "timer")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(accent)

                            Text(title)
                                .font(HATypography.tilePrimary)
                                .foregroundStyle(Color.primary)
                                .lineLimit(1)

                            Spacer()

                            Text(timeLabel)
                                .font(HATypography.callout.monospacedDigit())
                                .foregroundStyle(isActive ? Color.haActiveAmber : Color.secondary)

                            Button {
                                Task {
                                    await store.callService(
                                        domain: "timer",
                                        service: isActive ? "pause" : "start",
                                        entityIDs: [entity.entityID]
                                    )
                                }
                            } label: {
                                Image(systemName: isActive ? "pause.fill" : "play.fill")
                            }
                            .buttonStyle(HAPillButtonStyle(isSelected: isActive, tint: accent))

                            if isActive || isPaused {
                                Button {
                                    Task { await store.callService(domain: "timer", service: "cancel", entityIDs: [entity.entityID]) }
                                } label: {
                                    Image(systemName: "xmark")
                                }
                                .buttonStyle(HAPillButtonStyle(tint: .haError))
                            }
                        }

                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.10))
                                Capsule()
                                    .fill(LinearGradient(colors: [accent, accent.opacity(0.65)], startPoint: .leading, endPoint: .trailing))
                                    .frame(width: max(fraction > 0 ? 8 : 0, geo.size.width * CGFloat(fraction)))
                                    .animation(.linear(duration: 0.3), value: fraction)
                            }
                        }
                        .frame(height: 8)
                    }
                }
            }
            .focusSection()
        } else {
            FallbackCardView(card: card, store: store)
        }
    }
}
