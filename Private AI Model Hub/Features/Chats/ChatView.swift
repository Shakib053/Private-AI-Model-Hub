import SwiftUI
import SwiftData

struct ChatView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: ChatViewModel
    @State private var composerText = ""
    @State private var composerID = UUID()
    @State private var speech = SpeechReader()
    @State private var showsAssistantPicker = false
    @State private var showsModelPicker = false
    @State private var showsModelSetup = false
    @State private var showsDeleteConfirmation = false
    @State private var isFollowingBottom = true
    @State private var scrollPhase: ScrollPhase = .idle
    @FocusState private var isComposerFocused: Bool
    private let viewID: UUID
    private let initialPrompt: String

    init(conversationID: UUID? = nil, viewID: UUID = UUID(), initialPrompt: String = "") {
        self.viewID = viewID
        self.initialPrompt = initialPrompt
        _viewModel = State(initialValue: ChatViewModel(conversationID: conversationID))
    }

    private var style: ChatVisualStyle {
        ChatVisualStyle(colorScheme: colorScheme)
    }

    var body: some View {
        ZStack {
            style.background

            if viewModel.state == .ready || !viewModel.messages.isEmpty {
                // An in-progress conversation keeps its transcript visible while
                // a model loads (initial open or mid-chat switch); the inline
                // status strip in `conversationView` surfaces the progress.
                conversationView
            } else {
                switch viewModel.state {
                case .loading:
                    ChatLoadingView(
                        title: viewModel.loadingTitle,
                        message: viewModel.loadingMessage,
                        style: style
                    )
                case .downloading:
                    ChatDownloadView(
                        title: viewModel.loadingTitle,
                        message: viewModel.loadingMessage,
                        progress: viewModel.downloadProgress,
                        style: style
                    )
                case .needsModel:
                    ContentUnavailableView {
                        Label("Set up on-device AI", systemImage: "cpu")
                    } description: {
                        Text("Apple Foundation Models isn’t available here. Download a model once to use chat offline.")
                    } actions: {
                        Button("Choose a model") { showsModelSetup = true }
                            .appPrimaryButton()
                    }
                case .failed(let message):
                    ChatErrorView(
                        message: message,
                        style: style,
                        retry: {
                            if appState.usesFoundationModel {
                                viewModel.switchToFoundationModel()
                            } else {
                                viewModel.retryDownload()
                            }
                        },
                        chooseModel: { showsModelSetup = true }
                    )
                case .ready:
                    EmptyView()
                }
            }
        }
        .navigationTitle(viewModel.conversationTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(colorScheme, for: .navigationBar)
        .toolbar {
            conversationToolbar
        }
        .sheet(isPresented: $showsModelPicker) {
            ChatModelPicker(
                isPresented: $showsModelPicker,
                selectedBackend: viewModel.backendMode,
                selectedModelID: viewModel.currentModel.id
            )
                .environment(appState)
        }
        .sheet(isPresented: $showsAssistantPicker) {
            ChatAssistantPicker(selected: viewModel.assistant, select: viewModel.selectAssistant)
        }
        .onDisappear { speech.stop() }
        #if !targetEnvironment(simulator)
        .sheet(isPresented: $showsModelSetup, onDismiss: {
            guard case .failed = viewModel.state,
                  appState.downloadedModelIDs.contains(appState.activeModelID) else { return }
            viewModel.switchModel(to: appState.activeModel)
        }, content: {
            ModelSetupView()
                .environment(appState)
        })
        #endif
        .alert("Delete this conversation?", isPresented: $showsDeleteConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                viewModel.stopResponse()
                viewModel.deleteConversation()
                dismiss()
            }
        } message: {
            Text("This permanently deletes the conversation and its messages from this device.")
        }
        .alert("Rename Conversation", isPresented: Binding(
            get: { viewModel.isRenaming },
            set: { viewModel.isRenaming = $0 }
        )) {
            TextField("Conversation title", text: Binding(
                get: { viewModel.renameText },
                set: { viewModel.renameText = $0 }
            ))
            Button("Cancel", role: .cancel) { viewModel.cancelRenaming() }
            Button("Save") { viewModel.saveRenamedConversation() }
        }
        .alert("Couldn’t save conversation", isPresented: Binding(
            get: { viewModel.persistenceError != nil },
            set: { if !$0 { viewModel.persistenceError = nil } }
        )) {
            Button("OK", role: .cancel) { viewModel.persistenceError = nil }
        } message: {
            Text(viewModel.persistenceError ?? String(localized: "Please try again."))
        }
        .task {
            if !initialPrompt.isEmpty { composerText = initialPrompt }
            await viewModel.start(
                activeModel: appState.activeModel,
                downloadedModelIDs: appState.downloadedModelIDs,
                prefersFoundationModel: appState.prefersFoundationModel,
                context: modelContext
            )
        }
        .onChange(of: appState.activeModelID) { _, newModelID in
            guard !appState.prefersFoundationModel || viewModel.state == .needsModel else { return }
            guard let model = LocalModel.catalog.first(where: { $0.id == newModelID }) else { return }
            viewModel.switchModel(to: model)
        }
        .onChange(of: appState.prefersFoundationModel) { _, prefersFoundation in
            if prefersFoundation {
                viewModel.switchToFoundationModel()
            } else {
                viewModel.switchModel(to: appState.activeModel)
            }
        }
        #if !targetEnvironment(simulator)
        .onChange(of: appState.downloadedModelIDs) { _, newIDs in
            guard viewModel.state == .needsModel,
                  newIDs.contains(appState.activeModelID) else { return }
            viewModel.switchModel(to: appState.activeModel)
        }
        #endif
        .id(viewID)
    }

    @ToolbarContentBuilder
    private var conversationToolbar: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            VStack(spacing: 1) {
                Text(viewModel.conversationTitle)
                    .font(.headline)
                HStack(spacing: 4) {
                    Circle()
                        .fill(viewModel.state == .ready ? .green : .orange)
                        .frame(width: 6, height: 6)
                    Text(viewModel.headerSubtitle)
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
        }

        if viewModel.hasConversation {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        viewModel.beginRenaming()
                    } label: {
                        Label("Rename", systemImage: "pencil")
                    }
                    Button {
                        viewModel.togglePin()
                    } label: {
                        Label(
                            viewModel.isPinned ? String(localized: "Unpin") : String(localized: "Pin"),
                            systemImage: viewModel.isPinned ? "pin.slash" : "pin"
                        )
                    }
                    .disabled(!viewModel.hasConversation)
                    ShareLink(
                        item: viewModel.messages.transcript(title: viewModel.conversationTitle),
                        preview: SharePreview(viewModel.conversationTitle)
                    ) {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                    .disabled(viewModel.isSending || viewModel.messages.modelHistory.isEmpty)
                    Button(role: .destructive) {
                        showsDeleteConfirmation = true
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                }
                .accessibilityLabel("Conversation options")
            }
        }
    }

    private var conversationView: some View {
        VStack(spacing: 0) {
            if let promptError = viewModel.promptError {
                Label(promptError, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.red)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
            }
            if let usage = viewModel.contextUsage {
                Label(
                    "About \(usage.inputTokens.formatted()) / \(usage.windowTokens.formatted()) context tokens used as input",
                    systemImage: "gauge.with.dots.needle.bottom.50percent"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                if usage.omittedMessages > 0 {
                    Label(
                        "Earlier messages remain in this chat but were not sent to the model.",
                        systemImage: "info.circle"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                }
            }

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 12) {
                        if viewModel.messages.isEmpty {
                            ChatConversationEmptyState(assistant: viewModel.assistant)
                        }
                        ForEach(viewModel.messages) { message in
                            ChatMessageRow(
                                message: message,
                                isSending: viewModel.isSending,
                                isLastMessage: message.id == viewModel.messages.last?.id,
                                showsModelLabel: showsModelLabels,
                                style: style,
                                speech: speech
                            ) {
                                speech.stop()
                                _ = viewModel.regenerateLastResponse()
                            }
                            .id(message.id)
                        }
                    }
                    .padding(16)
                }
                .onAppear {
                    guard !viewModel.messages.isEmpty else { return }
                    scrollToLatestMessage(with: proxy, animated: false)
                }
                .onScrollGeometryChange(for: Bool.self) { geometry in
                    geometry.isNearBottom
                } action: { _, isNearBottom in
                    if isNearBottom {
                        isFollowingBottom = true
                    } else if scrollPhase != .idle && scrollPhase != .animating {
                        // Content growing between updates briefly leaves the bottom;
                        // only a user-driven scroll should abandon the response.
                        isFollowingBottom = false
                    }
                }
                .onScrollPhaseChange { _, newPhase in
                    scrollPhase = newPhase
                }
                .onChange(of: viewModel.messages.count) { _, _ in
                    guard viewModel.isSending || viewModel.messages.last?.isSafetyResponse == true else { return }
                    isFollowingBottom = true
                    scrollToLatestMessage(with: proxy, animated: true)
                }
                .onChange(of: viewModel.messages.last?.text) { _, _ in
                    guard isFollowingBottom else { return }
                    scrollToLatestMessage(with: proxy, animated: false)
                }
                .onChange(of: viewModel.isSending) { wasSending, isSending in
                    guard wasSending, !isSending else { return }
                    resetComposerAndFocus()
                    if isFollowingBottom {
                        scrollToLatestMessage(with: proxy, animated: true)
                    }
                }
            }

            if isSwitchingModel {
                ChatModelSwitchStatusView(
                    state: viewModel.state,
                    modelName: viewModel.currentModel.shortName,
                    progress: viewModel.downloadProgress,
                    setup: { showsModelSetup = true },
                    retry: {
                        viewModel.retryDownload()
                    }
                )
            }

            if viewModel.messages.isEmpty, composerText.isEmpty, viewModel.state == .ready,
               !viewModel.assistant.starters.isEmpty {
                ChatStarterRow(starters: viewModel.assistant.starters, select: send)
            }

            ChatComposer(
                text: $composerText,
                activeModel: viewModel.currentModel,
                assistant: viewModel.assistant,
                backendMode: viewModel.backendMode,
                isSending: viewModel.isSending,
                isSwitchingModel: viewModel.state != .ready,
                isFocused: $isComposerFocused,
                style: style,
                showModelPicker: { showsModelPicker = true },
                showAssistantPicker: { showsAssistantPicker = true },
                send: sendCurrentPrompt,
                stop: viewModel.stopResponse
            )
            .id(composerID)
        }
        .onAppear {
            isComposerFocused = true
        }
    }

    private var isSwitchingModel: Bool {
        viewModel.state != .ready && !viewModel.messages.isEmpty
    }

    /// Model labels appear on assistant bubbles only once a conversation mixes
    /// replies from more than one recorded model.
    private var showsModelLabels: Bool {
        let recordedModelIDs = Set(
            viewModel.messages
                .filter { $0.role == .assistant }
                .filter { !$0.isSafetyResponse && !$0.isErrorResponse }
                .map(\.modelID)
                .filter { !$0.isEmpty }
        )
        return recordedModelIDs.count > 1
    }

    private func sendCurrentPrompt() {
        send(composerText.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private func send(_ prompt: String) {
        guard viewModel.sendPrompt(prompt) else { return }

        speech.stop()
        isComposerFocused = false
        composerText = ""
        composerID = UUID()
    }

    private func resetComposerAndFocus() {
        composerText = viewModel.rejectedPrompt ?? ""
        viewModel.rejectedPrompt = nil
        composerID = UUID()
        Task { @MainActor in
            await Task.yield()
            isComposerFocused = true
        }
    }

    private func scrollToLatestMessage(with proxy: ScrollViewProxy, animated: Bool) {
        guard let lastID = viewModel.messages.last?.id else { return }

        if animated {
            withAnimation(.easeOut(duration: 0.2)) {
                proxy.scrollTo(lastID, anchor: .bottom)
            }
        } else {
            proxy.scrollTo(lastID, anchor: .bottom)
        }
    }
}

/// Compact strip shown above the composer while a conversation keeps its
/// transcript visible during a model load or mid-chat model switch.
private struct ChatModelSwitchStatusView: View {
    let state: ChatState
    let modelName: String
    let progress: Double
    let setup: () -> Void
    let retry: () -> Void

    private var hasFailed: Bool {
        if case .failed = state { return true }
        return false
    }

    var body: some View {
        HStack(spacing: 8) {
            if state == .needsModel {
                Image(systemName: "cpu")
                Text("A model is needed to continue this chat")
                    .font(.caption)
                Spacer()
                Button("Choose Model", action: setup)
                    .font(.caption.weight(.semibold))
            } else if hasFailed {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Text("\(modelName) could not load")
                    .font(.caption)
                Spacer()
                Button("Retry", action: retry)
                    .font(.caption.weight(.semibold))
                #if !targetEnvironment(simulator)
                Button("Choose Model", action: setup)
                    .font(.caption.weight(.semibold))
                #endif
            } else {
                if state == .downloading, progress > 0 {
                    ProgressView(value: progress)
                        .frame(width: 120)
                } else {
                    ProgressView()
                        .controlSize(.small)
                }
                Text(state == .downloading ? String(localized: "Downloading \(modelName)…") : String(localized: "Loading \(modelName)…"))
                    .font(.caption)
                Spacer()
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
    }
}

private extension ScrollGeometry {
    var isNearBottom: Bool {
        let distanceFromBottom = contentSize.height
            - contentOffset.y
            - visibleRect.height
            + contentInsets.bottom
        return distanceFromBottom <= 120
    }
}

#Preview("Light") {
    NavigationStack {
        ChatView()
    }
    .environment(AppState())
    .preferredColorScheme(.light)
}

#Preview("Dark") {
    NavigationStack {
        ChatView()
    }
    .environment(AppState())
    .preferredColorScheme(.dark)
}
