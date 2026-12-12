import HATVDesignSystem
import HATVModels
import SwiftUI

/// Native Home Assistant Assist tab powered by HAKit's `assist_pipeline/run` WebSocket API.
/// Leverages Apple TV's native Siri Remote dictation in `TextField` plus one-tap quick prompts.
struct AssistTabView: View {
    @Bindable var store: AppStore
    @State private var promptText = ""
    @FocusState private var isInputFocused: Bool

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
                        Text("The question field is already selected: hold the Siri Remote mic button and speak.")
                            .font(HATypography.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    GlassEffectContainer(spacing: 12) {
                        HStack(spacing: 12) {
                            Button {
                                store.setAssistTTSEnabled(!store.assistTTSEnabled)
                            } label: {
                                Label(
                                    store.assistTTSEnabled ? "Speak: On" : "Speak: Off",
                                    systemImage: store.assistTTSEnabled ? "speaker.wave.2.fill" : "speaker.slash"
                                )
                            }
                            .buttonStyle(HATVGlassControlButtonStyle(isSelected: store.assistTTSEnabled, tint: .haAccent, minHeight: 58))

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
                                .buttonStyle(HATVGlassControlButtonStyle(minHeight: 58))
                            }

                            if !store.assistMessages.isEmpty {
                                Button("Clear") {
                                    store.clearAssistConversation()
                                }
                                .buttonStyle(HATVGlassControlButtonStyle(minHeight: 58))
                            }
                        }
                    }
                }
                .padding(.top, 8)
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

                                GlassEffectContainer(spacing: 16) {
                                    LazyVGrid(
                                        columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)],
                                        spacing: 16
                                    ) {
                                        ForEach(suggestedPrompts, id: \.self) { suggestion in
                                            Button {
                                                Task { await store.sendAssistPrompt(suggestion) }
                                            } label: {
                                                Text(suggestion)
                                                    .frame(maxWidth: .infinity)
                                            }
                                            .buttonStyle(HATVGlassControlButtonStyle(minHeight: 68))
                                        }
                                    }
                                    .frame(maxWidth: 1080)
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
                HStack(spacing: 16) {
                    TextField("Ask Home Assistant (or use Siri Remote dictation)…", text: $promptText)
                        .font(HATypography.body)
                        .focused($isInputFocused)
                        .onSubmit {
                            submitPrompt()
                        }

                    Button {
                        submitPrompt()
                    } label: {
                        Label("Send", systemImage: "arrow.up.circle.fill")
                    }
                    .buttonStyle(HATVPrimaryGlassButtonStyle(tint: .haPrimary, minHeight: 64))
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
            // Land on the question field so one hold of the mic button starts dictation.
            .defaultFocus($isInputFocused, true)
            .onAppear {
                isInputFocused = true
            }
            .onChange(of: store.selectedTab) { _, newTab in
                if newTab == .assist { isInputFocused = true }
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
