import SwiftUI

struct ChatAssistantPicker: View {
    @Environment(\.dismiss) private var dismiss
    /// Kept so the same instructions can be reused in the next chat.
    @AppStorage("customAssistantInstructions") private var savedInstructions = ""
    let selected: ChatAssistant
    let select: (ChatAssistant) -> Void

    private var customInstructions: String {
        selected.id == ChatAssistant.customID ? selected.instructions : savedInstructions
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(ChatAssistant.builtIn) { assistant in
                        Button { choose(assistant) } label: {
                            row(id: assistant.id, symbol: assistant.symbol, name: assistant.name, summary: assistant.summary)
                        }
                        .accessibilityAddTraits(assistant.id == selected.id ? .isSelected : [])
                    }
                    NavigationLink {
                        ChatInstructionsEditor(instructions: customInstructions) { instructions in
                            savedInstructions = instructions
                            choose(.custom(instructions))
                        }
                    } label: {
                        let custom = ChatAssistant.custom(customInstructions)
                        row(
                            id: custom.id,
                            symbol: custom.symbol,
                            name: String(localized: "Your own instructions"),
                            summary: customInstructions.isEmpty
                                ? String(localized: "Write how the assistant should answer")
                                : customInstructions
                        )
                    }
                    .accessibilityAddTraits(selected.id == ChatAssistant.customID ? .isSelected : [])
                } footer: {
                    Text("Applies to this chat, starting with the next reply.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle("Choose Assistant")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .tint(AppPalette.accent)
        .presentationDetents([.large])
    }

    private func row(id: String, symbol: String, name: String, summary: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppPalette.accent)
                .frame(width: 38, height: 38)
                .background(AppPalette.accent.opacity(0.13), in: RoundedRectangle(cornerRadius: 11))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                // Plain `.primary` and `.secondary` would become shades of the button's tint.
                Text(name).foregroundStyle(Color.primary)
                Text(summary).font(.caption).foregroundStyle(Color.secondary).lineLimit(4)
            }
            Spacer(minLength: 0)
            if id == selected.id {
                Image(systemName: "checkmark")
                    .foregroundStyle(AppPalette.accent)
                    .accessibilityHidden(true)
            }
        }
    }

    private func choose(_ assistant: ChatAssistant) {
        select(assistant)
        dismiss()
    }
}

private struct ChatInstructionsEditor: View {
    @State var instructions: String
    let use: (String) -> Void
    @State private var blockedMessage: String?
    @FocusState private var isFocused: Bool

    private var trimmed: String {
        instructions.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isTooLong: Bool { trimmed.count > ChatAssistant.customInstructionLimit }

    var body: some View {
        Form {
            Section {
                TextField(
                    "For example: Answer in simple English, in under 100 words.",
                    text: $instructions,
                    axis: .vertical
                )
                .lineLimit(4...)
                .focused($isFocused)
                .accessibilityLabel("Your own instructions")
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    if let blockedMessage {
                        Text(blockedMessage).foregroundStyle(.red)
                    }
                    Text("\(trimmed.count) of \(ChatAssistant.customInstructionLimit) characters")
                        .foregroundStyle(isTooLong ? .red : .secondary)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(AppBackground())
        .navigationTitle("Your own instructions")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Use") {
                    if case .blocked(let category) = ChatSafetyGate.evaluate(trimmed) {
                        blockedMessage = category.refusalMessage
                    } else {
                        use(trimmed)
                    }
                }
                .disabled(trimmed.isEmpty || isTooLong)
            }
        }
        .onAppear { isFocused = true }
        .onChange(of: instructions) { blockedMessage = nil }
    }
}
