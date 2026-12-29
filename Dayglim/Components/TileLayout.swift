import SwiftUI

/// Lays out stat tiles in a single row when they all fit at `minTileWidth`, otherwise in rows
/// of two. Tiles share the row's width equally and stretch to the tallest tile in their row.
struct TileLayout: Layout {
    var minTileWidth: CGFloat = 180
    var spacing: CGFloat = DS.Spacing.l

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? minTileWidth * CGFloat(max(subviews.count, 1))
        let heights = rowHeights(width: width, subviews: subviews)
        let total = heights.reduce(0, +) + spacing * CGFloat(max(heights.count - 1, 0))
        return CGSize(width: width, height: total)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let columns = columnCount(width: bounds.width, count: subviews.count)
        let tileWidth = tileWidth(bounds.width, columns: columns)
        let heights = rowHeights(width: bounds.width, subviews: subviews)
        var y = bounds.minY
        for (row, height) in heights.enumerated() {
            let start = row * columns
            for index in start..<min(start + columns, subviews.count) {
                let x = bounds.minX + CGFloat(index - start) * (tileWidth + spacing)
                subviews[index].place(at: CGPoint(x: x, y: y), anchor: .topLeading,
                                      proposal: ProposedViewSize(width: tileWidth, height: height))
            }
            y += height + spacing
        }
    }

    private func columnCount(width: CGFloat, count: Int) -> Int {
        guard count > 1 else { return 1 }
        let fitsAll = width >= minTileWidth * CGFloat(count) + spacing * CGFloat(count - 1)
        return fitsAll ? count : 2
    }

    private func tileWidth(_ width: CGFloat, columns: Int) -> CGFloat {
        max((width - spacing * CGFloat(columns - 1)) / CGFloat(columns), 0)
    }

    private func rowHeights(width: CGFloat, subviews: Subviews) -> [CGFloat] {
        let columns = columnCount(width: width, count: subviews.count)
        let tileWidth = tileWidth(width, columns: columns)
        return stride(from: 0, to: subviews.count, by: columns).map { start in
            (start..<min(start + columns, subviews.count))
                .map { subviews[$0].sizeThatFits(ProposedViewSize(width: tileWidth, height: nil)).height }
                .max() ?? 0
        }
    }
}
