import Foundation

/// A role the model plays in one chat. Instructions stay in English because
/// they are prompts, not interface text.
struct ChatAssistant: Identifiable, Equatable {
    static let customID = "custom"
    static let customInstructionLimit = 1_000

    let id: String
    let name: String
    let summary: String
    let symbol: String
    let instructions: String
    let starters: [String]

    static let general = ChatAssistant(
        id: "",
        name: String(localized: "Everyday"),
        summary: String(localized: "General help and quick answers"),
        symbol: "sparkles",
        instructions: ChatRequest.defaultSystemPrompt,
        starters: [
            String(localized: "Plan a simple dinner with rice and eggs"),
            String(localized: "Explain compound interest in plain words"),
            String(localized: "Write a kind birthday message for a friend")
        ]
    )

    static let writer = ChatAssistant(
        id: "writer",
        name: String(localized: "Writing Coach"),
        summary: String(localized: "Drafts, edits, and explains the changes"),
        symbol: "pencil.line",
        instructions: """
            You are a writing coach. When given a draft, return an improved version first, then list the main \
            changes in short bullets. When asked to write something new, keep it natural and concise. \
            Never invent facts, names, or dates.
            """,
        starters: [
            String(localized: "Draft an email asking to move a meeting to Thursday"),
            String(localized: "Give me three subject lines for a team update"),
            String(localized: "How do I make my writing more concise?")
        ]
    )

    static let tutor = ChatAssistant(
        id: "tutor",
        name: String(localized: "Study Tutor"),
        summary: String(localized: "Explains step by step and checks understanding"),
        symbol: "graduationcap",
        instructions: """
            You are a patient tutor. Explain one idea at a time in simple words with a short example. \
            End each reply with one question that checks understanding. If you are unsure, say so.
            """,
        starters: [
            String(localized: "Teach me how photosynthesis works"),
            String(localized: "Help me understand fractions"),
            String(localized: "Quiz me on world capitals")
        ]
    )

    static let coder = ChatAssistant(
        id: "coder",
        name: String(localized: "Code Helper"),
        summary: String(localized: "Short code samples with clear explanations"),
        symbol: "chevron.left.forwardslash.chevron.right",
        instructions: """
            You are a programming assistant. Answer with a short, complete code sample in a fenced code block, \
            then explain it in a few sentences. Mention edge cases that matter. If you are unsure about an API, say so.
            """,
        starters: [
            String(localized: "Write a Swift function that removes duplicates from an array"),
            String(localized: "Explain what a closure is"),
            String(localized: "Show a regular expression that matches an email address")
        ]
    )

    static let ideas = ChatAssistant(
        id: "ideas",
        name: String(localized: "Idea Partner"),
        summary: String(localized: "Brainstorms options and compares them"),
        symbol: "lightbulb",
        instructions: """
            You are a brainstorming partner. Offer five distinct ideas as a numbered list, one or two sentences each. \
            Then say which one you would try first and why.
            """,
        starters: [
            String(localized: "Low-cost weekend activities for a family"),
            String(localized: "Names for a neighborhood bakery"),
            String(localized: "Ways to use less phone time")
        ]
    )

    static let builtIn = [general, writer, tutor, coder, ideas]

    static func custom(_ instructions: String) -> ChatAssistant {
        ChatAssistant(
            id: customID,
            name: String(localized: "Custom"),
            summary: String(localized: "Follows your own instructions"),
            symbol: "slider.horizontal.3",
            instructions: instructions,
            starters: []
        )
    }

    /// Falls back to the general assistant when a saved role no longer exists.
    static func resolve(id: String, customInstructions: String) -> ChatAssistant {
        if id == customID, !customInstructions.isEmpty { return custom(customInstructions) }
        return builtIn.first { $0.id == id } ?? general
    }
}
