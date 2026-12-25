// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AppKit
import AVFoundation

/// Boulder's speaking voice: a natural one made by Gemini, or one of the
/// voices on this Mac, which also steps in when Gemini cannot answer.
final class BoulderSpeech: NSObject, ObservableObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    static let shared = BoulderSpeech()

    struct Voice: Identifiable, Equatable, Codable {
        let id: String
        let name: String
        let accent: String
        var isStudio: Bool { id.hasPrefix(BoulderSpeech.studioMark) }
    }

    @Published private(set) var isSpeaking = false
    @Published private(set) var macVoices: [Voice] = []
    @Published private(set) var studioVoices: [Voice] = []
    /// Why the Mac's voice was used instead of the chosen one.
    @Published private(set) var note: String?
    @Published var voiceID: String { didSet { UserDefaults.standard.set(voiceID, forKey: Self.voiceKey) } }
    @Published var speed: Double { didSet { UserDefaults.standard.set(speed, forKey: "boulder.voiceSpeed") } }
    @Published var isMuted: Bool {
        didSet {
            UserDefaults.standard.set(isMuted, forKey: "boulder.muted")
            if isMuted { stop() }
        }
    }

    static let sample = "Hello, I'm Boulder. This is how I sound."
    private static let studioMark = "gemini:"
    private static let voiceKey = "boulder.voice"
    private static let listKey = "boulder.studioVoices"
    private static let model = "gemini-3.8-flash-tts"

    private let speaker = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    private var fetching: Task<Void, Never>?
    private var isLoadingVoices = false
    private var current: AVSpeechUtterance?
    private var startedAt = Date()
    private var afterwards: (() -> Void)?
    private var round = 0
    private var studioRestsUntil = Date.distantPast
    private var recordings: [String: Data] = [:]
    /// What is being said, so Boulder does not obey its own words.
    private(set) var currentText = ""

    private static let accents = [
        "en-US": "American", "en-GB": "British", "en-AU": "Australian", "en-IN": "Indian", "en-IE": "Irish",
        "en-ZA": "South African", "en-CA": "Canadian", "en-NZ": "New Zealand", "en-GB-u-sd-gbsct": "Scottish", "en-scotland": "Scottish"
    ]

    private override init() {
        voiceID = UserDefaults.standard.string(forKey: Self.voiceKey) ?? ""
        let pace = UserDefaults.standard.double(forKey: "boulder.voiceSpeed")
        speed = pace > 0 ? pace : 0.5
        isMuted = UserDefaults.standard.bool(forKey: "boulder.muted")
        super.init()
        speaker.delegate = self
        if let data = UserDefaults.standard.data(forKey: Self.listKey),
           let saved = try? JSONDecoder().decode([Voice].self, from: data) { studioVoices = saved }
        readMacVoices()
        // Freshly downloaded voices show up without a restart.
        NotificationCenter.default.addObserver(forName: AVSpeechSynthesizer.availableVoicesDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.readMacVoices()
        }
    }

    // MARK: - Voices

    /// Natural ones first, then the Mac's from best to plainest.
    var voices: [Voice] { (FlowbarSettings.shared.hasKey(for: .gemini) ? studioVoices : []) + macVoices }

    var accentNames: [String] {
        let found = Set(voices.map(\.accent))
        let first = ["British", "American"].filter(found.contains)
        return first + found.subtracting(first).sorted()
    }

    private func readMacVoices() {
        let all = AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("en") && !$0.voiceTraits.contains(.isNoveltyVoice) }
            .sorted { $0.quality.rawValue > $1.quality.rawValue }
        macVoices = all.map { (voice: AVSpeechSynthesisVoice) -> Voice in
            let grade: String
            switch voice.quality {
            case .premium: grade = "natural"
            case .enhanced: grade = "better"
            default: grade = "basic"
            }
            let name = voice.name.components(separatedBy: " (").first ?? voice.name
            return Voice(id: voice.identifier, name: "\(name), \(grade)", accent: Self.accents[voice.language] ?? voice.language)
        }
        chooseIfNeeded()
    }

    /// Until the user picks one: the best there is, British first.
    private func chooseIfNeeded() {
        guard UserDefaults.standard.string(forKey: Self.voiceKey) == nil else { return }
        let good = macVoices.filter { $0.name.hasSuffix("natural") }
        let studio = FlowbarSettings.shared.hasKey(for: .gemini) ? studioVoices : []
        // Each list with its British voices first.
        let wishes: [[Voice]] = [good, studio, macVoices].map { (list: [Voice]) -> [Voice] in
            list.filter { $0.accent == "British" } + list
        }
        guard let best = wishes.joined().first, best.id != voiceID else { return }
        voiceID = best.id
        // Setting it counts as a choice, and this was not one.
        UserDefaults.standard.removeObject(forKey: Self.voiceKey)
    }

    /// Asks Gemini which English voices it has.
    @MainActor
    func loadStudioVoices() async {
        let key = FlowbarSettings.shared.geminiAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, !isLoadingVoices else { return }
        isLoadingVoices = true
        defer { isLoadingVoices = false }
        var parts = URLComponents(string: "https://generativelanguage.googleapis.com/v1beta/voices")
        parts?.queryItems = ["en-GB", "en-US", "en-AU", "en-IN", "en-IE"].map { URLQueryItem(name: "language_code", value: $0) }
            + [URLQueryItem(name: "page_size", value: "400")]
        var found: [Voice] = []
        if let url = parts?.url {
            var request = URLRequest(url: url, timeoutInterval: 20)
            request.setValue(key, forHTTPHeaderField: "x-goog-api-key")
            if let (data, response) = try? await URLSession.shared.data(for: request), (response as? HTTPURLResponse)?.statusCode == 200,
               let body = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                var counts: [String: Int] = [:]
                for row in body["voices"] as? [[String: Any]] ?? [] {
                    func text(_ snake: String, _ camel: String) -> String { (row[snake] as? String) ?? (row[camel] as? String) ?? "" }
                    let id = text("id", "id")
                    let language = text("language_code", "languageCode")
                    guard !id.isEmpty, let accent = Self.accents[language], counts[accent, default: 0] < 12 else { continue }
                    counts[accent, default: 0] += 1
                    let gender = text("gender", "gender").lowercased()
                    let name = text("display_name", "displayName")
                    found.append(Voice(id: Self.studioMark + id, name: "\(name.isEmpty ? id : name), \(gender.isEmpty ? "" : gender + ", ")studio", accent: accent))
                }
            }
        }
        if found.isEmpty, studioVoices.isEmpty {
            // Its built-in ones, which are not tied to an accent.
            found = ["Charon", "Kore", "Sulafat", "Algieba", "Iapetus", "Achird", "Sadaltager", "Vindemiatrix"].map {
                Voice(id: Self.studioMark + $0, name: "\($0), studio", accent: "Gemini")
            }
        }
        guard !found.isEmpty else { return }
        studioVoices = found
        UserDefaults.standard.set(try? JSONEncoder().encode(found), forKey: Self.listKey)
        chooseIfNeeded()
    }

    func choose(_ voice: Voice) {
        voiceID = voice.id
        isMuted = false
        studioRestsUntil = .distantPast
        say(Self.sample)
    }

    static func openVoiceDownloads() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.Accessibility-Settings.extension?SpokenContent") else { return }
        NSWorkspace.shared.open(url)
    }

    // MARK: - Speaking

    /// Says something, replacing what is being said. `then` runs when it was
    /// said to the end, or right away while muted.
    func say(_ text: String, then: (() -> Void)? = nil) {
        stop()
        // Marks that only make sense on screen are not read out.
        let plain = text.replacingOccurrences(of: "\\[([^\\]]*)\\]\\([^)]*\\)", with: "$1", options: .regularExpression)
            .filter { !"*#`_|>".contains($0) }
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !isMuted, !plain.isEmpty else {
            then?()
            return
        }
        afterwards = then
        currentText = plain
        isSpeaking = true
        startedAt = Date()
        let key = FlowbarSettings.shared.geminiAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard voiceID.hasPrefix(Self.studioMark), !key.isEmpty, Date() > studioRestsUntil else { return sayWithMac(plain) }

        round += 1
        let current = round
        let name = String(voiceID.dropFirst(Self.studioMark.count))
        fetching = Task { @MainActor in
            var made = recordings[name + plain]
            if made == nil { made = await record(plain, voice: name, key: key) }
            guard current == round, !Task.isCancelled else { return }
            fetching = nil
            guard let sound = made, let player = try? AVAudioPlayer(data: sound) else { return sayWithMac(plain) }
            if recordings.count > 20 { recordings = [:] }
            recordings[name + plain] = sound
            self.player = player
            player.delegate = self
            player.enableRate = true
            player.rate = Float(min(max(speed / 0.5, 0.7), 1.3))
            if player.play() { note = nil } else {
                self.player = nil
                sayWithMac(plain)
            }
        }
    }

    private func sayWithMac(_ plain: String) {
        let words = AVSpeechUtterance(string: plain)
        let accent = voices.first { $0.id == voiceID }?.accent
        let spare = macVoices.first { $0.accent == accent } ?? macVoices.first
        let id = voiceID.hasPrefix(Self.studioMark) ? spare?.id : voiceID
        if let id, let voice = AVSpeechSynthesisVoice(identifier: id) { words.voice = voice }
        words.rate = Float(speed)
        current = words
        speaker.speak(words)
    }

    /// One recording from Gemini, as a WAV file. Nil when it cannot make one.
    @MainActor
    private func record(_ text: String, voice: String, key: String) async -> Data? {
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/interactions") else { return nil }
        let content: [String: Any] = ["type": "text", "text": text]
        let turn: [String: Any] = ["type": "user_input", "content": [content]]
        let body: [String: Any] = [
            "model": Self.model,
            "input": [turn],
            "response_format": ["type": "audio"],
            "generation_config": ["speech_config": [["voice": voice]]]
        ]
        var request = URLRequest(url: url, timeoutInterval: 25)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        guard let (data, response) = try? await URLSession.shared.data(for: request) else {
            if !Task.isCancelled { note = "Gemini's voice did not answer, so this is the Mac's." }
            return nil
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200, let answer = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sound = Self.sound(in: answer["steps"] ?? answer) else {
            // Not asked again right away: each try would only make the user wait.
            studioRestsUntil = Date().addingTimeInterval(status == 429 ? 1800 : 120)
            note = status == 429 ? "Gemini's voice limit is used up for now, so this is the Mac's voice."
                : "Gemini's voice did not work (error \(status)), so this is the Mac's."
            return nil
        }
        return sound
    }

    /// The first recording in an answer, wherever it sits.
    private static func sound(in value: Any) -> Data? {
        if let row = value as? [String: Any] {
            if let text = row["data"] as? String, let data = Data(base64Encoded: text), data.count > 200 { return data }
            for inner in row.values { if let data = sound(in: inner) { return data } }
        } else if let list = value as? [Any] {
            for inner in list { if let data = sound(in: inner) { return data } }
        }
        return nil
    }

    /// Some voices never report that they finished, which would keep Boulder from listening again.
    var isReallySpeaking: Bool {
        if isSpeaking, fetching == nil, player?.isPlaying != true, !speaker.isSpeaking, Date().timeIntervalSince(startedAt) > 3 { finished() }
        return isSpeaking
    }

    func stop() {
        round += 1
        fetching?.cancel()
        fetching = nil
        player?.stop()
        player = nil
        current = nil
        afterwards = nil
        currentText = ""
        if isSpeaking { isSpeaking = false }
        if speaker.isSpeaking { speaker.stopSpeaking(at: .immediate) }
    }

    private func finished() {
        let next = afterwards
        stop()
        next?()
    }

    func audioPlayerDidFinishPlaying(_ ended: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.player === ended else { return }
            self.finished()
        }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { [weak self] in
            // An earlier sentence that was cut off must not end the new one.
            guard let self, self.current === utterance else { return }
            self.finished()
        }
    }
}
