import SwiftUI

struct ScanView: View {
    @EnvironmentObject private var folders: SavedFolders
    @StateObject private var session: ScanSession
    @State private var tab = ResultTab.folders
    @Binding private var path: NavigationPath

    enum ResultTab: String, CaseIterable, Identifiable {
        case folders = "Folders"
        case largest = "Largest"
        case types = "Types"
        var id: String { rawValue }
    }

    init(target: ScanTarget, path: Binding<NavigationPath>) {
        _path = path
        _session = StateObject(wrappedValue: ScanSession(target: target))
    }

    var body: some View {
        content
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: FileNode.self) { node in
                NodeListView(session: session, path: $path, title: node.name, source: .folder(node))
            }
            .navigationDestination(for: FileCategory.self) { category in
                if case .finished(let root) = session.phase {
                    NodeListView(session: session, path: $path, title: category.title,
                                 source: .largest(root, category))
                }
            }
            .onAppear {
                if case .idle = session.phase { session.start(folders: folders) }
            }
            .onDisappear { session.cancel() }
    }

    private var title: String {
        switch session.target {
        case .folder(let folder): return folder.name
        case .photos: return "Photo Library"
        }
    }

    @ViewBuilder private var content: some View {
        switch session.phase {
        case .idle:
            Color.clear
        case .scanning(let progress):
            ScanningView(progress: progress)
        case .failed(let message):
            ContentUnavailableView {
                Label("Couldn't scan", systemImage: "exclamationmark.triangle")
            } description: {
                Text(message)
            } actions: {
                Button("Try again") { session.start(folders: folders) }
                    .buttonStyle(.borderedProminent)
            }
        case .finished(let root):
            VStack(spacing: 0) {
                Picker("View", selection: $tab) {
                    ForEach(ResultTab.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.vertical, 8)

                switch tab {
                case .folders:
                    NodeListView(session: session, path: $path, title: title, source: .folder(root),
                                 rescan: { session.start(folders: folders) })
                case .largest:
                    NodeListView(session: session, path: $path, title: title, source: .largest(root, nil),
                                 rescan: { session.start(folders: folders) })
                case .types:
                    TypesView(session: session, root: root)
                }
            }
        }
    }
}

private struct ScanningView: View {
    let progress: ScanProgress

    var body: some View {
        VStack(spacing: 14) {
            if let total = progress.totalItems, total > 0 {
                ProgressView(value: Double(progress.items), total: Double(total))
                    .frame(maxWidth: 240)
            } else {
                ProgressView().controlSize(.large)
            }
            Text(progress.bytes.formattedBytes)
                .font(.title2.bold())
                .monospacedDigit()
            Text("\(progress.items.formatted()) items scanned")
                .monospacedDigit()
                .foregroundStyle(.secondary)
            Text(progress.location)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct TypesView: View {
    @ObservedObject var session: ScanSession
    let root: FileNode

    var body: some View {
        let totals = session.categoryTotals(root)
        let whole = root.size(session.mode)
        List {
            if totals.isEmpty {
                Text("No files here.").foregroundStyle(.secondary)
            }
            ForEach(totals) { total in
                NavigationLink(value: total.category) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Image(systemName: total.category.symbol)
                                .foregroundStyle(total.category.color)
                                .frame(width: 26)
                            Text(total.category.title)
                            Spacer()
                            Text(total.size.formattedBytes).monospacedDigit()
                        }
                        ShareBar(fraction: whole > 0 ? Double(total.size) / Double(whole) : 0,
                                 color: total.category.color)
                        Text("\(percentText(total.size, of: whole)) · \(total.count.formatted()) items")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }
}
