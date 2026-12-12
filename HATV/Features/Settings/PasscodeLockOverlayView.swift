import HATVDesignSystem
import SwiftUI

/// Tactile Apple TV Siri Remote 4-digit PIN keypad used for App Passcode Unlock,
/// setting/changing a passcode in Settings → Security, and one-time alarm/lock codes.
struct PasscodeLockOverlayView: View {
    let title: String
    let subtitle: String
    let allowCancel: Bool
    let onSubmit: (String) -> String?
    let onCancel: (() -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var enteredDigits: String = ""
    @State private var errorMessage: String?

    private let digitRows: [[String]] = [
        ["1", "2", "3"],
        ["4", "5", "6"],
        ["7", "8", "9"],
        ["Clear", "0", "⌫"],
    ]

    var body: some View {
        ZStack {
            Color.black.opacity(0.86)
                .ignoresSafeArea()

            HACardSurface(cornerRadius: 24, padding: 36) {
                VStack(spacing: 22) {
                    VStack(spacing: 8) {
                        Image(systemName: "lock.shield.fill")
                            .font(.system(size: 42, weight: .semibold))
                            .foregroundStyle(Color.haPrimary)

                        Text(title)
                            .font(HATypography.dialogTitle)

                        Text(subtitle)
                            .font(HATypography.caption)
                            .foregroundStyle(Color.secondary)
                            .multilineTextAlignment(.center)
                    }

                    // 4-Digit PIN indicator dots
                    HStack(spacing: 18) {
                        ForEach(0..<4, id: \.self) { idx in
                            let filled = idx < enteredDigits.count
                            Circle()
                                .fill(filled ? Color.haPrimary : Color.white.opacity(0.14))
                                .frame(width: 20, height: 20)
                                .overlay {
                                    Circle()
                                        .strokeBorder(filled ? Color.haPrimary : Color.white.opacity(0.30), lineWidth: 2)
                                }
                                .scaleEffect(filled && !reduceMotion ? 1.12 : 1.0)
                                .animation(reduceMotion ? nil : .spring(response: 0.2, dampingFraction: 0.7), value: filled)
                        }
                    }
                    .padding(.vertical, 6)

                    if let errorMessage {
                        Text(errorMessage)
                            .font(HATypography.captionBold)
                            .foregroundStyle(Color.haError)
                    }

                    // 3x4 Siri Remote Keypad
                    VStack(spacing: 12) {
                        ForEach(digitRows, id: \.self) { row in
                            HStack(spacing: 14) {
                                ForEach(row, id: \.self) { key in
                                    Button {
                                        handleKey(key)
                                    } label: {
                                        Text(key)
                                            .font(key.count == 1 ? HATypography.sectionTitle.monospacedDigit() : HATypography.captionBold)
                                            .frame(width: 112, height: 64)
                                    }
                                    .buttonStyle(HAFocusableSurfaceButtonStyle(accent: .haPrimary, cornerRadius: 14))
                                }
                            }
                        }
                    }
                    .focusSection()

                    if allowCancel, let onCancel {
                        Button("Cancel", action: onCancel)
                            .buttonStyle(HAPillButtonStyle(tint: .secondary))
                    }
                }
            }
            .frame(width: 480)
        }
        .onExitCommand {
            if allowCancel {
                onCancel?()
            }
        }
    }

    private func handleKey(_ key: String) {
        errorMessage = nil
        if key == "Clear" {
            enteredDigits = ""
            return
        }
        if key == "⌫" {
            if !enteredDigits.isEmpty {
                enteredDigits.removeLast()
            }
            return
        }
        guard enteredDigits.count < 4 else { return }
        enteredDigits.append(key)
        if enteredDigits.count == 4 {
            let attempt = enteredDigits
            if let err = onSubmit(attempt) {
                errorMessage = err
                enteredDigits = ""
            }
        }
    }
}
