import HATVDesignSystem
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders Home Assistant `markdown` cards cleanly on a Liquid Glass surface.
struct MarkdownCardView: View {
    let card: LovelaceCardConfig

    var body: some View {
        HATVGlassPanel {
            VStack(alignment: .leading, spacing: 12) {
                if let title = card.title, !title.isEmpty {
                    Text(title)
                        .font(.title3.weight(.bold))
                }
                if let content = card.content, !content.isEmpty {
                    Text(.init(content))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        MarkdownCardView(
            card: LovelaceCardConfig(json: ["type": .string("markdown"), "title": .string("Notes"), "content": .string("All systems **online**.")], idPrefix: "md")
        )
    }
}
