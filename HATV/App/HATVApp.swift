import Foundation
import SwiftData
import SwiftUI

@main
struct HATVApp: App {
    private let modelContainer: ModelContainer = {
        let schema = Schema([ServerProfile.self])
        let persistentConfig = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        if let container = try? ModelContainer(for: schema, configurations: [persistentConfig]) {
            return container
        }
        // Attempt store reset if on-disk SQLite schema became unreadable, then fall back to in-memory rather than crashing
        try? FileManager.default.removeItem(at: persistentConfig.url)
        if let recreated = try? ModelContainer(for: schema, configurations: [persistentConfig]) {
            return recreated
        }
        let memoryConfig = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        // swiftlint:disable:next force_try
        return try! ModelContainer(for: schema, configurations: [memoryConfig])
    }()

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(modelContainer)
    }
}
