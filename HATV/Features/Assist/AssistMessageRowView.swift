import HATVDesignSystem
import HATVModels
import SwiftUI

/// Conversation bubble row for Home Assistant Assist transcripts.
struct AssistMessageRowView: View {
    let message: HAAssistMessage

    var body: some View {
        HStack {
            if message.role == .user {
                Spacer(minLength: 180)
            }

            HATVGlassPanel(tint: bubbleTint, cornerRadius: 22, padding: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(roleLabel)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(bubbleTint)

                    Text(message.text)
                        .font(.headline.weight(.medium))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if message.role != .user {
                Spacer(minLength: 180)
            }
        }
    }

    private var bubbleTint: Color {
        switch message.role {
        case .user: return .haPrimary
        case .assistant: return .haAccent
        case .error: return .haError
        }
    }

    private var roleLabel: String {
        switch message.role {
        case .user: return "YOU"
        case .assistant: return "ASSIST"
        case .error: return "ERROR"
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        VStack(spacing: 16) {
            AssistMessageRowView(message: HAAssistMessage(role: .user, text: "Turn off the living room lights"))
            AssistMessageRowView(message: HAAssistMessage(role: .assistant, text: "Turned off 3 lights in Living Room."))
        }
        .padding(40)
    }
}
