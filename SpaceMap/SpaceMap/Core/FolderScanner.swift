import Foundation

struct ScanProgress: Sendable {
    var items = 0
    var bytes: Int64 = 0
    /// Known only for photo library scans.
    var totalItems: Int?
    var location = ""
}

struct ScanResult: Sendable {
    let root: FileNode
    /// Items that could not be read, so their size is missing from the totals.
    let unreadable: Int
}

/// Passes on progress a few times a second instead of once per file.
struct ProgressThrottle {
    private var last = Date.distantPast
    let send: @Sendable (ScanProgress) -> Void

    init(send: @escaping @Sendable (ScanProgress) -> Void) { self.send = send }

    mutating func report(_ progress: ScanProgress) {
        let now = Date()
        guard now.timeIntervalSince(last) > 0.12 else { return }
        last = now
        send(progress)
    }
}

enum FolderScanner {
    private static let keys: [URLResourceKey] = [
        .isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey,
        .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .contentModificationDateKey,
    ]

    /// Reads sizes only; file contents are never opened. Call off the main thread.
    static func scan(_ rootURL: URL, name: String,
                     progress send: @escaping @Sendable (ScanProgress) -> Void) throws -> ScanResult {
        let root = FileNode(name: name, kind: .folder, rootURL: rootURL)
        var folders: [(node: FileNode, url: URL)] = [(root, rootURL)]
        var progress = ScanProgress()
        var throttle = ProgressThrottle(send: send)
        var unreadable = 0
        var next = 0

        while next < folders.count {
            try Task.checkCancellation()
            let (folder, url) = folders[next]
            next += 1
            progress.location = folder.name

            try pooled {
                let contents: [URL]
                do {
                    contents = try FileManager.default.contentsOfDirectory(
                        at: url, includingPropertiesForKeys: keys, options: [])
                } catch {
                    if folder === root { throw error }
                    unreadable += 1
                    return
                }
                for (index, item) in contents.enumerated() {
                    if index % 256 == 255 { try Task.checkCancellation() }
                    guard let values = try? item.resourceValues(forKeys: Set(keys)) else {
                        unreadable += 1
                        continue
                    }
                    // Following links could count a file twice or loop forever.
                    if values.isSymbolicLink == true { continue }

                    let itemName = item.lastPathComponent
                    if values.isDirectory == true {
                        let child = FileNode(name: itemName, kind: .folder,
                                             modified: values.contentModificationDate)
                        folder.append(child)
                        folders.append((child, item))
                    } else {
                        let size = Int64(values.fileSize ?? 0)
                        let allocated = values.totalFileAllocatedSize ?? values.fileAllocatedSize
                        let child = FileNode(name: itemName, kind: .file,
                                             category: FileCategory(fileName: itemName),
                                             fileSize: size,
                                             allocatedSize: allocated.map(Int64.init) ?? size,
                                             modified: values.contentModificationDate)
                        folder.append(child)
                        progress.items += 1
                        progress.bytes += child.allocatedSize
                        throttle.report(progress)
                    }
                }
            }
        }

        // Parents always come before their subfolders, so go backwards.
        for (node, _) in folders.reversed() { node.totalUpChildren() }
        return ScanResult(root: root, unreadable: unreadable)
    }

    private static func pooled(_ body: () throws -> Void) rethrows {
        #if canImport(ObjectiveC)
        try autoreleasepool(invoking: body)
        #else
        try body()
        #endif
    }
}
