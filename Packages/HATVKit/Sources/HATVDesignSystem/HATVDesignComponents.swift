import SwiftUI

/// tvOS 26 10-foot design tokens (spacing, radii, and card heights) for Home Assistant on Apple TV.
public enum HATVMetrics {
    public static let screenHorizontalPadding: CGFloat = 64
    public static let screenVerticalPadding: CGFloat = 40
    public static let sectionSpacing: CGFloat = 44
    public static let gridSpacing: CGFloat = 28
    public static let cardCornerRadius: CGFloat = 24
    public static let compactCornerRadius: CGFloat = 16
    public static let cardPadding: CGFloat = 24
    public static let standardTileMinHeight: CGFloat = 164
    public static let largeCardMinHeight: CGFloat = 260
}

/// Calm living-room ambient backdrop inspired by Home Assistant's signature sky-blue glow on deep obsidian.
public struct HATVAmbientBackground: View {
    public init() {}

    public var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.03, green: 0.06, blue: 0.11),
                    Color(red: 0.04, green: 0.09, blue: 0.16),
                    Color(red: 0.02, green: 0.04, blue: 0.08),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            RadialGradient(
                colors: [Color.haAccent.opacity(0.18), .clear],
                center: .topTrailing,
                startRadius: 60,
                endRadius: 900
            )

            RadialGradient(
                colors: [Color.haPrimary.opacity(0.10), .clear],
                center: .bottomLeading,
                startRadius: 80,
                endRadius: 800
            )
        }
        .ignoresSafeArea()
    }
}

/// Reusable tvOS 26 Liquid Glass container surface for non-button panels and overlays.
public struct HATVGlassPanel<Content: View>: View {
    private let tint: Color?
    private let cornerRadius: CGFloat
    private let padding: CGFloat
    private let content: Content

    public init(
        tint: Color? = nil,
        cornerRadius: CGFloat = HATVMetrics.cardCornerRadius,
        padding: CGFloat = HATVMetrics.cardPadding,
        @ViewBuilder content: () -> Content
    ) {
        self.tint = tint
        self.cornerRadius = cornerRadius
        self.padding = padding
        self.content = content()
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .padding(padding)
            .glassEffect(
                tint.map { Glass.regular.tint($0.opacity(0.22)) } ?? Glass.regular,
                in: shape
            )
    }
}

/// Section header styled for 10-foot tvOS readability.
public struct HATVSectionHeader: View {
    private let title: String
    private let subtitle: String?
    private let symbolName: String?

    public init(title: String, subtitle: String? = nil, symbolName: String? = nil) {
        self.title = title
        self.subtitle = subtitle
        self.symbolName = symbolName
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            if let symbolName {
                Image(systemName: symbolName)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.haAccent)
                    .symbolRenderingMode(.hierarchical)
            }

            Text(title)
                .font(.title3.weight(.bold))
                .foregroundStyle(.primary)

            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .padding(.horizontal, 4)
    }
}

/// Compact Liquid Glass status pill used for active counts, connection health, and badges.
public struct HATVStatusPill: View {
    private let title: String
    private let symbolName: String
    private let tint: Color

    public init(title: String, symbolName: String, tint: Color = .haAccent) {
        self.title = title
        self.symbolName = symbolName
        self.tint = tint
    }

    public var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbolName)
                .font(.caption.weight(.bold))
                .foregroundStyle(tint)
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .glassEffect(.regular.tint(tint.opacity(0.18)), in: Capsule())
    }
}

/// Reusable tvOS empty/placeholder state with optional primary action.
public struct HATVEmptyStateView: View {
    private let symbolName: String
    private let title: String
    private let message: String
    private let actionTitle: String?
    private let action: (() -> Void)?

    public init(
        symbolName: String,
        title: String,
        message: String,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil
    ) {
        self.symbolName = symbolName
        self.title = title
        self.message = message
        self.actionTitle = actionTitle
        self.action = action
    }

    public var body: some View {
        VStack(spacing: 22) {
            Image(systemName: symbolName)
                .font(.system(size: 64, weight: .semibold))
                .foregroundStyle(.haAccent)
                .symbolRenderingMode(.hierarchical)

            VStack(spacing: 10) {
                Text(title)
                    .font(.title2.weight(.bold))
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 640)
            }

            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.glassProminent)
                    .tint(.haPrimary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 360)
        .padding(40)
    }
}
