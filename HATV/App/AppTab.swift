import Foundation

/// Top-level tvOS sidebar navigation destinations modeled after Home Assistant (Dashboards, Energy, Areas, Cameras, Assist, Settings).
enum AppTab: String, CaseIterable, Identifiable, Hashable {
    case dashboards
    case energy
    case areas
    case cameras
    case assist
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dashboards: return "Dashboards"
        case .energy: return "Energy"
        case .areas: return "Areas"
        case .cameras: return "Cameras"
        case .assist: return "Assist"
        case .settings: return "Settings"
        }
    }

    var symbolName: String {
        switch self {
        case .dashboards: return "square.grid.2x2.fill"
        case .energy: return "bolt.circle.fill"
        case .areas: return "house.fill"
        case .cameras: return "video.fill"
        case .assist: return "waveform.circle.fill"
        case .settings: return "gearshape.fill"
        }
    }
}
