import Foundation

/// Pure layout algorithms reproducing Home Assistant's `hui-sections-view`, `hui-grid-section` (12-column),
/// and `hui-masonry-view` (height-balanced columns) layouts natively on tvOS.
public enum LovelaceLayoutEngine {
    public struct SectionRowItem: Identifiable, Equatable, Sendable {
        public let section: LovelaceSectionConfig
        public let span: Int
        public var id: String { section.id }
    }

    public struct CardRowItem: Identifiable, Equatable, Sendable {
        public let card: LovelaceCardConfig
        public let columns: Int // 1...12
        public var id: String { card.id }
    }

    /// Packs Lovelace sections into horizontal multi-column rows respecting `maxColumns` and each section's `columnSpan`.
    public static func packSectionRows(
        sections: [LovelaceSectionConfig],
        maxColumns: Int
    ) -> [[SectionRowItem]] {
        let clampedMax = max(1, min(maxColumns, 4))
        var rows: [[SectionRowItem]] = []
        var currentRow: [SectionRowItem] = []
        var usedColumns = 0

        for section in sections {
            let span = max(1, min(section.columnSpan, clampedMax))
            if usedColumns + span > clampedMax, !currentRow.isEmpty {
                rows.append(currentRow)
                currentRow = []
                usedColumns = 0
            }
            currentRow.append(SectionRowItem(section: section, span: span))
            usedColumns += span
            if usedColumns >= clampedMax {
                rows.append(currentRow)
                currentRow = []
                usedColumns = 0
            }
        }

        if !currentRow.isEmpty {
            rows.append(currentRow)
        }
        return rows
    }

    /// Packs cards inside a single Home Assistant section using HA's 12-column grid (`hui-grid-section.ts`).
    /// For example, two `tile` cards (`columns == 6` each) sit side-by-side `[6, 6]`, while a `heading` or `entities` card (`12`) spans full width.
    public static func packSectionCardRows(cards: [LovelaceCardConfig]) -> [[CardRowItem]] {
        var rows: [[CardRowItem]] = []
        var currentRow: [CardRowItem] = []
        var usedColumns = 0

        for card in cards {
            let cols = max(1, min(card.sectionColumns, 12))
            if usedColumns + cols > 12, !currentRow.isEmpty {
                rows.append(currentRow)
                currentRow = []
                usedColumns = 0
            }
            currentRow.append(CardRowItem(card: card, columns: cols))
            usedColumns += cols
            if usedColumns >= 12 {
                rows.append(currentRow)
                currentRow = []
                usedColumns = 0
            }
        }

        if !currentRow.isEmpty {
            rows.append(currentRow)
        }
        return rows
    }

    /// Exact port of Home Assistant's `hui-masonry-view.ts` `getColumnIndex` algorithm:
    /// Distributes cards into `columnCount` vertical columns, preferring the first column with `< 5` height units,
    /// otherwise the shortest column so far.
    public static func distributeMasonryColumns(
        cards: [LovelaceCardConfig],
        columnCount: Int
    ) -> [[LovelaceCardConfig]] {
        let count = max(1, min(columnCount, max(1, cards.count)))
        var columns = Array(repeating: [LovelaceCardConfig](), count: count)
        var columnSizes = Array(repeating: 0, count: count)

        for card in cards {
            let cardSize = max(1, card.kind.estimatedMasonrySize + (card.entities.count / 3))
            var targetIndex = 0
            var foundUnderFive = false

            for idx in 0..<count {
                if columnSizes[idx] < 5 {
                    targetIndex = idx
                    foundUnderFive = true
                    break
                }
            }

            if !foundUnderFive {
                for idx in 1..<count where columnSizes[idx] < columnSizes[targetIndex] {
                    targetIndex = idx
                }
            }

            columns[targetIndex].append(card)
            columnSizes[targetIndex] += cardSize
        }

        return columns.filter { !$0.isEmpty }
    }
}
