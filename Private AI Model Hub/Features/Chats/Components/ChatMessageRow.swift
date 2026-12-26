import SwiftUI
import UIKit

struct ChatMessageRow: View {
    let message: ChatMessage
    let isSending: Bool
    let isLastMessage: Bool
    /// Set when the conversation mixes replies from more than one model;
    /// assistant bubbles then show which model produced them.
    let showsModelLabel: Bool
    let style: ChatVisualStyle
    let speech: SpeechReader
    let regenerate: () -> Void

    var body: some View {
        VStack(alignment: message.role == .assistant ? .leading : .trailing, spacing: 3) {
            HStack {
                if message.role == .assistant {
                    if !isUnfinished { bubble }
                    Spacer(minLength: 24)
                } else {
                    Spacer(minLength: 24)
                    bubble
                }
            }

            if message.role == .assistant, !message.text.isEmpty, !(isSending && isLastMessage) {
                responseTools
            }

            if isUnfinished, isLastMessage {
                Button("Try again", systemImage: "arrow.clockwise", action: regenerate)
                    .buttonStyle(.bordered)
                    .disabled(isSending)
            }

            if message.isSafetyResponse {
                Label("Safety filter", systemImage: "shield.fill")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
            }

            if message.role == .assistant, message.isInterrupted {
                Label("Response stopped", systemImage: "stop.circle.fill")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if message.role == .assistant, let promptTokens = message.promptTokens, let completionTokens = message.completionTokens {
                Label("Question: \(promptTokens) • Generated: \(completionTokens) tokens", systemImage: "gauge.with.dots.needle.bottom.50percent")
                .font(.caption2.weight(.medium))
                .foregroundStyle(.tertiary)
            }

            if message.role == .assistant, showsModelLabel,
               let modelName = message.modelDisplayName {
                Text(modelName)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.tertiary)
            }
        }
    }

    /// A stopped reply with no text, for example because the app was closed.
    private var isUnfinished: Bool {
        message.role == .assistant && message.isInterrupted && message.text.isEmpty
    }

    private var bubble: some View {
        bubbleText
            .font(.system(.body, design: .default))
            .foregroundStyle(.primary)
            .padding(14)
            .background(message.role == .user ? style.userBubbleFill : style.assistantBubbleFill)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .frame(maxWidth: message.role == .user ? 320 : 600, alignment: message.role == .user ? .trailing : .leading)
    }

    @ViewBuilder
    private var bubbleText: some View {
        if message.role == .assistant, !message.text.isEmpty, !message.isErrorResponse {
            MarkdownText(text: message.text).equatable()
        } else {
            Text(displayText).textSelection(.enabled)
        }
    }

    private var responseTools: some View {
        HStack(spacing: 2) {
            Button {
                UIPasteboard.general.string = message.text
            } label: {
                Image(systemName: "doc.on.doc")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Copy response")

            if !message.isErrorResponse {
                let isSpeaking = speech.speakingID == message.id
                Button {
                    speech.toggle(message.text, id: message.id)
                } label: {
                    Image(systemName: isSpeaking ? "stop.circle" : "speaker.wave.2")
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(isSpeaking ? "Stop reading" : "Read response aloud")
            }

            if isLastMessage, !message.isSafetyResponse {
                Button(action: regenerate) {
                    Image(systemName: "arrow.clockwise")
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .disabled(isSending)
                .accessibilityLabel("Regenerate response")
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .buttonStyle(.plain)
    }

    private var displayText: String {
        if message.text.isEmpty && message.role == .assistant && isSending {
            return String(localized: "Thinking...")
        }
        return message.text
    }
}
