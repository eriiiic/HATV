import HATVDesignSystem
import HATVModels
import SwiftUI

/// Native Home Assistant Assist tab powered by HAKit's `assist_pipeline/run` WebSocket API.
/// Leverages Apple TV's native Siri Remote dictation in `TextField` plus one-tap quick prompts.
struct AssistTabView: View {
    @Bindable var store: AppStore
    @State private var promptText = ""

    private let suggestedPrompts = [
        "Turn off all lights",
        "What's the temperature inside?",
        "Are any doors or windows open?",
        "Goodnight",
    ]

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .center, spacing: 16) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Assist")
                            .font(HATypography.pageTitle)
                        Text("Hold the Siri Remote microphone button while focused on the input field to speak.")
                            .font(HATypography.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    HStack(spacing: 10) {
                        Button {
                            store.setAssistTTSEnabled(!store.assistTTSEnabled)
                        } label: {
                            Label(
                                store.assistTTSEnabled ? "Speak: On" : "Speak: Off",
                                systemImage: store.assistTTSEnabled ? "speaker.wave.2.fill" : "speaker.slash"
                            )
                        }
                        .buttonStyle(HAPillButtonStyle(isSelected: store.assistTTSEnabled, tint: .haAccent))

                        if store.assistPipelines.count > 1 {
                            Menu {
                                ForEach(store.assistPipelines) { pipeline in
                                    Button(pipeline.name) {
                                        store.setSelectedAssistPipeline(pipeline.id)
                                    }
                                }
                            } label: {
                                Label(selectedPipelineName, systemImage: "waveform")
                            }
                            .buttonStyle(HAPillButtonStyle())
                        }

                        if !store.assistMessages.isEmpty {
                            Button("Clear") {
                                store.clearAssistConversation()
                            }
                            .buttonStyle(HAPillButtonStyle())
                        }
                    }
                }
                .padding(.top, 8)
                .focusSection()

                // Conversation transcript
                ScrollViewReader { proxy in
                    ScrollView {
                        if store.assistMessages.isEmpty {
                            VStack(spacing: 22) {
                                HATVEmptyStateView(
                                    symbolName: "waveform.circle.fill",
                                    title: "Ask Home Assistant",
                                    message: "Control lights, check sensors, or trigger automations using your Home Assistant Assist pipeline."
                                )

                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 12) {
                                        ForEach(suggestedPrompts, id: \.self) { suggestion in
                                            Button(suggestion) {
                                                Task { await store.sendAssistPrompt(suggestion) }
                                            }
                                            .buttonStyle(HAPillButtonStyle())
                                        }
                                    }
                                    .padding(.vertical, 4)
                                }
                                .focusSection()
                            }
                        } else {
                            LazyVStack(spacing: 12) {
                                ForEach(store.assistMessages) { message in
                                    AssistMessageRowView(message: message)
                                        .id(message.id)
                                }

                                if store.isRunningAssist {
                                    HStack(spacing: 10) {
                                        ProgressView()
                                            .tint(.haAccent)
                                        Text("Assist is thinking…")
                                            .font(HATypography.caption)
                                            .foregroundStyle(.secondary)
                                        Spacer()
                                    }
                                    .padding(.leading, 8)
                                }
                            }
                            .padding(.vertical, 8)
                        }
                    }
                    .onChange(of: store.assistMessages.count) { _, _ in
                        if let last = store.assistMessages.last {
                            withAnimation {
                                proxy.scrollTo(last.id, anchor: .bottom)
                            }
                        }
                    }
                }

                // Input bar
                HStack(spacing: 14) {
                    TextField("Ask Home Assistant (or use Siri Remote dictation)…", text: $promptText)
                        .font(HATypography.body)
                        .onSubmit {
                            submitPrompt()
                        }

                    Button {
                        submitPrompt()
                    } label: {
                        Label("Send", systemImage: "arrow.up.circle.fill")
                    }
                    .buttonStyle(HAPillButtonStyle(isSelected: true, tint: .haPrimary))
                    .disabled(store.isRunningAssist || promptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .focusSection()
            }
            .padding(.horizontal, HATVMetrics.screenHorizontalPadding)
            .padding(.vertical, HATVMetrics.screenVerticalPadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                HATVAppBackgroundView(store: store)
            }
        }
    }

    private var selectedPipelineName: String {
        store.assistPipelines.first(where: { $0.id == store.selectedPipelineID })?.name ?? "Pipeline"
    }

    private func submitPrompt() {
        let trimmed = promptText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        promptText = ""
        Task {
            await store.sendAssistPrompt(trimmed)
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        AssistTabView(store: AppStore())
    }
}
