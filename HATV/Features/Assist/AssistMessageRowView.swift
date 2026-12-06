import HATVDesignSystem
import HATVModels
import SwiftUI

/// Conversation bubble row for Home Assistant Assist transcripts.
struct AssistMessageRowView: View {
    let message: HAAssistMessage

    var body: some View {
        HStack {
            if message.role == .user {
                Spacer(minLength: 220)
            }

            HACardSurface(tint: bubbleTint, cornerRadius: 16, padding: 16) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(roleLabel)
                        .font(HATypography.overline)
                        .foregroundStyle(bubbleTint)

                    Text(message.text)
                        .font(HATypography.body)
                        .foregroundStyle(Color.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .haFocusableReadingSurface(cornerRadius: 16)

            if message.role != .user {
                Spacer(minLength: 220)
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
