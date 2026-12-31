import QuickLook
import SwiftUI

/// The main results list: one folder's contents, or the largest files.
struct NodeListView: View {
    enum Source {
        case folder(FileNode)
        case largest(FileNode, FileCategory?)
    }

    @ObservedObject var session: ScanSession
    @Binding var path: NavigationPath
    let title: String
    let source: Source
    var rescan: (() -> Void)?

    @State private var editMode = EditMode.inactive
    @State private var selection = Set<FileNode.ID>()
    @State private var pendingDelete: [FileNode] = []
    @State private var previewURL: URL?
    @State private var previewAsset: FileNode?
    @State private var export: ExportedFile?
    @State private var exportError: String?

    var body: some View {
        let nodes = self.nodes
        List(selection: $selection) {
            if case .folder(let folder) = source, folder.size(session.mode) > 0 {
                Section {
                    TreemapView(folder: folder, mode: session.mode, onSelect: open)
                        .frame(height: 260)
                        .listRowInsets(EdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 6))
                        .selectionDisabled()
                } footer: {
                    Text(summary(folder))
                }
            }

            Section {
                if nodes.isEmpty {
                    Text("Nothing here takes up space.").foregroundStyle(.secondary)
                }
                ForEach(nodes) { node in
                    row(node)
                        .swipeActions {
                            if canDelete(node) {
                                // No destructive role: it would hide the row before the person confirms.
                                Button("Delete") { requestDelete([node]) }.tint(.red)
                            }
                        }
                        .contextMenu { menu(node) }
                }
            }
        }
        .environment(\.editMode, $editMode)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar(nodes) }
        .quickLookPreview($previewURL)
        .sheet(item: $previewAsset) { AssetPreview(node: $0) }
        .sheet(item: $export) { ShareSheet(url: $0.url) }
        .confirmationDialog(deleteTitle, isPresented: isPresent(!pendingDelete.isEmpty) { pendingDelete = [] },
                            titleVisibility: .visible) {
            Button("Delete", role: .destructive) { [pendingDelete] in delete(pendingDelete) }
        } message: {
            Text("This removes them from your device and any service the folder syncs with. It can't be undone.")
        }
        .alert("Some items weren't deleted", isPresented: isPresent(session.deleteError != nil) { session.deleteError = nil }) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(session.deleteError ?? "")
        }
        .alert("Couldn't export", isPresented: isPresent(exportError != nil) { exportError = nil }) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(exportError ?? "")
        }
        .disabled(session.isDeleting)
    }

    // MARK: Contents

    private var nodes: [FileNode] {
        switch source {
        case .folder(let folder): return folder.sortedChildren(session.mode)
        case .largest(let root, let category):
            return session.largestFiles(root, category: category)
        }
    }

    /// What each row's percentage is measured against.
    private var whole: Int64 {
        switch source {
        case .folder(let node), .largest(let node, _): return node.size(session.mode)
        }
    }

    private func summary(_ folder: FileNode) -> String {
        var text = "\(folder.size(session.mode).formattedBytes) in \(folder.fileCount.formatted()) items."
        if session.isPhotoLibrary {
            text += " Sizes are for the originals, which may be in iCloud rather than on this device."
        }
        if session.unreadable > 0 && folder.parent == nil {
            text += " \(session.unreadable.formatted()) items couldn't be read and aren't counted."
        }
        return text
    }

    @ViewBuilder private func row(_ node: FileNode) -> some View {
        let label = NodeRow(node: node, mode: session.mode, whole: whole, showsPath: isLargest)
        if node.isContainer {
            NavigationLink(value: node) { label }
                .selectionDisabled(!canDelete(node))
        } else if editMode.isEditing {
            label
        } else {
            Button { open(node) } label: { label }
                .buttonStyle(.plain)
        }
    }

    private var isLargest: Bool {
        if case .largest = source { return true }
        return false
    }

    @ViewBuilder private func menu(_ node: FileNode) -> some View {
        Button { open(node) } label: { Label("Open", systemImage: "eye") }
        if !node.isContainer, let url = node.url {
            ShareLink(item: url)
        }
        if canDelete(node) {
            Button(role: .destructive) { requestDelete([node]) } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    @ToolbarContentBuilder private func toolbar(_ nodes: [FileNode]) -> some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            if editMode.isEditing {
                Button("Done") { stopSelecting() }
            } else {
                Menu {
                    Button { editMode = .active } label: { Label("Select", systemImage: "checkmark.circle") }
                    if !session.isPhotoLibrary {
                        Picker("Measure", selection: $session.mode) {
                            ForEach(SizeMode.allCases) { Text($0.title).tag($0) }
                        }
                    }
                    Button(action: exportCSV) { Label("Export as CSV", systemImage: "square.and.arrow.up") }
                    if let rescan {
                        Button(action: rescan) { Label("Scan again", systemImage: "arrow.clockwise") }
                    }
                } label: {
                    Label("More", systemImage: "ellipsis.circle")
                }
            }
        }
        if editMode.isEditing {
            ToolbarItem(placement: .bottomBar) {
                let chosen = nodes.filter { selection.contains($0.id) && canDelete($0) }
                let size = chosen.reduce(Int64(0)) { $0 + $1.size(session.mode) }
                Button(chosen.isEmpty ? "Select items to delete"
                       : "Delete \(chosen.count) (\(size.formattedBytes))", role: .destructive) {
                    requestDelete(chosen)
                }
                .disabled(chosen.isEmpty)
            }
        }
    }

    // MARK: Actions

    private func open(_ node: FileNode) {
        if node.isContainer {
            path.append(node)
        } else if node.assetID != nil {
            previewAsset = node
        } else {
            previewURL = node.url
        }
    }

    /// "Videos" or "2025" aren't real folders, so only the photos inside can go.
    private func canDelete(_ node: FileNode) -> Bool {
        if case .group = node.kind { return false }
        return true
    }

    private func requestDelete(_ nodes: [FileNode]) {
        // iOS always asks before photos are deleted, so don't ask twice.
        if session.isPhotoLibrary { delete(nodes) } else { pendingDelete = nodes }
    }

    private func delete(_ nodes: [FileNode]) {
        Task {
            await session.delete(nodes)
            stopSelecting()
        }
    }

    private func stopSelecting() {
        editMode = .inactive
        selection = []
    }

    private var deleteTitle: String {
        let size = pendingDelete.reduce(Int64(0)) { $0 + $1.size(session.mode) }.formattedBytes
        if pendingDelete.count == 1, let node = pendingDelete.first {
            return node.isContainer
                ? "Delete “\(node.name)” and the \(node.fileCount.formatted()) files in it (\(size))?"
                : "Delete “\(node.name)” (\(size))?"
        }
        return "Delete \(pendingDelete.count) items (\(size))?"
    }

    private func exportCSV() {
        let root: FileNode
        switch source {
        case .folder(let node), .largest(let node, _): root = node
        }
        do {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("SpaceMap report.csv")
            // The byte order mark makes Excel read accented and non-Latin names correctly.
            try Data(("\u{FEFF}" + Report.csv(root)).utf8).write(to: url, options: .atomic)
            export = ExportedFile(url: url)
        } catch {
            exportError = error.localizedDescription
        }
    }

    private func isPresent(_ shown: Bool, dismiss: @escaping () -> Void) -> Binding<Bool> {
        Binding(get: { shown }, set: { if !$0 { dismiss() } })
    }
}

private struct NodeRow: View {
    let node: FileNode
    let mode: SizeMode
    let whole: Int64
    let showsPath: Bool

    var body: some View {
        let size = node.size(mode)
        HStack(spacing: 12) {
            if let id = node.assetID {
                AssetThumbnail(assetID: id, side: 40)
            } else {
                Image(systemName: node.isContainer ? "folder.fill" : node.category.symbol)
                    .foregroundStyle(node.isContainer ? Color.secondary : node.category.color)
                    .frame(width: 26)
            }
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline) {
                    Text(node.name).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 8)
                    Text(size.formattedBytes).monospacedDigit()
                }
                ShareBar(fraction: whole > 0 ? Double(size) / Double(whole) : 0,
                         color: node.isContainer ? Color.secondary : node.category.color)
                Text(detail(size))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func detail(_ size: Int64) -> String {
        var parts = [percentText(size, of: whole)]
        if node.isContainer {
            parts.append("\(node.fileCount.formatted()) items")
        } else if let date = node.modified {
            parts.append(date.formatted(date: .abbreviated, time: .omitted))
        }
        if showsPath, let parent = node.parent { parts.append(parent.displayPath) }
        return parts.joined(separator: " · ")
    }
}
