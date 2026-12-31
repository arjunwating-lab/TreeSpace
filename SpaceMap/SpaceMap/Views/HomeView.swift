import SwiftUI
import UniformTypeIdentifiers

struct HomeView: View {
    @EnvironmentObject private var folders: SavedFolders
    @Environment(\.scenePhase) private var scenePhase
    @State private var path = NavigationPath()
    @State private var isPicking = false
    @State private var pickError: String?
    @State private var storage = DeviceStorage.current()

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if let storage {
                    Section { StorageCard(storage: storage) }
                }

                Section {
                    NavigationLink(value: ScanTarget.photos) {
                        Label("Photo Library", systemImage: "photo.on.rectangle")
                    }
                    ForEach(folders.folders) { folder in
                        NavigationLink(value: ScanTarget.folder(folder)) {
                            Label(folder.name, systemImage: "folder")
                        }
                    }
                    .onDelete { folders.remove(at: $0) }
                    Button {
                        isPicking = true
                    } label: {
                        Label("Add a folder", systemImage: "plus")
                    }
                } header: {
                    Text("Scan")
                } footer: {
                    Text("iOS doesn't let apps look inside other apps or the system. For sizes per app, open Settings › General › iPhone Storage.")
                }
            }
            .navigationTitle("SpaceMap")
            .navigationDestination(for: ScanTarget.self) { target in
                ScanView(target: target, path: $path)
            }
        }
        .fileImporter(isPresented: $isPicking, allowedContentTypes: [.folder]) { result in
            do {
                let folder = try folders.add(try result.get())
                path.append(ScanTarget.folder(folder))
            } catch {
                pickError = error.localizedDescription
            }
        }
        .alert("Couldn't add that folder", isPresented: Binding(
            get: { pickError != nil }, set: { if !$0 { pickError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(pickError ?? "")
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { storage = DeviceStorage.current() }
        }
        .onChange(of: path.count) { _, _ in storage = DeviceStorage.current() }
    }
}

struct DeviceStorage {
    let total: Int64
    let available: Int64
    var used: Int64 { max(total - available, 0) }

    static func current() -> DeviceStorage? {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        guard let values = try? home.resourceValues(forKeys: [
            .volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey,
        ]), let total = values.volumeTotalCapacity,
            let available = values.volumeAvailableCapacityForImportantUsage, total > 0
        else { return nil }
        return DeviceStorage(total: Int64(total), available: available)
    }
}

private struct StorageCard: View {
    let storage: DeviceStorage

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("\(storage.available.formattedBytes) free")
                .font(.title.bold())
            ShareBar(fraction: Double(storage.used) / Double(storage.total),
                     color: FileCategory.video.color)
            Text("\(storage.used.formattedBytes) of \(storage.total.formattedBytes) used")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }
}
