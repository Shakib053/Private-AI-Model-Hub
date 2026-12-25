import SwiftUI

struct ChatComposer: View {
    @Binding var text: String
    let activeModel: LocalModel
    let assistant: ChatAssistant
    let backendMode: ChatBackendMode?
    let isSending: Bool
    /// True while a model is loading (e.g. after a mid-chat switch); input is
    /// blocked so sends cannot be silently dropped.
    let isSwitchingModel: Bool
    let isFocused: FocusState<Bool>.Binding
    let style: ChatVisualStyle
    let showModelPicker: () -> Void
    let showAssistantPicker: () -> Void
    let send: () -> Void
    let stop: () -> Void

    private var trimmedText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isInputBlocked: Bool {
        isSending || isSwitchingModel
    }

    private var textBinding: Binding<String> {
        Binding(
            get: { text },
            set: { newValue in
                guard !isInputBlocked else { return }
                text = newValue
            }
        )
    }

    var body: some View {
        VStack(spacing: 9) {
            HStack {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        modelButton
                        assistantButton
                    }
                }
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)

                if backendMode != nil {
                    Image(systemName: "iphone")
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("On-device model")
                }
            }

            HStack(alignment: .bottom, spacing: 9) {
                TextField("Message", text: textBinding, axis: .vertical)
                    .focused(isFocused)
                    .lineLimit(1...5)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(style.panelFill, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .foregroundStyle(.primary)
                    .overlay {
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(style.surfaceBorder, lineWidth: 1)
                    }
                    .disabled(isInputBlocked)

                Button(action: isSending ? stop : send) {
                    Image(systemName: isSending ? "stop.fill" : "arrow.up")
                        .font(.system(size: 18, weight: .bold))
                        .frame(width: 44, height: 44)
                        .background(AppPalette.accentFill)
                        .foregroundStyle(.white)
                        .clipShape(Circle())
                }
                .accessibilityLabel(isSending ? "Stop response" : "Send message")
                .disabled(!isSending && (trimmedText.isEmpty || isSwitchingModel))
                .opacity(!isSending && (trimmedText.isEmpty || isSwitchingModel) ? 0.45 : 1)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(.ultraThinMaterial)
    }

    private var modelButton: some View {
        Button(action: showModelPicker) {
            HStack(spacing: 6) {
                if isSwitchingModel {
                    ProgressView()
                        .controlSize(.mini)
                } else {
                    Image(systemName: "cpu")
                }
                Text(backendMode == .foundation
                     ? "Apple Foundation Models"
                     : activeModel.name)
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.semibold))
            }
            .frame(minHeight: 34)
            .font(.caption.weight(.semibold))
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .accessibilityHint("Choose a model for this chat")
    }

    private var assistantButton: some View {
        Button(action: showAssistantPicker) {
            Label(assistant.name, systemImage: assistant.symbol)
                .frame(minHeight: 34)
                .font(.caption.weight(.semibold))
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .accessibilityLabel("Assistant: \(assistant.name)")
        .accessibilityHint("Choose an assistant for this chat")
    }
}

/// Suggestions above the composer, where they stay visible with the keyboard open.
struct ChatStarterRow: View {
    let starters: [String]
    let select: (String) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(starters, id: \.self) { starter in
                    Button { select(starter) } label: {
                        Text(starter)
                            .font(.subheadline)
                            .lineLimit(1)
                            .fixedSize()
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .appCard(cornerRadius: 16)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Sends this message")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
    }
}
