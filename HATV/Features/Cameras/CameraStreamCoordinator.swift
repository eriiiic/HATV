import Foundation
import Observation

/// Enforces a global Apple TV hardware video decoder budget across dashboard cards,
/// Camera Mosaic, Doorbell PiP, and Fullscreen playback so simultaneous H.264/HEVC
/// WebRTC or HLS streams never exhaust tvOS VideoToolbox resources.
@MainActor
@Observable
final class CameraStreamCoordinator {
    enum Priority: Int, Comparable {
        case card = 0
        case mosaic = 1
        case mosaicFocused = 2
        case pip = 3
        case fullscreen = 4

        static func < (lhs: Priority, rhs: Priority) -> Bool {
            lhs.rawValue < rhs.rawValue
        }
    }

    struct SlotEntry: Equatable {
        let token: String
        let priority: Priority
        let acquiredAt: Date
    }

    let maxSimultaneousStreams: Int
    private(set) var activeSlots: [String: SlotEntry] = [:]

    init(maxSimultaneousStreams: Int = 4) {
        self.maxSimultaneousStreams = maxSimultaneousStreams
    }

    /// Requests a live hardware decoder slot for `token`.
    /// Returns `true` if the token is currently granted a live stream slot.
    @discardableResult
    func acquire(token: String, priority: Priority) -> Bool {
        if let existing = activeSlots[token] {
            if existing.priority != priority {
                activeSlots[token] = SlotEntry(token: token, priority: priority, acquiredAt: existing.acquiredAt)
            }
            return true
        }

        if activeSlots.count < maxSimultaneousStreams {
            activeSlots[token] = SlotEntry(token: token, priority: priority, acquiredAt: .now)
            return true
        }

        // Evict the oldest lowest-priority slot if our priority is strictly higher
        if let victim = activeSlots.values
            .filter({ $0.priority < priority })
            .min(by: { lhs, rhs in
                if lhs.priority != rhs.priority {
                    return lhs.priority < rhs.priority
                }
                return lhs.acquiredAt < rhs.acquiredAt
            }) {
            activeSlots.removeValue(forKey: victim.token)
            activeSlots[token] = SlotEntry(token: token, priority: priority, acquiredAt: .now)
            return true
        }

        return false
    }

    func release(token: String) {
        activeSlots.removeValue(forKey: token)
    }

    func hasSlot(token: String) -> Bool {
        activeSlots[token] != nil
    }

    func releaseAll() {
        activeSlots.removeAll()
    }
}
