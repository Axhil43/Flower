// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AppKit
import SwiftUI

/// What hangs under the desktop character: its buttons, a draft, the voice
/// mode, the windows it watches, and its notices.
final class BoulderBuddy: ObservableObject {
    static let shared = BoulderBuddy()

    enum Card { case closed, draft, voice, watch }

    struct Notice {
        let title: String
        let text: String
        var isGood = true
        let open: () -> Void
    }

    @Published var card: Card = .closed {
        didSet {
            if oldValue == .voice, card != .voice { BoulderTalk.shared.stop() }
            refresh()
        }
    }
    @Published private(set) var notice: Notice?
    @Published private(set) var opensUp = false
    @Published private(set) var isHappy = false
    @Published var draft: String {
        didSet { UserDefaults.standard.set(draft, forKey: Self.draftKey) }
    }

    private static let draftKey = "boulder.draft"
    static let traySize = NSSize(width: 320, height: 400)

    private var tray: FlowbarDockPanel?
    private var isNear = false
    private var leaveTimer: Timer?
    private var noticeTimer: Timer?
    private var happyTimer: Timer?
    private var botFrame = NSRect.zero
    private var isHidden = false

    private init() {
        draft = UserDefaults.standard.string(forKey: Self.draftKey) ?? ""
    }

    /// The buttons show while the pointer is near, and stay while in use.
    func pointer(isOver: Bool) {
        leaveTimer?.invalidate()
        if isOver {
            isNear = true
            refresh()
        } else {
            leaveTimer = Timer.scheduledTimer(withTimeInterval: 1.4, repeats: false) { [weak self] _ in
                self?.isNear = false
                self?.refresh()
            }
        }
    }

    func follow(_ frame: NSRect) {
        botFrame = frame
        place()
    }

    func setHidden(_ hidden: Bool) {
        isHidden = hidden
        refresh()
    }

    func closeAll() {
        notice = nil
        isNear = false
        card = .closed
        BoulderTalk.shared.stop()
        refresh()
    }

    /// Says something next to the character, and with `banner` also as a
    /// normal macOS notification.
    func notify(_ title: String, _ text: String, isGood: Bool = true, banner: Bool = false, open: @escaping () -> Void) {
        let words = text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
        notice = Notice(title: title, text: String(words.prefix(180)), isGood: isGood, open: open)
        noticeTimer?.invalidate()
        noticeTimer = Timer.scheduledTimer(withTimeInterval: banner ? 60 : 14, repeats: false) { [weak self] _ in self?.dismissNotice() }
        if isGood {
            isHappy = true
            happyTimer?.invalidate()
            happyTimer = Timer.scheduledTimer(withTimeInterval: 2.6, repeats: false) { [weak self] _ in self?.isHappy = false }
        }
        if banner {
            NSSound(named: "Glass")?.play()
            Notifier.post(title: title, body: String(words.prefix(180)))
        }
        FlowbarMiniBot.shared.sync()
        refresh()
    }

    func dismissNotice() {
        notice = nil
        refresh()
    }

    // MARK: - Window

    private func refresh() {
        let shouldShow = !isHidden && FlowbarMiniBot.shared.isShown && !FlowbarMiniBot.shared.isPopupOpen
            && (isNear || card != .closed || (notice != nil && !BoulderIsland.shared.ownsNotch))
        guard shouldShow else {
            tray?.orderOut(nil)
            return
        }
        if tray == nil { tray = makeTray() }
        place()
        tray?.orderFrontRegardless()
        if card == .draft, tray?.isKeyWindow == false { tray?.makeKey() }
    }

    private func place() {
        guard let tray, botFrame != .zero else { return }
        let area = (NSScreen.screens.first { $0.frame.contains(NSPoint(x: botFrame.midX, y: botFrame.midY)) } ?? NSScreen.main)?
            .visibleFrame ?? .zero
        let up = botFrame.minY - area.minY < Self.traySize.height
        if up != opensUp { opensUp = up }
        let x = min(max(botFrame.maxX - Self.traySize.width, area.minX + 6), area.maxX - Self.traySize.width - 6)
        let y = up ? botFrame.maxY + 2 : botFrame.minY - Self.traySize.height - 2
        tray.setFrameOrigin(NSPoint(x: x, y: y))
    }

    private func makeTray() -> FlowbarDockPanel {
        let panel = FlowbarDockPanel(contentRect: NSRect(origin: .zero, size: Self.traySize),
                                     styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.isFloatingPanel = true
        panel.level = FlowbarDimmingController.panelLevel
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.onDismiss = { [weak self] in self?.card = .closed }
        // Its empty parts are see-through, and clicks there reach what is below.
        panel.contentView = NSHostingView(
            rootView: BoulderTrayView().frame(width: Self.traySize.width, height: Self.traySize.height)
        )
        return panel
    }
}

/// Talking with Boulder: it listens until you pause, answers aloud, and
/// listens again.
final class BoulderTalk: ObservableObject {
    static let shared = BoulderTalk()

    enum Phase { case off, listening, thinking, speaking }

    @Published private(set) var phase: Phase = .off
    @Published private(set) var heard = ""
    @Published private(set) var said = ""
    @Published private(set) var problem: String?

    private var timer: Timer?
    private var lastHeard = Date()
    private var microphoneRan = false
    private var asking: Task<Void, Never>?
    private var hasAsked = false

    private init() {}

    /// The user's own AI when there is one, otherwise Boulder AI.
    var provider: FlowbarAIProvider { FlowbarSettings.shared.hasKey(for: .custom) ? .custom : .local }

    func start() {
        guard phase == .off else { return }
        problem = nil
        said = ""
        guard FlowbarSettings.shared.hasKey(for: provider) else {
            return fail("Connect an AI in Settings first.")
        }
        BoulderSpeech.shared.stop()
        listen()
    }

    func stop() {
        guard phase != .off else { return }
        if phase == .speaking { BoulderSpeech.shared.stop() }
        phase = .off
        timer?.invalidate()
        timer = nil
        asking?.cancel()
        // Only its own question, never one asked elsewhere.
        if hasAsked { FlowbarAIService.shared.stop() }
        hasAsked = false
        FlowbarVoice.shared.stop()
    }

    /// Cuts the answer short, or sends what was heard so far.
    func next() {
        switch phase {
        case .speaking:
            BoulderSpeech.shared.stop()
            listen()
        case .listening: if !heard.isEmpty { ask() }
        case .off: start()
        case .thinking: break
        }
    }

    private func listen() {
        phase = .listening
        heard = ""
        lastHeard = Date()
        microphoneRan = false
        FlowbarVoice.shared.stop()
        FlowbarVoice.shared.toggle { [weak self] text in
            guard let self, self.phase == .listening, text != self.heard else { return }
            self.heard = text
            self.lastHeard = Date()
        }
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in self?.check() }
    }

    private func check() {
        guard phase == .listening else { return }
        let voice = FlowbarVoice.shared
        let quiet = Date().timeIntervalSince(lastHeard)
        if voice.isListening { microphoneRan = true }
        if let trouble = voice.problem {
            fail(trouble)
        } else if quiet > 0.6, BoulderStop.isWhole(heard) {
            BoulderStop.everything()
        } else if !heard.isEmpty, quiet > 1.1 || !voice.isListening {
            ask()
        } else if heard.isEmpty, quiet > 25 || (microphoneRan && !voice.isListening) {
            fail("I didn't hear anything. Start it again when you want to talk.")
        }
    }

    private func fail(_ text: String) {
        stop()
        problem = text
        if BoulderBuddy.shared.card != .voice {
            BoulderBuddy.shared.notify("Voice mode ended", text, isGood: false) {}
        }
    }

    /// Does it, then goes on listening.
    private func perform(_ request: String) {
        BoulderHands.shared.start(request) { [weak self] words in
            guard let self, self.phase == .thinking else { return }
            guard !words.isEmpty else { return self.listen() }
            self.said = words
            self.phase = .speaking
            BoulderSpeech.shared.say(words) { [weak self] in
                guard let self, self.phase == .speaking else { return }
                self.listen()
            }
        }
    }

    private func ask() {
        timer?.invalidate()
        FlowbarVoice.shared.stop()
        phase = .thinking
        let question = heard
        // "Go to …" gets done. A chat model would only talk about it.
        if BoulderPhrases.isCommand(question) { return perform(question) }
        let ai = FlowbarAIService.shared
        let provider = self.provider
        asking = Task { @MainActor in
            guard !ai.isBusy else { return fail("Boulder is still answering something else.") }
            ai.activeProvider = provider
            hasAsked = true
            await ai.send(prompt: question, to: provider)
            hasAsked = false
            guard !Task.isCancelled, phase == .thinking else { return }
            guard let answer = ai.messages(for: provider).last, answer.role == "assistant", !answer.text.isEmpty else {
                return fail(ai.messages(for: provider).last?.text ?? "No answer came back.")
            }
            said = answer.text
            phase = .speaking
            // Asked for aloud, so it starts without another press, in the user's own words.
            if answer.actions?.contains(where: { $0.plugin == BoulderPlugin.control.rawValue }) == true {
                phase = .thinking
                return perform(question)
            }
            BoulderSpeech.shared.say(answer.text) { [weak self] in
                guard let self, self.phase == .speaking else { return }
                self.listen()
            }
        }
    }
}
