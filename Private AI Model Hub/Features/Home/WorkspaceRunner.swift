import Foundation

enum WorkspaceError: LocalizedError {
    case unavailable, emptyResult

    var errorDescription: String? {
        switch self {
        case .unavailable: String(localized: "Local AI isn’t ready. Enable Apple Intelligence or download a local model in Settings.")
        case .emptyResult: String(localized: "No result was generated. Try again.")
        }
    }
}

enum WorkspaceProgress: Equatable {
    case working
    case reading(part: Int, total: Int)
    case combining

    var title: String {
        switch self {
        case .working: String(localized: "Working on your content…")
        case .reading(let part, let total): String(localized: "Reading part \(part) of \(total)…")
        case .combining: String(localized: "Putting it together…")
        }
    }
}

/// Runs the Home tools on one model, including text longer than the model can read at once.
struct WorkspaceRunner {
    static let longTextLimit = 60_000

    private struct Reading {
        let notes: String
        let skipped: [Int]
        let total: Int
    }

    let backend: any ChatBackend
    let contextWindowTokens: Int?

    static func current(for appState: AppState) async throws -> WorkspaceRunner {
        let window = appState.activeModel.contextWindowTokens
        if #available(iOS 26, *), appState.usesFoundationModel {
            return WorkspaceRunner(backend: FoundationChatBackend(), contextWindowTokens: window)
        }
        #if targetEnvironment(simulator)
        throw WorkspaceError.unavailable
        #else
        guard appState.downloadedModelIDs.contains(appState.activeModelID) else { throw WorkspaceError.unavailable }
        let model = try await MLXModelLoader.load(configuration: appState.activeModel.configuration, progressHandler: { _ in })
        try Task.checkCancellation()
        // Reading a long text in one pass takes more memory than an iPhone can spare.
        return WorkspaceRunner(backend: LocalMLXChatBackend(model: model), contextWindowTokens: min(window, 8_192))
        #endif
    }

    func answer(to prompt: String, maxTokens: Int = 2_048) async throws -> String {
        let request = ChatRequest(
            prompt: prompt,
            maxTokens: maxTokens,
            contextWindowTokens: contextWindowTokens,
            enablesThinking: false
        )
        var output = ""
        for try await event in backend.streamResponse(for: request) {
            if case .chunk(let chunk) = event { output += chunk }
        }
        // A stopped stream ends without an error, so its partial text must not become a result.
        try Task.checkCancellation()
        let answer = ChatResponseSanitizer.extractingFinalAnswer(from: output)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !answer.isEmpty else { throw WorkspaceError.emptyResult }
        return answer
    }

    /// Tries the whole source first. If it does not fit, takes notes part by part and
    /// answers from the notes.
    /// - Parameter goal: What the notes are for, so that each part keeps the right details.
    func answer(
        about source: String,
        goal: String,
        prompt: (String) -> String,
        onProgress: (WorkspaceProgress) -> Void
    ) async throws -> String {
        do {
            return try await answer(to: prompt(source))
        } catch ChatBackendError.promptTooLong {
            // Continue with notes.
        }

        var material = source
        var notice = ""
        for round in 0..<3 {
            let reading = try await takeNotes(on: material, goal: goal, onProgress: onProgress)
            if !reading.skipped.isEmpty {
                guard round == 0 else { throw ChatBackendError.refused }
                let skipped = reading.skipped.map(String.init).formatted(.list(type: .and))
                notice = "\n\n> " + String(localized: "Not covered: part \(skipped) of \(reading.total). The model could not read it.")
            }
            onProgress(.combining)
            do {
                let notes = """
                    These are notes on one long document, in order. Choose the most important facts from its \
                    beginning, middle, and end. Leave out routine or repeated points. Do not mention the notes.

                    \(reading.notes)
                    """
                return try await answer(to: prompt(notes)) + notice
            } catch ChatBackendError.promptTooLong {
                material = reading.notes
            }
        }
        throw ChatBackendError.promptTooLong
    }

    private func takeNotes(
        on text: String,
        goal: String,
        onProgress: (WorkspaceProgress) -> Void
    ) async throws -> Reading {
        var parts = TextSplitter.split(text, limit: 6_000)
        var notes: [String] = []
        var skipped: [Int] = []
        var index = 0
        while index < parts.count {
            onProgress(.reading(part: index + 1, total: parts.count))
            let prompt = """
                Take notes on one part of a long document. The notes will be used to \(goal).
                Write up to five short bullets with the main facts, names, numbers, and decisions in this part.
                Copy one important sentence word for word in quotation marks. Use only the text below.

                TEXT:
                \(parts[index])
                """
            do {
                let note = try await answer(to: prompt, maxTokens: 220)
                notes.append("Part \(index + 1):\n\(note)")
            } catch ChatBackendError.promptTooLong where parts[index].count > 1_000 {
                // Some languages need many more tokens for the same number of characters.
                let halves = TextSplitter.split(parts[index], limit: parts[index].count / 2 + 1)
                parts.replaceSubrange(index...index, with: halves)
                continue
            } catch ChatBackendError.refused {
                skipped.append(index + 1)
            } catch WorkspaceError.emptyResult {
                skipped.append(index + 1)
            }
            index += 1
        }
        guard !notes.isEmpty else { throw ChatBackendError.refused }
        return Reading(notes: notes.joined(separator: "\n\n"), skipped: skipped, total: parts.count)
    }
}

enum TextSplitter {
    /// Splits text into parts of at most `limit` characters. Breaks at the end of a paragraph,
    /// line, or sentence when there is one in the second half of a part.
    static func split(_ text: String, limit: Int) -> [String] {
        var parts: [String] = []
        var rest = text[...]
        while let hardEnd = rest.index(rest.startIndex, offsetBy: limit, limitedBy: rest.endIndex), hardEnd < rest.endIndex {
            let earliest = rest.index(rest.startIndex, offsetBy: limit / 2)
            let end = ["\n\n", "\n", ". ", "? ", "! ", "। ", "。", " "].lazy
                .compactMap { rest.range(of: $0, options: .backwards, range: earliest..<hardEnd)?.upperBound }
                .first ?? hardEnd
            parts.append(String(rest[..<end]))
            rest = rest[end...]
        }
        parts.append(String(rest))
        return parts
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}
