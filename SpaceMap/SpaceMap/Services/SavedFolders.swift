import Foundation
import SwiftUI

struct SavedFolder: Codable, Identifiable, Hashable {
    let id: UUID
    let name: String
    var bookmark: Data
}

/// Keeps a folder readable for as long as this object is alive.
final class FolderAccess: Sendable {
    let url: URL
    private let started: Bool

    init(_ url: URL) {
        self.url = url
        started = url.startAccessingSecurityScopedResource()
    }

    deinit {
        if started { url.stopAccessingSecurityScopedResource() }
    }
}

/// Remembers the folders the person picked, so they only pick each one once.
@MainActor
final class SavedFolders: ObservableObject {
    @Published private(set) var folders: [SavedFolder] = []
    private let key = "savedFolders"

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode([SavedFolder].self, from: data) {
            folders = saved
        }
    }

    func add(_ url: URL) throws -> SavedFolder {
        if let existing = folders.first(where: { resolvedPath($0) == url.standardizedFileURL.path }) {
            return existing
        }
        let access = FolderAccess(url)
        let bookmark = try access.url.bookmarkData()
        let folder = SavedFolder(id: UUID(), name: Self.displayName(url), bookmark: bookmark)
        folders.append(folder)
        save()
        return folder
    }

    func remove(at offsets: IndexSet) {
        folders.remove(atOffsets: offsets)
        save()
    }

    func open(_ folder: SavedFolder) throws -> FolderAccess {
        var stale = false
        let url = try URL(resolvingBookmarkData: folder.bookmark, bookmarkDataIsStale: &stale)
        let access = FolderAccess(url)
        if stale, let fresh = try? url.bookmarkData(),
           let index = folders.firstIndex(where: { $0.id == folder.id }) {
            folders[index].bookmark = fresh
            save()
        }
        return access
    }

    private func resolvedPath(_ folder: SavedFolder) -> String? {
        var stale = false
        return try? URL(resolvingBookmarkData: folder.bookmark, bookmarkDataIsStale: &stale)
            .standardizedFileURL.path
    }

    private static func displayName(_ url: URL) -> String {
        let name = (try? url.resourceValues(forKeys: [.localizedNameKey]))?.localizedName
        return name ?? url.lastPathComponent
    }

    private func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(folders), forKey: key)
    }
}
