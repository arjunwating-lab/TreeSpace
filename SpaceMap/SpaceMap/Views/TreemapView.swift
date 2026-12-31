import SwiftUI

/// Nested tiles sized by space used. Tap one to open that item.
struct TreemapView: View {
    let folder: FileNode
    let mode: SizeMode
    let onSelect: (FileNode) -> Void

    var body: some View {
        GeometryReader { geometry in
            let cells = Treemap.cells(for: folder, in: CGRect(origin: .zero, size: geometry.size), mode: mode)
            Canvas { context, _ in
                for cell in cells { draw(cell, in: &context) }
            }
            .contentShape(Rectangle())
            .onTapGesture(coordinateSpace: .local) { point in
                if let hit = cells.last(where: { $0.rect.contains(point) })?.topLevel {
                    onSelect(hit)
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Map of \(folder.name). The list below has the same items.")
    }

    private func draw(_ cell: TreemapCell, in context: inout GraphicsContext) {
        // The 1-point inset on each side leaves a visible gap between tiles.
        let gap = min(1, cell.rect.width / 4, cell.rect.height / 4)
        let rect = cell.rect.insetBy(dx: gap, dy: gap)
        guard rect.width > 0.5, rect.height > 0.5 else { return }

        let isFile = cell.node.map { !$0.isContainer } ?? false
        let category = cell.node?.category ?? .other
        let fill = isFile ? category.color : Color.folderFill
        let shape = Path(roundedRect: rect, cornerRadius: min(4, rect.width / 4, rect.height / 4))
        context.fill(shape, with: .color(fill))
        if !isFile {
            // Keeps folders inside folders apart, since they share one fill.
            context.stroke(shape, with: .color(Color.secondary.opacity(0.35)), lineWidth: 0.5)
        }

        guard let node = cell.node, rect.width > 44, rect.height > 14 else { return }
        var clipped = context
        clipped.clip(to: Path(rect.insetBy(dx: 3, dy: 0)))
        let ink = isFile ? category.labelColor : Color.primary
        clipped.draw(Text(node.name).font(.system(size: 10, weight: .medium)).foregroundColor(ink),
                     at: CGPoint(x: rect.minX + 4, y: rect.minY + 2), anchor: .topLeading)
        if !cell.isSubdivided && rect.height > 30 {
            clipped.draw(Text(node.size(mode).formattedBytes).font(.system(size: 10)).foregroundColor(ink),
                         at: CGPoint(x: rect.minX + 4, y: rect.minY + 15), anchor: .topLeading)
        }
    }
}
