import SwiftUI

@main
struct SpaceMapApp: App {
    @StateObject private var folders = SavedFolders()

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(folders)
        }
    }
}
