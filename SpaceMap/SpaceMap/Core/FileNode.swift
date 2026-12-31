import Foundation

/// Which number to rank by.
enum SizeMode: String, CaseIterable, Identifiable {
    /// Space actually taken up on this device. Cloud-only files count as zero.
    case onDevice
    /// The full size of the file, wherever it is stored.
    case fileSize

    var id: String { rawValue }
    var title: String { self == .onDevice ? "On device" : "File size" }
}

/// One file, folder or photo library item in a finished scan.
///
/// Built on a background thread, then only touched from the main actor.
final class FileNode: Identifiable, Hashable, @unchecked Sendable {
    enum Kind {
        case folder
        case file
        /// A made-up folder, such as "Videos" or "2025" in a photo library scan.
        case group
        /// A photo or video, by its PHAsset local identifier.
        case asset(String)
    }

    let name: String
    let kind: Kind
    let category: FileCategory
    let modified: Date?
    private let rootURL: URL?

    fileprivate(set) var fileSize: Int64
    fileprivate(set) var allocatedSize: Int64
    fileprivate(set) var fileCount: Int
    private(set) var children: [FileNode] = []
    private(set) weak var parent: FileNode?

    init(name: String, kind: Kind, category: FileCategory = .other, rootURL: URL? = nil,
         fileSize: Int64 = 0, allocatedSize: Int64 = 0, modified: Date? = nil) {
        self.name = name
        self.kind = kind
        self.category = category
        self.rootURL = rootURL
        self.fileSize = fileSize
        self.allocatedSize = allocatedSize
        self.modified = modified
        switch kind {
        case .file, .asset: fileCount = 1
        case .folder, .group: fileCount = 0
        }
    }

    var isContainer: Bool {
        switch kind {
        case .folder, .group: return true
        case .file, .asset: return false
        }
    }

    var assetID: String? {
        if case .asset(let id) = kind { return id }
        return nil
    }

    /// Paths are rebuilt from the parents, which keeps big scans light on memory.
    var url: URL? {
        if let rootURL { return rootURL }
        switch kind {
        case .group, .asset: return nil
        case .folder: return parent?.url?.appendingPathComponent(name, isDirectory: true)
        case .file: return parent?.url?.appendingPathComponent(name, isDirectory: false)
        }
    }

    var displayPath: String {
        var parts = [name]
        var current = parent
        while let node = current {
            parts.append(node.name)
            current = node.parent
        }
        return parts.reversed().joined(separator: "/")
    }

    func size(_ mode: SizeMode) -> Int64 {
        mode == .onDevice ? allocatedSize : fileSize
    }

    func sortedChildren(_ mode: SizeMode) -> [FileNode] {
        children.sorted {
            let a = $0.size(mode), b = $1.size(mode)
            return a == b ? $0.name.localizedStandardCompare($1.name) == .orderedAscending : a > b
        }
    }

    func append(_ child: FileNode) {
        child.parent = self
        children.append(child)
    }

    /// Adds up the direct children. Call on the deepest folders first.
    func totalUpChildren() {
        fileSize = children.reduce(0) { $0 + $1.fileSize }
        allocatedSize = children.reduce(0) { $0 + $1.allocatedSize }
        fileCount = children.reduce(0) { $0 + $1.fileCount }
    }

    /// Takes the node out of the tree and corrects every folder above it.
    func detach() {
        guard let parent else { return }
        parent.children.removeAll { $0 === self }
        var current: FileNode? = parent
        while let node = current {
            node.fileSize -= fileSize
            node.allocatedSize -= allocatedSize
            node.fileCount -= fileCount
            current = node.parent
        }
        self.parent = nil
    }

    /// Visits this node and everything below it.
    func visit(_ body: (FileNode) -> Void) {
        var stack = [self]
        while let node = stack.popLast() {
            body(node)
            stack.append(contentsOf: node.children)
        }
    }

    static func == (lhs: FileNode, rhs: FileNode) -> Bool { lhs === rhs }
    func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}
