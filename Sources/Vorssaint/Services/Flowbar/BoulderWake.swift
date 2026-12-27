// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AppKit
import AVFoundation
import Speech

/// The words that end whatever Boulder is doing.
enum BoulderStop {
    private static let ends = [
        "stop", "stop it", "stop that", "stop now", "stop talking", "never mind", "nevermind", "cancel", "cancel that",
        "enough", "thats enough", "be quiet", "thats it", "im done", "were done", "youre done"
    ]
    /// Only when nothing else was said, since they also occur in ordinary sentences.
    private static let politeEnds = ["thats all", "thank you", "thanks", "no thanks", "no thank you", "bye", "goodbye", "done", "all done", "end", "quit"]
    private static let filler: Set<String> = ["hey", "ok", "okay", "yeah", "yes", "boulder", "bolder", "please", "now", "just", "and", "so", "um", "uh", "well"]

    static func words(_ text: String) -> [String] {
        text.lowercased().filter { $0.isLetter || $0.isNumber || $0.isWhitespace }.split(whereSeparator: \.isWhitespace).map(String.init)
    }

    /// True when the whole sentence only says to stop, such as "yeah, never mind".
    static func isWhole(_ text: String) -> Bool {
        var said = words(text)
        while let first = said.first, filler.contains(first) { said.removeFirst() }
        while let last = said.last, filler.contains(last) { said.removeLast() }
        let rest = said.joined(separator: " ")
        return !rest.isEmpty && (ends + politeEnds + ["stop stop", "stop stop stop"]).contains(rest)
    }

    /// The stop word that a longer stretch of talk ends with.
    static func ending(of text: String) -> String? {
        let said = words(text).joined(separator: " ")
        return ends.first { said == $0 || said.hasSuffix(" " + $0) }
    }

    /// Ends the job, the talking, the lesson and the question under way.
    static func everything() {
        BoulderHands.shared.stop()
        BoulderGuide.shared.cancel()
        BoulderTalk.shared.stop()
        BoulderBoard.shared.close()
        BoulderSpeech.shared.stop()
        if FlowbarAIService.shared.isBusy { FlowbarAIService.shared.stop() }
        BoulderBuddy.shared.dismissNotice()
        if BoulderBuddy.shared.card == .voice { BoulderBuddy.shared.card = .closed }
        NSSound(named: "Bottle")?.play()
        FlowerHaptics.step()
    }
}

/// Listens for "Boulder" while it is switched on, then takes the sentence
/// after it. While Boulder works or talks, a plain "stop" is enough. Speech is recognized on this Mac only; nothing is kept or sent
/// until the name was said.
final class BoulderWake: ObservableObject {
    static let shared = BoulderWake()

    /// Off until the user turns it on, since it keeps the microphone open.
    @Published var isOn: Bool {
        didSet {
            UserDefaults.standard.set(isOn, forKey: "boulder.wake")
            problem = nil
            if !isOn { halt() }
        }
    }
    /// Heard its name and now takes the request.
    @Published private(set) var isAwake = false
    @Published private(set) var command = ""
    @Published private(set) var problem: String?
    /// The last few words heard, shown in Settings and kept nowhere.
    @Published private(set) var lastWords = ""
    @Published private(set) var isListening = false

    /// Hands sound from the audio thread to the current recognition.
    private final class Feed {
        private let lock = NSLock()
        private var request: SFSpeechAudioBufferRecognitionRequest?
        private var lastSound = Date()

        /// When sound last came in. A microphone can fall silent without an error.
        var heardAt: Date {
            lock.lock()
            defer { lock.unlock() }
            return lastSound
        }

        func set(_ next: SFSpeechAudioBufferRecognitionRequest?) {
            lock.lock()
            let old = request
            request = next
            lastSound = Date()
            lock.unlock()
            old?.endAudio()
        }

        func append(_ buffer: AVAudioPCMBuffer) {
            lock.lock()
            request?.append(buffer)
            lastSound = Date()
            lock.unlock()
        }
    }

    /// A new one each time: an old one can keep a wrong format after other apps used the microphone.
    private var engine: AVAudioEngine?
    private let feed = Feed()
    private var recognizer: SFSpeechRecognizer?
    private var task: SFSpeechRecognitionTask?
    private var timer: Timer?
    private var round = 0
    private var isAsking = false
    private var isSuspended = false
    private var isLocked = false
    private var startedAt = Date()
    private var lastChange = Date()
    private var restUntil = Date.distantPast
    /// The words before a pause. Recognition can start over after one.
    private var kept = ""
    private var hasName = false
    private var wasActive = false
    /// Until then a request counts without the name, since one was just given.
    private var followUntil = Date.distantPast
    private var hasText = false

    private init() {
        isOn = UserDefaults.standard.bool(forKey: "boulder.wake")
        let center = DistributedNotificationCenter.default()
        center.addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            self?.isLocked = true
            self?.halt()
        }
        center.addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            self?.isLocked = false
        }
    }

    func start() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in self?.tick() }
    }

    /// Frees the microphone for something else that listens.
    func rest(_ seconds: TimeInterval = 2) {
        restUntil = Date().addingTimeInterval(seconds)
        halt()
    }

    /// Takes requests without the name for a while.
    func keepListening() { followUntil = Date().addingTimeInterval(30) }

    /// Listens for a request right now, as if its name was said.
    func summon() {
        guard isOn else { return BoulderTalk.shared.start() }
        guard !isAwake, !isMicrophoneTaken else { return }
        if task == nil || engine?.isRunning != true { listen() } else { recognize() }
        guard task != nil else { return }
        wakeUp()
    }

    private func wakeUp() {
        isAwake = true
        lastChange = Date()
        // Speaking its name interrupts it.
        if BoulderSpeech.shared.isSpeaking { BoulderBoard.shared.stopTalking() }
        BoulderTalk.shared.stop()
        NSSound(named: "Pop")?.play()
        FlowerHaptics.alert()
    }

    func setSuspended(_ suspended: Bool) {
        isSuspended = suspended
        if suspended { halt() }
    }

    // MARK: - Listening

    /// Something else is using the microphone.
    private var isMicrophoneTaken: Bool {
        FlowbarVoice.shared.isListening || BoulderGuide.shared.phase == .listening || BoulderTalk.shared.phase == .listening
    }

    /// There is something to stop.
    private var isActive: Bool {
        BoulderHands.shared.isWorking || BoulderSpeech.shared.isReallySpeaking || BoulderGuide.shared.phase == .thinking
            || BoulderTalk.shared.phase == .thinking || BoulderTalk.shared.phase == .speaking || FlowbarAIService.shared.isBusy
    }

    private func tick() {
        // Voice mode was started on purpose, so there "stop" works without the switch.
        guard isOn || BoulderTalk.shared.phase != .off else {
            if engine != nil || task != nil { halt() }
            return
        }
        let now = Date()
        if isAwake {
            let quiet = now.timeIntervalSince(lastChange)
            // A clear request needs less waiting than one that may go on.
            if !command.isEmpty, quiet > (BoulderPhrases.isCommand(command) || BoulderStop.isWhole(command) ? 0.65 : 1.1) {
                finish()
            } else if command.isEmpty, quiet > 6 {
                halt()
            } else if task == nil {
                recognize()
            }
            return
        }
        guard !isSuspended, !isLocked, !isMicrophoneTaken, now > restUntil else {
            if task != nil || engine != nil { halt() }
            return
        }
        if engine != nil, now.timeIntervalSince(feed.heardAt) > 4 { halt() }
        let active = isActive
        if active != wasActive {
            wasActive = active
            // Words from before must not count as "stop" for what just began.
            if task != nil { recognize() }
        }
        if task == nil || engine?.isRunning != true {
            listen()
        } else if now < followUntil, hasText, now.timeIntervalSince(lastChange) > 1.4 {
            // Other talk is dropped, so the next request stands at the start.
            recognize()
        } else if now.timeIntervalSince(startedAt) > 30, now.timeIntervalSince(lastChange) > 2 {
            // Kept short, so old talk is forgotten.
            recognize()
        }
    }

    private func listen() {
        guard !isAsking else { return }
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
              SFSpeechRecognizer.authorizationStatus() == .authorized else {
            if isOn { askPermission() }
            return
        }
        if recognizer == nil {
            let own = SFSpeechRecognizer()
            recognizer = own?.supportsOnDeviceRecognition == true ? own : SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
        }
        guard let recognizer, recognizer.supportsOnDeviceRecognition else {
            guard isOn else { return }
            return fail("Your Mac has not downloaded speech recognition yet. Turn on Dictation in System Settings, Keyboard, wait a few minutes, then try again.")
        }
        guard recognizer.isAvailable else { return }

        if engine?.isRunning != true {
            stopEngine()
            let fresh = AVAudioEngine()
            let input = fresh.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else {
                if isOn { fail("No microphone found.") }
                return
            }
            let feed = self.feed
            input.installTap(onBus: 0, bufferSize: 2048, format: format) { buffer, _ in
                feed.append(buffer)
                BoulderMeter.read(buffer)
            }
            fresh.prepare()
            do { try fresh.start() } catch {
                input.removeTap(onBus: 0)
                restUntil = Date().addingTimeInterval(3)
                return
            }
            engine = fresh
            isListening = true
        }
        recognize()
    }

    private func recognize() {
        guard let recognizer else { return }
        round += 1
        let current = round
        task?.cancel()
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.requiresOnDeviceRecognition = true
        request.contextualStrings = ["Boulder", "Hey Boulder"]
        feed.set(request)
        startedAt = Date()
        kept = command
        hasName = false
        hasText = false
        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let finished = error != nil || result?.isFinal == true
            DispatchQueue.main.async {
                guard let self, current == self.round else { return }
                if let text { self.heard(text) }
                // The next tick starts a new one.
                if finished, current == self.round { self.task = nil }
            }
        }
    }

    private func heard(_ text: String) {
        hasText = !text.isEmpty
        let recent = String(text.suffix(60))
        if recent != lastWords { lastWords = recent }
        // Its own voice reaches the microphone too.
        let own = BoulderStop.words(BoulderSpeech.shared.currentText).joined(separator: " ")
        if !isAwake, isActive, let ending = BoulderStop.ending(of: text), !own.contains(ending) {
            rest(1)
            return BoulderStop.everything()
        }
        guard isOn else { return }
        let words: String
        if let rest = Self.afterName(in: text), isAwake || !(own.contains("boulder")) {
            // Said again, so the request starts again.
            if !hasName { kept = "" }
            hasName = true
            words = rest
        } else if isAwake {
            if hasName {
                kept = command
                hasName = false
            }
            words = kept.isEmpty ? text : kept + " " + text
        } else if Date() < followUntil, !BoulderSpeech.shared.isSpeaking, BoulderPhrases.isCommand(text) {
            words = text
        } else {
            lastChange = Date()
            return
        }
        if !isAwake { wakeUp() }
        if words != command {
            command = words
            lastChange = Date()
        }
    }

    /// The words after the last "Boulder", which is often heard as a similar word.
    static func afterName(in text: String) -> String? {
        // The bare word "bolder" only counts right before a request.
        let verbs = BoulderPhrases.verbs.sorted().joined(separator: "|")
        let name = #"(?:\b(?:hey|hay|hi|ok|okay|yo)[ ,]+(?:boulders?|bolder|bowlder|builder|border|bowler|folder|holder|older|shoulder)|\b(?:boulders?|bowlder)|^bolder|\b(?:bolder|builder)(?=[ ,.]+(?:"#
            + verbs + #")\b))\b[ ,.!?]*"#
        guard let range = text.range(of: name, options: [.regularExpression, .caseInsensitive]) else { return nil }
        let rest = String(text[range.upperBound...])
        return afterName(in: rest) ?? rest.trimmingCharacters(in: .whitespaces)
    }

    private func finish() {
        let request = command
        rest(0.3)
        keepListening()
        if BoulderStop.isWhole(request) { return BoulderStop.everything() }
        let hands = BoulderHands.shared
        let plain = BoulderStop.words(request).joined(separator: " ")
        if ["voice mode", "start voice mode", "open voice mode", "turn on voice mode", "lets talk", "talk to me", "talk with me",
            "i want to talk"].contains(plain) {
            hands.stop()
            return BoulderTalk.shared.start()
        }
        guard hands.isWorking else { return BoulderGuide.shared.ask(request) }
        if hands.question != nil, ["yes", "yes please", "yeah", "no", "no thanks", "nope"].contains(plain) {
            return hands.answer(plain.hasPrefix("y"))
        }
        // Done after the job under way.
        hands.start(request, spoken: true)
    }

    private func halt() {
        round += 1
        task?.cancel()
        task = nil
        feed.set(nil)
        stopEngine()
        kept = ""
        hasName = false
        if isAwake { isAwake = false }
        if !command.isEmpty { command = "" }
    }

    private func stopEngine() {
        guard let engine else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        self.engine = nil
        if isListening { isListening = false }
    }

    // MARK: - Permission

    private func askPermission() {
        isAsking = true
        AVCaptureDevice.requestAccess(for: .audio) { microphone in
            SFSpeechRecognizer.requestAuthorization { speech in
                DispatchQueue.main.async { [weak self] in
                    self?.isAsking = false
                    if !microphone || speech != .authorized {
                        self?.fail("Allow Microphone and Speech Recognition for Boulder in System Settings, Privacy & Security.")
                    }
                }
            }
        }
    }

    private func fail(_ text: String) {
        isOn = false
        problem = text
        BoulderBuddy.shared.notify("Listening for my name is off", text, isGood: false) { FlowbarSideDockController.shared.show(tab: .keys) }
    }
}
