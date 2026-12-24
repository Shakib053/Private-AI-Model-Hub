import AVFoundation
import NaturalLanguage
import Observation
import OSLog

/// Reads one piece of text aloud at a time using the system voices.
@MainActor
@Observable
final class SpeechReader: NSObject {
    private(set) var speakingID: UUID?

    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private var currentUtterance: AVSpeechUtterance?

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func toggle(_ markdown: String, id: UUID) {
        let wasSpeaking = speakingID == id
        stop()
        guard !wasSpeaking else { return }

        let text = MarkdownParser.spokenText(in: markdown)
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice(for: text)

        // The default audio category is silenced by the Ring/Silent switch.
        // Speaking activates the session, so only the category is set here.
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: .duckOthers)
        } catch {
            AppLogger.app.error("Audio session failed: \(error.localizedDescription, privacy: .public)")
        }
        currentUtterance = utterance
        speakingID = id
        synthesizer.speak(utterance)
    }

    func stop() {
        guard speakingID != nil else { return }
        synthesizer.stopSpeaking(at: .immediate)
        finish()
    }

    private func finish() {
        currentUtterance = nil
        speakingID = nil
        Task {
            // Skipped when another message started right after this one.
            guard speakingID == nil else { return }
            await Self.releaseAudio()
        }
    }

    /// Lets other apps' audio return to full volume. Can block, so it stays off the main thread.
    @concurrent
    nonisolated private static func releaseAudio() async {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Nil keeps the voice the user chose in iOS settings for their own language.
    private func voice(for text: String) -> AVSpeechSynthesisVoice? {
        guard let language = NLLanguageRecognizer.dominantLanguage(for: text)?.rawValue,
              !AVSpeechSynthesisVoice.currentLanguageCode().hasPrefix(language) else { return nil }
        return AVSpeechSynthesisVoice(language: language)
    }
}

extension SpeechReader: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let finishedID = ObjectIdentifier(utterance)
        Task { @MainActor in
            // A late callback for replaced text must not end the current one.
            guard let currentUtterance, ObjectIdentifier(currentUtterance) == finishedID else { return }
            finish()
        }
    }
}
