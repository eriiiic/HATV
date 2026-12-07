import Foundation

/// Top-level tvOS sidebar navigation destinations modeled after Home Assistant (Dashboards, Energy, Areas, Cameras, Assist, Settings).
enum AppTab: String, CaseIterable, Identifiable, Hashable {
    case dashboards
    case areas
    case cameras
    case security
    case energy
    case ambient
    case assist
    case settings
    case search

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dashboards: return "Dashboards"
        case .areas: return "Areas"
        case .cameras: return "Cameras"
        case .security: return "Security"
        case .energy: return "Energy"
        case .ambient: return "Ambient"
        case .assist: return "Assist"
        case .settings: return "Settings"
        case .search: return "Search"
        }
    }

    var symbolName: String {
        switch self {
        case .dashboards: return "square.grid.2x2.fill"
        case .areas: return "house.fill"
        case .cameras: return "video.fill"
        case .security: return "shield.lefthalf.filled"
        case .energy: return "bolt.circle.fill"
        case .ambient: return "moon.stars.fill"
        case .assist: return "waveform.circle.fill"
        case .settings: return "gearshape.fill"
        case .search: return "magnifyingglass"
        }
    }
}
