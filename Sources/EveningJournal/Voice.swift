import AVFoundation

/// The voices worth offering: those for the user's language, best first. Apple's novelty and
/// older synthetic voices are left out.
enum Voice {
    static var installed: [AVSpeechSynthesisVoice] {
        let locale = AVSpeechSynthesisVoice.currentLanguageCode()
        return AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.prefix(2) == locale.prefix(2) }
            .filter { !$0.identifier.hasPrefix("com.apple.speech.synthesis.voice") && !$0.identifier.hasPrefix("com.apple.eloquence") }
            .sorted {
                let a = ($0.quality.rawValue, $0.language == locale ? 1 : 0)
                let b = ($1.quality.rawValue, $1.language == locale ? 1 : 0)
                return a == b ? $0.name < $1.name : a > b
            }
    }

    /// The chosen voice, or the best one installed. A chosen voice that has been removed is ignored.
    static func current(chosen: String?) -> AVSpeechSynthesisVoice? {
        if let chosen, !chosen.isEmpty, let voice = AVSpeechSynthesisVoice(identifier: chosen) { return voice }
        if let best = installed.first, best.quality != .default { return best }
        return AVSpeechSynthesisVoice(language: AVSpeechSynthesisVoice.currentLanguageCode())
    }

    static func label(_ voice: AVSpeechSynthesisVoice) -> String {
        let place = Locale.current.localizedString(forRegionCode: String(voice.language.suffix(2))) ?? voice.language
        let quality = voice.quality == .premium ? "Premium" : voice.quality == .enhanced ? "Enhanced" : "Basic"
        let name = voice.name.replacingOccurrences(of: " (\(quality))", with: "")
        return "\(name), \(place) (\(quality))"
    }
}
