import Foundation

struct CategoryTotal: Identifiable {
    let category: FileCategory
    var size: Int64
    var count: Int
    var id: String { category.id }
}

enum Report {
    static func categoryTotals(_ root: FileNode, mode: SizeMode) -> [CategoryTotal] {
        var totals: [FileCategory: CategoryTotal] = [:]
        root.visit { node in
            guard !node.isContainer else { return }
            totals[node.category, default: CategoryTotal(category: node.category, size: 0, count: 0)].size += node.size(mode)
            totals[node.category]?.count += 1
        }
        return totals.values.sorted { ($0.size, $0.category.title) > ($1.size, $1.category.title) }
    }

    static func largestFiles(_ root: FileNode, mode: SizeMode, category: FileCategory? = nil,
                             limit: Int = 200) -> [FileNode] {
        var files: [FileNode] = []
        root.visit { node in
            guard !node.isContainer, node.size(mode) > 0 else { return }
            if let category, node.category != category { return }
            files.append(node)
        }
        return Array(files.sorted { $0.size(mode) > $1.size(mode) }.prefix(limit))
    }

    static func csv(_ root: FileNode) -> String {
        var csv = "Path,Type,On device (bytes),File size (bytes),Files,Modified\r\n"
        let dates = ISO8601DateFormatter()
        root.visit { node in
            let path = "\"" + node.displayPath.replacingOccurrences(of: "\"", with: "\"\"") + "\""
            let type = node.isContainer ? "Folder" : node.category.title
            let date = node.modified.map(dates.string(from:)) ?? ""
            csv += "\(path),\(type),\(node.allocatedSize),\(node.fileSize),\(node.fileCount),\(date)\r\n"
        }
        return csv
    }
}
