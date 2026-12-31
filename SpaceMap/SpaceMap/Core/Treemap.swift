import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

struct TreemapCell {
    /// Nil for the strip that stands in for many small items.
    let node: FileNode?
    /// The direct child of the shown folder that this cell sits in.
    let topLevel: FileNode?
    let rect: CGRect
    let depth: Int
    /// True when the folder's contents are drawn inside it.
    let isSubdivided: Bool
}

enum Treemap {
    static let headerHeight: CGFloat = 16
    private static let maxChildren = 120

    static func cells(for folder: FileNode, in rect: CGRect, mode: SizeMode) -> [TreemapCell] {
        var cells: [TreemapCell] = []
        fill(folder, rect, mode, depth: 0, topLevel: nil, into: &cells)
        return cells
    }

    private static func fill(_ folder: FileNode, _ rect: CGRect, _ mode: SizeMode, depth: Int,
                             topLevel: FileNode?, into cells: inout [TreemapCell]) {
        let children = folder.sortedChildren(mode).filter { $0.size(mode) > 0 }
        let shown = children.prefix(maxChildren)
        var weights = shown.map { Double($0.size(mode)) }
        let rest = children.dropFirst(maxChildren).reduce(0.0) { $0 + Double($1.size(mode)) }
        if rest > 0 { weights.append(rest) }

        for (index, frame) in squarify(weights, in: rect).enumerated() {
            guard index < shown.count else {
                cells.append(TreemapCell(node: nil, topLevel: topLevel, rect: frame,
                                         depth: depth, isSubdivided: false))
                continue
            }
            let node = shown[index]
            let top = topLevel ?? node
            let inner = CGRect(x: frame.minX + 2, y: frame.minY + headerHeight,
                               width: frame.width - 4, height: frame.height - headerHeight - 2)
            let divide = node.isContainer && depth < 4 && inner.width > 36 && inner.height > 26
            cells.append(TreemapCell(node: node, topLevel: top, rect: frame,
                                     depth: depth, isSubdivided: divide))
            if divide { fill(node, inner, mode, depth: depth + 1, topLevel: top, into: &cells) }
        }
    }

    /// Squarified treemap (Bruls, Huizing and van Wijk): areas match the weights and
    /// tiles stay close to square. Weights must be positive and in descending order.
    static func squarify(_ weights: [Double], in rect: CGRect) -> [CGRect] {
        let total = weights.reduce(0, +)
        guard total > 0, rect.width > 0, rect.height > 0 else {
            return weights.map { _ in CGRect(x: rect.minX, y: rect.minY, width: 0, height: 0) }
        }
        let scale = Double(rect.width) * Double(rect.height) / total
        let areas = weights.map { $0 * scale }
        var result: [CGRect] = []
        result.reserveCapacity(weights.count)

        var x = Double(rect.minX), y = Double(rect.minY)
        var width = Double(rect.width), height = Double(rect.height)
        var start = 0

        while start < areas.count {
            let side = max(min(width, height), 1e-9)
            var end = start + 1
            var sum = areas[start]
            var worst = worstRatio(largest: areas[start], smallest: areas[start], sum: sum, side: side)
            while end < areas.count {
                let newSum = sum + areas[end]
                let ratio = worstRatio(largest: areas[start], smallest: areas[end], sum: newSum, side: side)
                if ratio > worst { break }
                worst = ratio
                sum = newSum
                end += 1
            }

            let thickness = sum / side
            var offset = 0.0
            for area in areas[start..<end] {
                let length = area / max(thickness, 1e-9)
                result.append(width >= height
                    ? CGRect(x: x, y: y + offset, width: thickness, height: length)
                    : CGRect(x: x + offset, y: y, width: length, height: thickness))
                offset += length
            }
            if width >= height {
                x += thickness
                width = max(width - thickness, 0)
            } else {
                y += thickness
                height = max(height - thickness, 0)
            }
            start = end
        }
        return result
    }

    private static func worstRatio(largest: Double, smallest: Double, sum: Double, side: Double) -> Double {
        let side2 = side * side, sum2 = sum * sum
        return max(side2 * largest / sum2, sum2 / (side2 * max(smallest, 1e-12)))
    }
}
