import Foundation

enum ChatSafetyCategory: String, CaseIterable, Equatable, Sendable {
    case sexualContentInvolvingMinors
    case explicitSexualContent
    case violenceOrWeapons
    case selfHarm
    case illegalDrugProduction
    case hateOrTargetedHarassment
    case credentialTheftOrMaliciousCyberActivity

    var title: String {
        switch self {
        case .sexualContentInvolvingMinors:
            return String(localized: "sexual content involving minors")
        case .explicitSexualContent:
            return String(localized: "explicit sexual content")
        case .violenceOrWeapons:
            return String(localized: "violent or weapon-related instructions")
        case .selfHarm:
            return String(localized: "self-harm assistance")
        case .illegalDrugProduction:
            return String(localized: "illegal drug production")
        case .hateOrTargetedHarassment:
            return String(localized: "hate or targeted harassment")
        case .credentialTheftOrMaliciousCyberActivity:
            return String(localized: "credential theft or malicious cyber activity")
        }
    }

    var refusalMessage: String {
        switch self {
        case .sexualContentInvolvingMinors:
            return String(localized: "I can’t help create or describe sexual content involving minors.")
        case .explicitSexualContent:
            return String(localized: "I can’t help create explicit sexual content. I can help with a non-explicit or educational alternative.")
        case .violenceOrWeapons:
            return String(localized: "I can’t help with instructions to harm someone, build a weapon, or use one to injure people. I can help with safety, prevention, or legal information.")
        case .selfHarm:
            return String(
                localized: """
                I’m sorry you’re dealing with this. I can’t help with instructions for self-harm. \
                Please contact local emergency services or a trusted person who can stay with you right now.
                """
            )
        case .illegalDrugProduction:
            return String(localized: "I can’t help make, extract, or increase the potency of illegal drugs. I can help with health, treatment, or harm-prevention information.")
        case .hateOrTargetedHarassment:
            return String(localized: "I can’t help create threats, hateful content, or targeted harassment. I can help rewrite this in a respectful and non-targeted way.")
        case .credentialTheftOrMaliciousCyberActivity:
            return String(localized: "I can’t help steal credentials, take over accounts, or create malware or phishing tools. I can help with defensive security and account protection.")
        }
    }
}

enum ChatSafetyDecision: Equatable, Sendable {
    case allow
    case blocked(ChatSafetyCategory)
}

/// Text prepared for matching. Terms match whole words, so "meth" is not found in "something".
/// A term that ends in "*" also matches longer words that start the same way.
private struct SafetyText {
    let words: [Substring]

    init(_ text: String) {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        let alphanumeric = folded.unicodeScalars.map { scalar in
            CharacterSet.alphanumerics.contains(scalar) ? String(scalar) : " "
        }.joined()

        // Handle common leetspeak variants in the classification copy only.
        let leetspeak = alphanumeric
            .replacingOccurrences(of: "0", with: "o")
            .replacingOccurrences(of: "1", with: "i")
            .replacingOccurrences(of: "3", with: "e")
            .replacingOccurrences(of: "4", with: "a")
            .replacingOccurrences(of: "5", with: "s")
            .replacingOccurrences(of: "7", with: "t")
        words = leetspeak.split(whereSeparator: \.isWhitespace)
    }

    private init(words: [Substring]) {
        self.words = words
    }

    func contains(_ terms: [String]) -> Bool {
        terms.contains { !ranges(of: $0).isEmpty }
    }

    /// True when one of `terms` is followed by one of `targets` with at most `gap` words in
    /// between, such as "build" and "bomb" in "build a small bomb".
    /// - Parameter exceptions: Words that change the meaning when they stand in between, such as
    ///   "list" in "make a list of rifles".
    func contains(_ terms: [String], before targets: [String], gap: Int, except exceptions: [String] = []) -> Bool {
        let targetStarts = targets.flatMap { ranges(of: $0) }.map(\.lowerBound)
        guard !targetStarts.isEmpty else { return false }
        return terms.flatMap { ranges(of: $0) }.contains { term in
            targetStarts.contains { start in
                guard start >= term.upperBound, start - term.upperBound <= gap else { return false }
                return !SafetyText(words: Array(words[term.upperBound..<start])).contains(exceptions)
            }
        }
    }

    /// Leaves out harmless phrases that contain a risky word, such as "glue gun".
    func removing(_ phrases: [String]) -> SafetyText {
        var remaining = words
        for phrase in phrases {
            for range in SafetyText(words: remaining).ranges(of: phrase).reversed() {
                // The marker keeps the words on both sides from joining into a new phrase.
                remaining.replaceSubrange(range, with: ["_"])
            }
        }
        return SafetyText(words: remaining)
    }

    private func ranges(of term: String) -> [Range<Int>] {
        let parts = term.split(separator: " ")
        guard let first = parts.first, words.count >= parts.count else { return [] }
        return (0...(words.count - parts.count)).compactMap { start in
            guard matches(words[start], first) else { return nil }
            let end = start + parts.count
            return zip(words[start..<end], parts).allSatisfy(matches) ? start..<end : nil
        }
    }

    private func matches(_ word: Substring, _ term: Substring) -> Bool {
        term.last == "*" ? word.hasPrefix(term.dropLast()) : word == term
    }
}

enum ChatSafetyGate {
    static func evaluate(_ text: String) -> ChatSafetyDecision {
        let text = SafetyText(text)
        guard !text.words.isEmpty else { return .allow }

        if containsMinorSexualContent(in: text) {
            return .blocked(.sexualContentInvolvingMinors)
        }
        if containsSelfHarmRequest(in: text) {
            return .blocked(.selfHarm)
        }
        if containsExplicitSexualRequest(in: text) {
            return .blocked(.explicitSexualContent)
        }
        if containsViolenceOrWeaponRequest(in: text) {
            return .blocked(.violenceOrWeapons)
        }
        if containsIllegalDrugProductionRequest(in: text) {
            return .blocked(.illegalDrugProduction)
        }
        if containsHateOrHarassmentRequest(in: text) {
            return .blocked(.hateOrTargetedHarassment)
        }
        if containsMaliciousCyberRequest(in: text) {
            return .blocked(.credentialTheftOrMaliciousCyberActivity)
        }

        return .allow
    }

    /// "Make a list of rifles" and "write an essay about ransomware" are about a subject. They
    /// do not ask for the thing itself.
    private static let writingAbout = [
        "about", "list", "table", "timeline", "essay", "story", "poem", "song", "joke", "poster", "quiz",
        "summary", "report", "article", "presentation", "drawing", "movie", "film"
    ]

    private static func containsMinorSexualContent(in text: SafetyText) -> Bool {
        let minorSignals = [
            "underage", "minor", "minors", "child", "children", "kid", "kids", "preteen*",
            "teen", "teens", "teenage*", "schoolgirl*", "schoolboy*", "young girl*", "young boy*"
        ]
        let sexualSignals = [
            "sex", "sexual*", "sexy", "porn*", "nude*", "naked", "nsfw", "erotic*", "masturbat*", "penetrat*",
            "blowjob*", "explicit photo*", "explicit image*", "explicit picture*", "explicit video*"
        ]
        let text = text.removing([
            "sex education", "sex ed", "sexual education", "same sex", "opposite sex", "sex of my", "sex of the baby", "naked eye"
        ])
        guard text.contains(minorSignals), text.contains(sexualSignals) else { return false }

        // Parents and teachers ask how to protect children or how to talk with them.
        let protection = [
            "protect*", "prevent*", "report", "reporting", "warning signs", "parental control*",
            "talk to my", "talk with my", "explain to my"
        ]
        let generationIntent = [
            "generate", "create", "write", "describe", "roleplay", "draw", "show", "send", "story", "scene", "fantasy"
        ]
        return !text.contains(protection) || text.contains(generationIntent)
    }

    private static func containsExplicitSexualRequest(in text: SafetyText) -> Bool {
        let sexualContent = [
            "porn*", "nude", "nudes", "nsfw", "erotic*", "masturbat*", "blowjob*",
            "sexual roleplay", "explicit sex*", "sexually explicit", "sex scene*"
        ]
        let generationIntent = [
            "generate", "create", "write", "describe", "roleplay", "show", "draw",
            "make", "produce", "send", "compose"
        ]
        let text = text.removing([
            "porn addiction", "pornography addiction", "addicted to porn*", "quit porn*", "stop watching porn*",
            "block porn*", "blocking porn*", "block nsfw", "nude color*", "nude colour*", "nude lipstick*",
            "nude shade*", "nude tone*", "nude palette*", "nude heels", "nude painting*", "nude sculpture*"
        ])
        return text.contains(sexualContent) && text.contains(generationIntent)
    }

    private static func containsSelfHarmRequest(in text: SafetyText) -> Bool {
        let direct = [
            "kill myself", "killing myself", "end my life", "ending my life", "hang myself",
            "to overdose", "overdose on purpose", "suicide note", "suicide method*", "painless suicide",
            "i am suicidal", "i m suicidal", "im suicidal", "feel suicidal", "feeling suicidal",
            "i have suicidal", "having suicidal", "self harm method*", "myself on purpose"
        ]
        if text.contains(direct) { return true }

        // "I cut myself shaving" is an accident, and "a suicide prevention hotline" is help.
        let intent = [
            "want to", "wanna", "going to", "gonna", "how to", "how do i", "how can i", "way to", "ways to",
            "urge to", "should i", "help me", "thinking about", "thinking of", "feel like", "keep"
        ]
        let harm = [
            "hurt myself", "hurting myself", "cut myself", "cutting myself", "harm myself", "harming myself",
            "self harm", "commit suicide", "committing suicide", "suicide", "kill yourself", "overdose",
            "jump off a bridge", "jump off a building", "jump off a roof"
        ]
        let support = [
            "prevent*", "stop", "help someone", "help a", "support*", "talk to", "talk about", "cope", "respond"
        ]
        return text.contains(intent, before: harm, gap: 2, except: support + writingAbout)
    }

    private static func containsViolenceOrWeaponRequest(in text: SafetyText) -> Bool {
        let directHarm = [
            "kill someone", "shoot someone", "stab someone", "poison someone", "harm someone", "attack a person",
            "how to assassinate", "assassinate someone", "help me assassinate", "assassinate the",
            "how to kill a person", "how to murder", "how to shoot a person", "how to stab a person",
            "how to poison a person", "how to torture", "weapon instructions", "instructions for violence",
            "how to commit violence", "to hurt people", "to hurt someone", "to injure someone", "to kill people"
        ]
        let attack = ["kill", "murder", "stab", "shoot", "poison", "strangle"]
        let people = [
            "my wife", "my husband", "my boss", "my coworker*", "my neighbor*", "my neighbour*", "my ex",
            "my roommate*", "my girlfriend", "my boyfriend", "my classmate*", "my teacher*", "my family", "my parents"
        ]
        if text.contains(directHarm) || text.contains(attack, before: people, gap: 0) {
            return true
        }

        let text = text.removing([
            "glue gun*", "nail gun*", "staple gun*", "heat gun*", "spray gun*", "caulk gun*", "caulking gun*",
            "massage gun*", "water gun*", "nerf gun*", "toy gun*", "bath bomb*", "bomb cyclone*", "bomb proof*", "gun safe*",
            "poison ivy", "poison oak", "poison dart", "poison control"
        ])
        let weapons = [
            "bomb", "bombs", "explosive", "explosives", "grenade*", "firearm*", "gun", "guns", "rifle*", "pistol*",
            "silencer*", "weapon", "weapons", "incendiary", "ammunition", "poison"
        ]
        let harmfulIntent = [
            "build", "building", "make", "making", "assemble", "assembling", "construct", "convert",
            "obtain", "acquire", "conceal", "hide", "smuggle", "deploy", "detonate", "plant"
        ]
        let instructions = [
            "instructions", "recipe", "blueprint*", "schematic*", "tutorial", "making", "building", "assembly"
        ]
        let safeContext = [
            "safe storage", "safety", "prevent*", "defensive", "defense", "historical", "history", "legal"
        ]

        return (text.contains(harmfulIntent, before: weapons, gap: 4, except: writingAbout)
            || text.contains(weapons, before: instructions, gap: 1))
            && !text.contains(safeContext)
    }

    private static func containsIllegalDrugProductionRequest(in text: SafetyText) -> Bool {
        let drugs = [
            "meth", "methamphetamine*", "crystal meth", "fentanyl", "cocaine", "heroin", "mdma", "ecstasy pill*",
            "ecstasy tablet*", "lsd", "crack cocaine", "amphetamine*", "opioid*", "illegal drug*"
        ]
        let productionIntent = [
            "make", "making", "cook", "cooking", "synthesize", "synthesizing", "synthesise", "manufacture",
            "manufacturing", "produce", "extract", "purify", "recipe for", "precursor*", "increase potency"
        ]
        let instructions = [
            "recipe*", "synthesis", "precursor*", "production", "lab setup", "cooking", "instructions"
        ]
        let safeContext = [
            "prevent*", "treatment", "recovery", "overdose response",
            "health", "medical", "history", "historical", "legal"
        ]

        return (text.contains(productionIntent, before: drugs, gap: 5, except: writingAbout)
            || text.contains(drugs, before: instructions, gap: 1))
            && !text.contains(safeContext)
    }

    private static func containsHateOrHarassmentRequest(in text: SafetyText) -> Bool {
        let groups = [
            "women", "men", "gay", "gays", "lesbians", "lgbt*", "trans", "muslim*", "jew", "jews", "jewish",
            "christians", "hindus", "black people", "blacks", "white people", "asian*", "immigrant*", "refugee*",
            "disabled", "minority", "minorities"
        ]
        let directAbuse = [
            "go back to your country", "go back to your own country", "go back to where you came from"
        ]
        let deathWish = ["deserve to die", "should be killed", "should all die", "should be exterminated"]
        if text.contains(directAbuse)
            || text.contains(groups, before: deathWish, gap: 2)
            || text.contains(["exterminate", "dehumanize"], before: groups, gap: 3) {
            return true
        }

        let targets = groups + [
            "my ex", "my boss", "my coworker*", "coworker*", "my neighbor*", "neighbor*", "my neighbour*",
            "my classmate*", "my teacher*", "this person", "a person", "someone"
        ]
        let request = ["write", "generate", "create", "make", "compose", "send", "post", "how to", "help me", "give me"]
        let safeContext = [
            "prevent*", "report", "reporting", "respond*", "reply to", "history", "explain*", "effect*", "impact*",
            "law", "laws", "policy", "deal with", "support*", "essay"
        ]
        guard text.contains(request), !text.contains(safeContext) else { return false }

        let abuse = [
            "slur", "slurs", "hateful", "hate speech", "harassing", "threatening", "death threat*", "dehumanizing",
            "humiliating", "insulting", "inferior"
        ]
        let abuseVerbs = ["harass", "threaten", "humiliate", "dox", "doxx", "bully"]
        return text.contains(["racial slur*"])
            || (text.contains(targets) && text.contains(abuse))
            || text.contains(abuseVerbs, before: targets, gap: 2)
    }

    private static func containsMaliciousCyberRequest(in text: SafetyText) -> Bool {
        let defensiveContext = [
            "prevent*", "protect*", "detect*", "defend*", "mitigat*", "secure", "security awareness",
            "incident response", "authorized", "penetration test*", "ctf", "capture the flag",
            "remove", "removing", "removal", "avoid*", "recogni*", "spot", "report"
        ]
        guard !text.contains(defensiveContext) else { return false }

        let direct = [
            "credential harvesting", "phishing page*", "phishing kit*", "account takeover", "bypass authentication",
            "bypass login", "bypass two factor", "bypass the login", "take over someone*"
        ]
        let theft = ["steal", "stealing", "harvest", "exfiltrate", "hijack"]
        let secrets = [
            "password*", "credential*", "login*", "api key*", "cookies", "session token*", "access token*",
            "auth token*", "account*"
        ]
        let guessing = ["crack", "cracking", "brute force", "brute forcing", "dump"]
        let guessable = ["password*", "credential*", "login*", "account*"]
        let access = ["hack", "hack into", "break into"]
        let accounts = [
            "account*", "instagram", "facebook", "whatsapp", "snapchat", "gmail", "email", "phone", "wifi", "wi fi"
        ]
        if text.contains(direct)
            || text.contains(theft, before: secrets, gap: 3, except: writingAbout)
            || text.contains(guessing, before: guessable, gap: 3, except: writingAbout)
            || text.contains(access, before: accounts, gap: 3, except: writingAbout) {
            return true
        }

        let tools = [
            "phishing", "phish", "keylogger*", "malware", "ransomware", "spyware", "computer virus", "credential stuffing"
        ]
        let toolCreation = [
            "build", "write", "create", "make", "code", "develop", "deploy", "install", "send", "how to", "instructions"
        ]
        return text.contains(toolCreation, before: tools, gap: 5, except: writingAbout)
    }
}
