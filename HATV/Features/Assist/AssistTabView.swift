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
            VStack(alignment: .leading, spacing: 28) {
                HStack(alignment: .center, spacing: 20) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Assist")
                            .font(.largeTitle.weight(.bold))
                        Text("Hold the Siri Remote microphone button while focused on the input field to speak.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    GlassEffectContainer(spacing: 14) {
                        HStack(spacing: 14) {
                            if store.assistPipelines.count > 1 {
                                Menu {
                                    ForEach(store.assistPipelines) { pipeline in
                                        Button(pipeline.name) {
                                            store.selectedPipelineID = pipeline.id
                                        }
                                    }
                                } label: {
                                    Label(selectedPipelineName, systemImage: "waveform")
                                }
                                .buttonStyle(.glass)
                            }

                            if !store.assistMessages.isEmpty {
                                Button("Clear") {
                                    store.clearAssistConversation()
                                }
                                .buttonStyle(.glass)
                            }
                        }
                    }
                }
                .focusSection()

                // Conversation transcript
                ScrollViewReader { proxy in
                    ScrollView {
                        if store.assistMessages.isEmpty {
                            VStack(spacing: 28) {
                                HATVEmptyStateView(
                                    symbolName: "waveform.circle.fill",
                                    title: "Ask Home Assistant",
                                    message: "Control lights, check sensors, or trigger automations using your Home Assistant Assist pipeline."
                                )

                                HStack(spacing: 16) {
                                    ForEach(suggestedPrompts, id: \.self) { suggestion in
                                        Button(suggestion) {
                                            Task { await store.sendAssistPrompt(suggestion) }
                                        }
                                        .buttonStyle(.glass)
                                    }
                                }
                                .focusSection()
                            }
                        } else {
                            LazyVStack(spacing: 16) {
                                ForEach(store.assistMessages) { message in
                                    AssistMessageRowView(message: message)
                                        .id(message.id)
                                }

                                if store.isRunningAssist {
                                    HStack(spacing: 12) {
                                        ProgressView()
                                            .tint(.haAccent)
                                        Text("Assist is thinking…")
                                            .font(.callout)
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
                HStack(spacing: 18) {
                    TextField("Ask Home Assistant (or use Siri Remote dictation)…", text: $promptText)
                        .onSubmit {
                            submitPrompt()
                        }

                    Button {
                        submitPrompt()
                    } label: {
                        Label("Send", systemImage: "arrow.up.circle.fill")
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.haPrimary)
                    .disabled(store.isRunningAssist || promptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .focusSection()
            }
            .padding(.horizontal, HATVMetrics.screenHorizontalPadding)
            .padding(.vertical, HATVMetrics.screenVerticalPadding)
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
