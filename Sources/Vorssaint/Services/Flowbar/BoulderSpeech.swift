// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AVFoundation

/// Boulder's speaking voice, chosen from the ones on this Mac.
final class BoulderSpeech: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    static let shared = BoulderSpeech()

    struct Voice: Identifiable, Equatable {
        let id: String
        let name: String
        let accent: String
    }

    @Published private(set) var isSpeaking = false
    @Published var voiceID: String { didSet { UserDefaults.standard.set(voiceID, forKey: "boulder.voice") } }
    @Published var speed: Double { didSet { UserDefaults.standard.set(speed, forKey: "boulder.voiceSpeed") } }
    @Published var isMuted: Bool {
        didSet {
            UserDefaults.standard.set(isMuted, forKey: "boulder.muted")
            if isMuted { stop() }
        }
    }

    private let speaker = AVSpeechSynthesizer()
    private var current: AVSpeechUtterance?
    private var startedAt = Date()
    private var afterwards: (() -> Void)?

    private static let accents = [
        "en-US": "American", "en-GB": "British", "en-AU": "Australian", "en-IN": "Indian", "en-IE": "Irish",
        "en-ZA": "South African", "en-CA": "Canadian", "en-NZ": "New Zealand", "en-GB-u-sd-gbsct": "Scottish", "en-scotland": "Scottish"
    ]

    /// English voices by accent, the best sounding first, without the joke ones.
    let voices: [Voice]

    private override init() {
        let all = AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("en") && !$0.voiceTraits.contains(.isNoveltyVoice) }
            .sorted { $0.quality.rawValue > $1.quality.rawValue }
        let found = all.map { (voice: AVSpeechSynthesisVoice) -> Voice in
            let better = voice.quality == .default || voice.name.contains("(") ? "" : (voice.quality == .premium ? " (best)" : " (better)")
            return Voice(id: voice.identifier, name: voice.name + better, accent: Self.accents[voice.language] ?? voice.language)
        }
        voices = found
        let saved = UserDefaults.standard.string(forKey: "boulder.voice") ?? ""
        let usual = found.first(where: { $0.accent == "American" }) ?? found.first
        voiceID = found.contains(where: { $0.id == saved }) ? saved : (usual?.id ?? "")
        let pace = UserDefaults.standard.double(forKey: "boulder.voiceSpeed")
        speed = pace > 0 ? pace : 0.5
        isMuted = UserDefaults.standard.bool(forKey: "boulder.muted")
        super.init()
        speaker.delegate = self
    }

    var accentNames: [String] {
        let found = Set(voices.map(\.accent))
        let first = ["American", "British"].filter(found.contains)
        return first + found.subtracting(first).sorted()
    }

    /// The text without marks that only make sense on screen, in the chosen voice.
    func utterance(_ text: String) -> AVSpeechUtterance {
        let plain = text.replacingOccurrences(of: "\\[([^\\]]*)\\]\\([^)]*\\)", with: "$1", options: .regularExpression)
            .filter { !"*#`_|>".contains($0) }
        let words = AVSpeechUtterance(string: plain)
        if let voice = AVSpeechSynthesisVoice(identifier: voiceID) { words.voice = voice }
        words.rate = Float(speed)
        return words
    }

    /// Says something, replacing what is being said. `then` runs when it was
    /// said to the end, or right away while muted.
    func say(_ text: String, then: (() -> Void)? = nil) {
        stop()
        guard !isMuted, !text.isEmpty else {
            then?()
            return
        }
        let words = utterance(text)
        current = words
        afterwards = then
        isSpeaking = true
        startedAt = Date()
        speaker.speak(words)
    }

    /// Some voices never report that they finished, which would keep Boulder from listening again.
    var isReallySpeaking: Bool {
        if isSpeaking, !speaker.isSpeaking, Date().timeIntervalSince(startedAt) > 3 { stop() }
        return isSpeaking
    }

    func stop() {
        current = nil
        afterwards = nil
        isSpeaking = false
        if speaker.isSpeaking { speaker.stopSpeaking(at: .immediate) }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { [weak self] in
            // An earlier sentence that was cut off must not end the new one.
            guard let self, self.current === utterance else { return }
            let next = self.afterwards
            self.current = nil
            self.afterwards = nil
            self.isSpeaking = false
            next?()
        }
    }
}
