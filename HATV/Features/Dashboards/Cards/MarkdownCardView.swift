import HATVDesignSystem
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders Home Assistant `markdown` cards with live server-side Jinja2 template evaluation
/// and calibrated Home Assistant typography.
struct MarkdownCardView: View {
    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        let resolvedTitle = card.title.flatMap { store.resolveTemplateText($0) ?? ($0.contains("{{") ? nil : $0) }
        let resolvedBody = card.content.flatMap { raw -> String? in
            if let rendered = store.resolveTemplateText(raw) {
                return stripBasicHTML(rendered)
            }
            return raw.contains("{{") || raw.contains("{%") ? "…" : stripBasicHTML(raw)
        }

        HACardSurface {
            VStack(alignment: .leading, spacing: 8) {
                if let resolvedTitle, !resolvedTitle.isEmpty {
                    Text(resolvedTitle)
                        .font(HATypography.cardTitle)
                        .foregroundStyle(.primary)
                }
                if let resolvedBody, !resolvedBody.isEmpty {
                    if let attributed = try? AttributedString(
                        markdown: resolvedBody,
                        options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
                    ) {
                        Text(attributed)
                            .font(HATypography.body)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text(resolvedBody)
                            .font(HATypography.body)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func stripBasicHTML(_ input: String) -> String {
        input
            .replacingOccurrences(of: "<br>", with: "\n", options: .caseInsensitive)
            .replacingOccurrences(of: "<br/>", with: "\n", options: .caseInsensitive)
            .replacingOccurrences(of: "<br />", with: "\n", options: .caseInsensitive)
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        MarkdownCardView(
            card: LovelaceCardConfig(
                json: [
                    "type": .string("markdown"),
                    "title": .string("Status"),
                    "content": .string("All systems **online**."),
                ],
                idPrefix: "md"
            ),
            store: AppStore()
        )
        .frame(width: 440)
    }
}
