// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AppKit
import AVFoundation
import Speech

/// Listens for "Hey Boulder" while it is switched on, then takes the sentence
/// after it. Speech is recognized on this Mac only; nothing is kept or sent
/// until the name was said.
final class BoulderWake: ObservableObject {
    static let shared = BoulderWake()

    /// Off until the user turns it on, since it keeps the microphone open.
    @Published var isOn: Bool {
        didSet {
            UserDefaults.standard.set(isOn, forKey: "boulder.wake")
            problem = nil
            isOn ? start() : halt()
        }
    }
    /// Heard its name and now takes the request.
    @Published private(set) var isAwake = false
    @Published private(set) var command = ""
    @Published private(set) var problem: String?

    /// Hands sound from the audio thread to the current recognition.
    private final class Feed {
        private let lock = NSLock()
        private var request: SFSpeechAudioBufferRecognitionRequest?

        func set(_ next: SFSpeechAudioBufferRecognitionRequest?) {
            lock.lock()
            let old = request
            request = next
            lock.unlock()
            old?.endAudio()
        }

        func append(_ buffer: AVAudioPCMBuffer) {
            lock.lock()
            request?.append(buffer)
            lock.unlock()
        }
    }

    private let engine = AVAudioEngine()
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
    /// The name was said in an earlier recognition, so all words belong to the request.
    private var takesEverything = false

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
        guard isOn, timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in self?.tick() }
    }

    /// Frees the microphone for something else that listens.
    func rest(_ seconds: TimeInterval = 2) {
        restUntil = Date().addingTimeInterval(seconds)
        halt()
    }

    func setSuspended(_ suspended: Bool) {
        isSuspended = suspended
        if suspended { halt() }
    }

    // MARK: - Listening

    private var isBusy: Bool {
        FlowbarVoice.shared.isListening || BoulderGuide.shared.phase != .off || BoulderTalk.shared.phase != .off
            || BoulderSpeech.shared.isSpeaking || BoulderHands.shared.isWorking
    }

    private func tick() {
        guard isOn else {
            timer?.invalidate()
            timer = nil
            return halt()
        }
        let now = Date()
        if isAwake {
            let quiet = now.timeIntervalSince(lastChange)
            if !command.isEmpty, quiet > 1.5 {
                finish()
            } else if command.isEmpty, quiet > 6 {
                halt()
            } else if task == nil {
                recognize()
            }
            return
        }
        guard !isSuspended, !isLocked, !isBusy, now > restUntil else {
            if task != nil || engine.isRunning { halt() }
            return
        }
        if task == nil || !engine.isRunning {
            listen()
        } else if now.timeIntervalSince(startedAt) > 50, now.timeIntervalSince(lastChange) > 2 {
            // Kept short, so old talk is forgotten.
            recognize()
        }
    }

    private func listen() {
        guard !isAsking else { return }
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
              SFSpeechRecognizer.authorizationStatus() == .authorized else { return askPermission() }
        if recognizer == nil {
            let own = SFSpeechRecognizer()
            recognizer = own?.supportsOnDeviceRecognition == true ? own : SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
        }
        guard let recognizer, recognizer.supportsOnDeviceRecognition else {
            return fail("Your Mac has not downloaded speech recognition yet. Turn on Dictation in System Settings, Keyboard, wait a few minutes, then try again.")
        }
        guard recognizer.isAvailable else { return }

        if !engine.isRunning {
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else { return fail("No microphone found.") }
            input.removeTap(onBus: 0)
            let feed = self.feed
            input.installTap(onBus: 0, bufferSize: 2048, format: format) { buffer, _ in
                feed.append(buffer)
                BoulderMeter.read(buffer)
            }
            engine.prepare()
            do { try engine.start() } catch {
                input.removeTap(onBus: 0)
                restUntil = Date().addingTimeInterval(5)
                return
            }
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
        request.contextualStrings = ["Hey Boulder", "Boulder"]
        feed.set(request)
        startedAt = Date()
        takesEverything = isAwake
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
        let words: String
        if takesEverything {
            words = text
        } else {
            guard let rest = Self.afterName(in: text) else {
                lastChange = Date()
                return
            }
            words = rest
        }
        if !isAwake {
            isAwake = true
            lastChange = Date()
            NSSound(named: "Pop")?.play()
            FlowerHaptics.alert()
        }
        if words != command {
            command = words
            lastChange = Date()
        }
    }

    /// The words after the last "Hey Boulder", which is often heard as a similar word.
    static func afterName(in text: String) -> String? {
        let name = #"\b(?:hey|hay|hi|ok|okay|yo)[ ,]+(?:boulders?|bolder|bowlder|bolder's|builder|border)\b[ ,.!?]*"#
        guard let range = text.range(of: name, options: [.regularExpression, .caseInsensitive]) else { return nil }
        let rest = String(text[range.upperBound...])
        return afterName(in: rest) ?? rest.trimmingCharacters(in: .whitespaces)
    }

    private func finish() {
        let request = command
        rest()
        BoulderGuide.shared.ask(request)
    }

    private func halt() {
        round += 1
        task?.cancel()
        task = nil
        feed.set(nil)
        if engine.isRunning {
            engine.stop()
            engine.inputNode.removeTap(onBus: 0)
        }
        takesEverything = false
        if isAwake { isAwake = false }
        if !command.isEmpty { command = "" }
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
        BoulderBuddy.shared.notify("“Hey Boulder” is off", text, isGood: false) { FlowbarSideDockController.shared.show(tab: .keys) }
    }
}
