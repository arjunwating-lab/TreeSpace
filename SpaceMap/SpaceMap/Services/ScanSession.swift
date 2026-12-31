import Foundation
import SwiftUI

enum ScanTarget: Hashable {
    case folder(SavedFolder)
    case photos
}

/// Runs one scan and owns its result.
@MainActor
final class ScanSession: ObservableObject {
    enum Phase {
        case idle
        case scanning(ScanProgress)
        case finished(FileNode)
        case failed(String)
    }

    let target: ScanTarget
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var unreadable = 0
    /// Goes up whenever the tree changes, so views know to redraw.
    @Published private(set) var revision = 0
    @Published private(set) var isDeleting = false
    @Published var mode: SizeMode = .onDevice
    @Published var deleteError: String?

    private var access: FolderAccess?
    private var task: Task<Void, Never>?

    /// Walking a big tree is slow, so results are kept until the tree or measure changes.
    private struct CacheKey: Equatable {
        let revision: Int
        let mode: SizeMode
    }
    private var cacheKey: CacheKey?
    private var largestCache: [FileCategory?: [FileNode]] = [:]
    private var totalsCache: [CategoryTotal]?

    init(target: ScanTarget) { self.target = target }

    var isPhotoLibrary: Bool { target == .photos }

    func start(folders: SavedFolders) {
        task?.cancel()
        unreadable = 0
        phase = .scanning(ScanProgress())
        task = Task { [weak self] in
            do {
                guard let result = try await self?.runScan(folders: folders) else { return }
                try Task.checkCancellation()
                self?.unreadable = result.unreadable
                self?.revision += 1
                self?.phase = .finished(result.root)
            } catch is CancellationError {
                // Cancelled on purpose; whoever cancelled has set the next phase.
            } catch {
                if !Task.isCancelled { self?.phase = .failed(error.localizedDescription) }
            }
        }
    }

    func cancel() {
        guard case .scanning = phase else { return }
        task?.cancel()
        phase = .idle
    }

    private func runScan(folders: SavedFolders) async throws -> ScanResult {
        let report: @Sendable (ScanProgress) -> Void = { [weak self] progress in
            Task { @MainActor in self?.update(progress) }
        }
        let work: Task<ScanResult, Error>
        switch target {
        case .folder(let folder):
            let access = try folders.open(folder)
            self.access = access
            work = Task.detached(priority: .userInitiated) {
                try FolderScanner.scan(access.url, name: folder.name, progress: report)
            }
        case .photos:
            try await PhotoScanner.requestAccess()
            work = Task.detached(priority: .userInitiated) {
                try PhotoScanner.scan(progress: report)
            }
        }
        return try await withTaskCancellationHandler {
            try await work.value
        } onCancel: {
            work.cancel()
        }
    }

    private func update(_ progress: ScanProgress) {
        if case .scanning(let current) = phase, progress.items >= current.items {
            phase = .scanning(progress)
        }
    }

    func largestFiles(_ root: FileNode, category: FileCategory?) -> [FileNode] {
        refreshCacheKey()
        if let cached = largestCache[category] { return cached }
        let files = Report.largestFiles(root, mode: mode, category: category)
        largestCache[category] = files
        return files
    }

    func categoryTotals(_ root: FileNode) -> [CategoryTotal] {
        refreshCacheKey()
        if let totalsCache { return totalsCache }
        let totals = Report.categoryTotals(root, mode: mode)
        totalsCache = totals
        return totals
    }

    private func refreshCacheKey() {
        let key = CacheKey(revision: revision, mode: mode)
        guard key != cacheKey else { return }
        cacheKey = key
        largestCache = [:]
        totalsCache = nil
    }

    func delete(_ nodes: [FileNode]) async {
        guard !isDeleting, !nodes.isEmpty else { return }
        isDeleting = true
        defer { isDeleting = false }

        let assets = nodes.filter { $0.assetID != nil }
        if !assets.isEmpty {
            do {
                if try await PhotoScanner.delete(assetIDs: assets.compactMap(\.assetID)) {
                    assets.forEach { $0.detach() }
                }
            } catch {
                deleteError = error.localizedDescription
            }
        }

        // The scan's own root has no parent and is never deleted.
        let files = nodes.filter { $0.assetID == nil && $0.parent != nil }
        var failures: [String] = []
        for node in files {
            guard let url = node.url else { continue }
            do {
                try await Task.detached { try FileManager.default.removeItem(at: url) }.value
                node.detach()
            } catch {
                failures.append("\(node.name): \(error.localizedDescription)")
            }
        }
        if !failures.isEmpty { deleteError = failures.prefix(3).joined(separator: "\n") }
        revision += 1
    }
}
