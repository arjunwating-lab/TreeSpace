import Foundation
import Photos

enum PhotoScanner {
    enum ScanError: LocalizedError {
        case noAccess
        case sizesUnavailable

        var errorDescription: String? {
            switch self {
            case .noAccess:
                return "SpaceMap needs access to your photos. You can turn it on in Settings › Privacy & Security › Photos."
            case .sizesUnavailable:
                return "This version of iOS doesn't share photo sizes with apps."
            }
        }
    }

    static func requestAccess() async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        guard status == .authorized || status == .limited else { throw ScanError.noAccess }
    }

    /// Groups the library by kind, then by year. Call off the main thread.
    static func scan(progress send: @escaping @Sendable (ScanProgress) -> Void) throws -> ScanResult {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let assets = PHAsset.fetchAssets(with: options)

        let root = FileNode(name: "Photo Library", kind: .group)
        var kinds: [String: FileNode] = [:]
        var years: [String: FileNode] = [:]
        var progress = ScanProgress()
        progress.totalItems = assets.count
        var throttle = ProgressThrottle(send: send)
        var unreadable = 0

        for index in 0..<assets.count {
            try Task.checkCancellation()
            autoreleasepool {
                let asset = assets.object(at: index)
                let resources = PHAssetResource.assetResources(for: asset)
                let sizes = resources.compactMap(byteCount)
                if sizes.isEmpty { unreadable += 1 }
                let size = sizes.reduce(0, +)

                let kind = groupName(for: asset)
                let year = asset.creationDate.map {
                    String(Calendar.current.component(.year, from: $0))
                } ?? "No date"

                let kindNode = kinds[kind] ?? {
                    let node = FileNode(name: kind, kind: .group)
                    root.append(node)
                    kinds[kind] = node
                    return node
                }()
                let yearNode = years[kind + year] ?? {
                    let node = FileNode(name: year, kind: .group)
                    kindNode.append(node)
                    years[kind + year] = node
                    return node
                }()

                yearNode.append(FileNode(
                    name: resources.first?.originalFilename ?? "Untitled",
                    kind: .asset(asset.localIdentifier),
                    category: asset.mediaType == .video ? .video : .photo,
                    fileSize: size, allocatedSize: size,
                    modified: asset.creationDate))

                progress.items += 1
                progress.bytes += size
                progress.location = "\(kind) \(year)"
                throttle.report(progress)
            }
        }

        if assets.count > 0 && unreadable == assets.count { throw ScanError.sizesUnavailable }
        years.values.forEach { $0.totalUpChildren() }
        kinds.values.forEach { $0.totalUpChildren() }
        root.totalUpChildren()
        return ScanResult(root: root, unreadable: unreadable)
    }

    /// iOS shows its own confirmation. Returns false if the person cancels there.
    static func delete(assetIDs: [String]) async throws -> Bool {
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.deleteAssets(
                    PHAsset.fetchAssets(withLocalIdentifiers: assetIDs, options: nil))
            }
            return true
        } catch let error as PHPhotosError where error.code == .userCancelled {
            return false
        }
    }

    private static func groupName(for asset: PHAsset) -> String {
        if asset.mediaType == .video { return "Videos" }
        if asset.mediaSubtypes.contains(.photoScreenshot) { return "Screenshots" }
        if asset.mediaSubtypes.contains(.photoLive) { return "Live Photos" }
        return "Photos"
    }

    /// PhotoKit has no public size property, so this reads `fileSize` by key.
    /// The check first means a future iOS without it loses the size, not the app.
    private static func byteCount(_ resource: PHAssetResource) -> Int64? {
        guard resource.responds(to: NSSelectorFromString("fileSize")) else { return nil }
        return (resource.value(forKey: "fileSize") as? NSNumber)?.int64Value
    }
}
