// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AVFoundation
import Speech

/// Turns speech into text for a message field. It listens only between two
/// presses of the microphone button, and on this Mac where the language allows.
final class FlowbarVoice: ObservableObject {
    static let shared = FlowbarVoice()

    @Published private(set) var isListening = false
    @Published private(set) var problem: String?

    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var recognizer: SFSpeechRecognizer?
    /// Results of an earlier recording must not reach a newer message.
    private var session = 0

    private init() {}

    /// Starts or stops. `onText` gets everything heard so far, each time.
    func toggle(onText: @escaping (String) -> Void) {
        if isListening {
            stop()
            return
        }
        problem = nil
        session += 1
        let current = session
        AVCaptureDevice.requestAccess(for: .audio) { microphone in
            SFSpeechRecognizer.requestAuthorization { speech in
                DispatchQueue.main.async { [weak self] in
                    guard let self, current == self.session, !self.isListening else { return }
                    guard microphone, speech == .authorized else {
                        self.problem = "Allow Microphone and Speech Recognition in System Settings."
                        return
                    }
                    self.start(session: current, onText: onText)
                }
            }
        }
    }

    func stop() {
        session += 1
        // Touching the audio input without need could ask for the microphone.
        guard isListening else { return }
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.cancel()
        request = nil
        task = nil
        isListening = false
    }

    private func start(session current: Int, onText: @escaping (String) -> Void) {
        guard let recognizer = SFSpeechRecognizer(), recognizer.isAvailable else {
            problem = "Speech recognition is not available right now."
            return
        }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition

        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        // Installing a tap without a real input device would crash.
        guard format.sampleRate > 0, format.channelCount > 0 else {
            problem = "No microphone found."
            return
        }
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            problem = error.localizedDescription
            return
        }

        self.recognizer = recognizer
        self.request = request
        isListening = true
        FlowerHaptics.step()
        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let finished = error != nil || result?.isFinal == true
            DispatchQueue.main.async {
                guard let self, current == self.session else { return }
                if let text, !text.isEmpty { onText(text) }
                if finished { self.stop() }
            }
        }
    }
}
