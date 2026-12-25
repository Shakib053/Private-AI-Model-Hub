import AppIntents
import FoundationModels

/// Summarize and Rewrite for Siri, Spotlight, and the Shortcuts app. They run without opening
/// the app, so they use only Apple's built-in model and never load a downloaded one.
@available(iOS 26, *)
struct SummarizeTextIntent: AppIntent {
    static let title: LocalizedStringResource = "Summarize Text"
    static let description = IntentDescription("Turns text into a few key points. Runs on this device.")

    @Parameter(
        title: "Text",
        inputOptions: String.IntentInputOptions(multiline: true),
        requestValueDialog: "What text should I summarize?"
    )
    var text: String

    static var parameterSummary: some ParameterSummary {
        Summary("Summarize \(\.$text)")
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let summary = try await WorkspaceIntentRunner.run(
            text,
            limit: 8_000,
            instruction: "Summarize the essential points.",
            as: KeyPoints.self
        )
        let list = summary.points.map { "• \($0)" }.joined(separator: "\n")
        return .result(value: list, dialog: "\(summary.points.joined(separator: "\n"))")
    }
}

@available(iOS 26, *)
struct RewriteTextIntent: AppIntent {
    static let title: LocalizedStringResource = "Rewrite Text"
    static let description = IntentDescription("Rewrites text in the tone you choose. Runs on this device.")

    @Parameter(
        title: "Text",
        inputOptions: String.IntentInputOptions(multiline: true),
        requestValueDialog: "What text should I rewrite?"
    )
    var text: String

    @Parameter(title: "Tone", default: .professional)
    var tone: RewriteTone

    static var parameterSummary: some ParameterSummary {
        Summary("Rewrite \(\.$text) in a \(\.$tone) tone")
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let instruction = "Rewrite clearly, preserving meaning. Tone: \(tone.rawValue). "
            + "Keep the same number of sentences and the same format as the source. "
            + "Do not add a subject line, greeting, sign-off, or comments."
        let rewrite = try await WorkspaceIntentRunner.run(text, limit: 3_000, instruction: instruction, as: RewrittenText.self)
        return .result(value: rewrite.text, dialog: "\(rewrite.text)")
    }
}

enum RewriteTone: String, AppEnum {
    case professional = "Professional"
    case friendly = "Friendly"
    case direct = "Direct"

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Tone"
    static let caseDisplayRepresentations: [RewriteTone: DisplayRepresentation] = [
        .professional: "Professional",
        .friendly: "Friendly",
        .direct: "Direct"
    ]
}

@available(iOS 26, *)
struct WorkspaceShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: SummarizeTextIntent(),
            phrases: ["Summarize text with \(.applicationName)"],
            shortTitle: "Summarize Text",
            systemImageName: "text.alignleft"
        )
        AppShortcut(
            intent: RewriteTextIntent(),
            phrases: ["Rewrite text with \(.applicationName)"],
            shortTitle: "Rewrite Text",
            systemImageName: "pencil.line"
        )
    }
}

// Shortcuts passes the answer on to other apps. Asking for fixed fields keeps out openers
// such as "Sure, here is a revised version".
@available(iOS 26, *)
@Generable
private struct KeyPoints {
    @Guide(description: "The key points, one short sentence each", .maximumCount(6))
    var points: [String]
}

@available(iOS 26, *)
@Generable
private struct RewrittenText {
    @Guide(description: "The rewritten text only")
    var text: String
}

@available(iOS 26, *)
private enum WorkspaceIntentRunner {
    /// iOS gives a shortcut about 30 seconds, so the text must fit in one pass.
    static func run<Content: Generable>(
        _ text: String,
        limit: Int,
        instruction: String,
        as type: Content.Type
    ) async throws -> Content {
        let source = text.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            guard !source.isEmpty else { throw HomeImportError.noText }
            guard source.count <= limit else { throw HomeImportError.tooLong(limit: limit) }
            guard SystemLanguageModel.default.isAvailable else { throw WorkspaceError.unavailable }
            let session = LanguageModelSession(instructions: ChatRequest.defaultSystemPrompt)
            return try await session.respond(to: "\(instruction)\n\nSOURCE:\n\(source)", generating: type).content
        } catch {
            throw WorkspaceIntentError(message: FoundationChatBackend.backendError(for: error).localizedDescription)
        }
    }
}

/// Shortcuts shows an error's own text only when it has this conformance.
private struct WorkspaceIntentError: Error, CustomLocalizedStringResourceConvertible {
    let message: String
    var localizedStringResource: LocalizedStringResource { "\(message)" }
}
