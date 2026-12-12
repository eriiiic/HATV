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
        // The on-disk store is unreadable (e.g. an incompatible schema). Move it aside instead of deleting it,
        // so the server list can still be recovered, and tell the user on next launch (see AppStore.bootstrap).
        Self.moveUnreadableStoreAside(at: persistentConfig.url)
        UserDefaults.standard.set(true, forKey: Self.storeResetNoticeKey)
        if let recreated = try? ModelContainer(for: schema, configurations: [persistentConfig]) {
            return recreated
        }
        let memoryConfig = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        // swiftlint:disable:next force_try
        return try! ModelContainer(for: schema, configurations: [memoryConfig])
    }()

    static let storeResetNoticeKey = "hatv.swiftdata.storeResetNotice"

    /// Renames the SQLite store and its -wal/-shm sidecars to `*.unreadable-<timestamp>` backups.
    private static func moveUnreadableStoreAside(at url: URL) {
        let fm = FileManager.default
        let stamp = Int(Date().timeIntervalSince1970)
        for suffix in ["", "-wal", "-shm"] {
            let source = URL(fileURLWithPath: url.path + suffix)
            guard fm.fileExists(atPath: source.path) else { continue }
            let backup = URL(fileURLWithPath: url.path + suffix + ".unreadable-\(stamp)")
            if (try? fm.moveItem(at: source, to: backup)) == nil {
                try? fm.removeItem(at: source)
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(modelContainer)
    }
}
