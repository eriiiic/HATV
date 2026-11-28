import HATVIconic
import HATVModels
import SwiftUI

/// Standard Home Assistant-style entity tile button using native tvOS `.card` focus physics & Liquid Glass tinting.
public struct HATVEntityTile: View {
    private let entity: HAEntitySnapshot
    private let customTitle: String?
    private let customIcon: String?
    private let onTap: () -> Void
    private let onLongPress: (() -> Void)?

    public init(
        entity: HAEntitySnapshot,
        customTitle: String? = nil,
        customIcon: String? = nil,
        onTap: @escaping () -> Void,
        onLongPress: (() -> Void)? = nil
    ) {
        self.entity = entity
        self.customTitle = customTitle
        self.customIcon = customIcon
        self.onTap = onTap
        self.onLongPress = onLongPress
    }

    public var body: some View {
        let accent = HAEntityColor.accent(for: entity)
        let symbol = customIcon.flatMap { HAIconResolver.symbolName(forRawIcon: $0) }
            ?? HAIconResolver.symbolName(for: entity)

        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top) {
                    ZStack {
                        Circle()
                            .fill(entity.isActive ? accent.opacity(0.26) : Color.white.opacity(0.10))
                            .frame(width: 56, height: 56)

                        Image(systemName: symbol)
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundStyle(entity.isActive ? accent : .primary)
                            .symbolRenderingMode(.hierarchical)
                    }

                    Spacer()

                    if entity.isUnavailable {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.callout)
                            .foregroundStyle(.haWarning)
                    } else if entity.isActive {
                        Circle()
                            .fill(accent)
                            .frame(width: 10, height: 10)
                            .shadow(color: accent.opacity(0.8), radius: 6)
                    }
                }

                Spacer(minLength: 8)

                VStack(alignment: .leading, spacing: 4) {
                    Text(customTitle ?? entity.friendlyName)
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    Text(entity.formattedState)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(entity.isActive ? accent : .secondary)
                        .lineLimit(1)
                }
            }
            .padding(HATVMetrics.cardPadding)
            .frame(maxWidth: .infinity, minHeight: HATVMetrics.standardTileMinHeight, alignment: .topLeading)
            .background(
                LinearGradient(
                    colors: entity.isActive
                        ? [accent.opacity(0.22), accent.opacity(0.08)]
                        : [Color.white.opacity(0.08), Color.white.opacity(0.03)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
        }
        .buttonStyle(.card)
        .contextMenu {
            if let onLongPress {
                Button {
                    onLongPress()
                } label: {
                    Label("More Info", systemImage: "info.circle")
                }
            }
        }
    }
}
