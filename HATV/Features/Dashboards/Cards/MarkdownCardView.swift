import HATVDesignSystem
import HATVLovelace
import HATVModels
import SwiftUI

/// Renders Home Assistant `markdown` cards (with block headings, bullets, Markdown tables, safe HTML tag cleaning,
/// and live Jinja2 template evaluation) and `webpage` / `iframe` cards cleanly for Apple TV.
struct MarkdownCardView: View {
    private static let htmlTagRegex = try? NSRegularExpression(
        pattern: #"</?[a-zA-Z][a-zA-Z0-9-]*(?:\s+[^<>]*)?>"#,
        options: []
    )

    let card: LovelaceCardConfig
    @Bindable var store: AppStore

    var body: some View {
        if card.kind == .webpage {
            webpageCard
        } else {
            markdownBody
        }
    }

    private var webpageCard: some View {
        let urlText = card.content ?? card.raw["url"]?.stringValue ?? ""
        let host = URL(string: urlText)?.host ?? urlText
        let lowerURL = urlText.lowercased()
        let isImageLikeURL = lowerURL.hasSuffix(".png")
            || lowerURL.hasSuffix(".jpg")
            || lowerURL.hasSuffix(".jpeg")
            || lowerURL.hasSuffix(".gif")
            || lowerURL.hasSuffix(".webp")
            || urlText.contains("/api/camera_proxy")
            || urlText.contains("/api/image/")

        return HACardSurface(padding: isImageLikeURL ? 0 : HATVMetrics.cardPadding) {
            if isImageLikeURL {
                VStack(alignment: .leading, spacing: 0) {
                    HAAuthenticatedImageView(source: urlText, store: store) {
                        Color.white.opacity(0.05)
                    }
                    .frame(height: 240)
                    if let title = store.displayTemplateText(card.title), !title.isEmpty {
                        Text(title)
                            .font(HATypography.cardTitle)
                            .padding(12)
                    }
                }
            } else {
                HStack(spacing: 14) {
                    Circle()
                        .fill(Color.haPrimary.opacity(0.18))
                        .frame(width: 42, height: 42)
                        .overlay {
                            Image(systemName: "globe")
                                .font(.system(size: 19, weight: .semibold))
                                .foregroundStyle(Color.haPrimary)
                        }

                    VStack(alignment: .leading, spacing: 3) {
                        Text(store.displayTemplateText(card.title) ?? "Embedded Web Panel")
                            .font(HATypography.cardTitle)
                            .foregroundStyle(Color.primary)
                            .lineLimit(1)
                        Text(host.isEmpty ? "Webpage card (tvOS does not embed WebKit iframes)" : host)
                            .font(HATypography.caption)
                            .foregroundStyle(Color.secondary)
                            .lineLimit(1)
                    }

                    Spacer()
                }
            }
        }
        .haFocusableReadingSurface()
    }

    private var markdownBody: some View {
        let resolvedTitle = store.displayTemplateText(card.title)
        let resolvedBody = card.content.flatMap { raw -> String? in
            if let rendered = store.resolveTemplateText(raw) {
                return Self.stripBasicHTML(rendered)
            }
            return AppStore.containsJinjaTemplate(raw) ? "…" : Self.stripBasicHTML(raw)
        }

        return HACardSurface {
            VStack(alignment: .leading, spacing: 8) {
                if let resolvedTitle, !resolvedTitle.isEmpty {
                    Text(resolvedTitle)
                        .font(HATypography.cardTitle)
                        .foregroundStyle(Color.primary)
                }
                if let resolvedBody, !resolvedBody.isEmpty {
                    let lines = resolvedBody.components(separatedBy: .newlines)
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                            markdownLineView(line)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .haFocusableReadingSurface()
    }

    @ViewBuilder
    private func markdownLineView(_ rawLine: String) -> some View {
        let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty {
            Spacer().frame(height: 4)
        } else if Self.isMarkdownTableSeparator(trimmed) {
            Divider().overlay(Color.white.opacity(0.10))
        } else if trimmed.hasPrefix("|") && trimmed.hasSuffix("|") && trimmed.count > 2 {
            let cells = trimmed
                .dropFirst()
                .dropLast()
                .split(separator: "|", omittingEmptySubsequences: false)
                .map { String($0).trimmingCharacters(in: .whitespaces) }
            HStack(alignment: .top, spacing: 12) {
                ForEach(Array(cells.enumerated()), id: \.offset) { idx, cell in
                    inlineMarkdownText(
                        cell,
                        font: idx == 0 ? HATypography.tilePrimary : HATypography.body,
                        color: idx == 0 ? .primary : .secondary
                    )
                    .frame(maxWidth: .infinity, alignment: idx == 0 ? .leading : .trailing)
                }
            }
        } else if trimmed.hasPrefix("### ") {
            inlineMarkdownText(String(trimmed.dropFirst(4)), font: HATypography.tilePrimary, color: .primary)
        } else if trimmed.hasPrefix("## ") {
            inlineMarkdownText(String(trimmed.dropFirst(3)), font: HATypography.cardTitle, color: .primary)
        } else if trimmed.hasPrefix("# ") {
            inlineMarkdownText(String(trimmed.dropFirst(2)), font: HATypography.sectionTitle, color: .primary)
        } else if trimmed.hasPrefix("> ") {
            HStack(spacing: 10) {
                Capsule()
                    .fill(Color.haPrimary)
                    .frame(width: 3)
                inlineMarkdownText(String(trimmed.dropFirst(2)), font: HATypography.body, color: .secondary)
            }
        } else if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("•")
                    .font(HATypography.bodyMedium)
                    .foregroundStyle(Color.haAccent)
                inlineMarkdownText(String(trimmed.dropFirst(2)), font: HATypography.body, color: .secondary)
            }
        } else {
            inlineMarkdownText(rawLine, font: HATypography.body, color: .secondary)
        }
    }

    private func inlineMarkdownText(_ text: String, font: Font, color: Color) -> some View {
        Group {
            if let attributed = try? AttributedString(
                markdown: text,
                options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
            ) {
                Text(attributed)
            } else {
                Text(text)
            }
        }
        .font(font)
        .foregroundStyle(color)
        .fixedSize(horizontal: false, vertical: true)
    }

    private static func isMarkdownTableSeparator(_ line: String) -> Bool {
        guard line.contains("|") && line.contains("-") else { return false }
        return line.allSatisfy { $0 == "|" || $0 == "-" || $0 == ":" || $0.isWhitespace }
    }

    /// Strips actual HTML tags (`<b>`, `</div>`, `<ha-icon icon="...">`) without corrupting math comparisons (`< 0°C` / `> 50%`).
    static func stripBasicHTML(_ input: String) -> String {
        var cleaned = input
            .replacingOccurrences(of: "<br>", with: "\n", options: .caseInsensitive)
            .replacingOccurrences(of: "<br/>", with: "\n", options: .caseInsensitive)
            .replacingOccurrences(of: "<br />", with: "\n", options: .caseInsensitive)
            .replacingOccurrences(of: "&nbsp;", with: " ", options: .caseInsensitive)
        if let regex = htmlTagRegex {
            let range = NSRange(location: 0, length: (cleaned as NSString).length)
            cleaned = regex.stringByReplacingMatches(in: cleaned, options: [], range: range, withTemplate: "")
        }
        return cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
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
                    "content": .string("## Chalet\n- All systems **online**."),
                ],
                idPrefix: "md"
            ),
            store: AppStore()
        )
        .frame(width: 440)
    }
}
