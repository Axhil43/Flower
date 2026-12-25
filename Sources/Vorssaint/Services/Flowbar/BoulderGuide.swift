// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AppKit
import ApplicationServices
import SwiftUI

/// Hold Control or Fn anywhere, talk, and draw on the screen while holding.
/// Letting go sends what was said and drawn: a question gets a lesson with
/// marks on the screen and a whiteboard beside it, a task gets done.
final class BoulderGuide: ObservableObject {
    static let shared = BoulderGuide()

    enum Phase { case off, listening, thinking }
    enum Key: String, CaseIterable {
        case both, control, function, off
        var label: String {
            switch self {
            case .both: return "Control or Fn"
            case .control: return "Control"
            case .function: return "Fn"
            case .off: return "Off"
            }
        }
    }

    @Published private(set) var phase: Phase = .off
    @Published private(set) var heard = ""
    @Published var key: Key {
        didSet { UserDefaults.standard.set(key.rawValue, forKey: "boulder.talkKey") }
    }

    private var monitors: [Any] = []
    private var waiting: Timer?
    private var holdTimer: Timer?
    private var heldKey: NSEvent.ModifierFlags?
    private var ink: BoulderInkWindow?
    private var companion: BoulderCompanion?
    private var round = 0

    private init() {
        key = Key(rawValue: UserDefaults.standard.string(forKey: "boulder.talkKey") ?? "") ?? .both
    }

    /// Hearing the key outside Boulder needs the Accessibility permission.
    func start() {
        guard monitors.isEmpty else { return }
        guard AXIsProcessTrusted() else {
            // Watching for the key only starts to work after the permission is there.
            if waiting == nil {
                waiting = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
                    if AXIsProcessTrusted() { self?.start() }
                }
            }
            return
        }
        waiting?.invalidate()
        waiting = nil
        let kinds: NSEvent.EventTypeMask = [.flagsChanged, .keyDown, .scrollWheel]
        if let everywhere = NSEvent.addGlobalMonitorForEvents(matching: kinds, handler: { [weak self] in self?.notice($0) }) {
            monitors.append(everywhere)
        }
        if let here = NSEvent.addLocalMonitorForEvents(matching: kinds, handler: { [weak self] event in
            self?.notice(event)
            return event
        }) { monitors.append(here) }
    }

    private func notice(_ event: NSEvent) {
        guard event.type == .flagsChanged else {
            // Part of a shortcut such as Control-C, not a hold.
            if holdTimer != nil { cancelHold() }
            if phase == .listening, event.type == .keyDown { close() }
            return
        }
        let flags = event.modifierFlags.intersection([.control, .function, .command, .option, .shift])
        if phase == .listening {
            if let heldKey, !flags.contains(heldKey) {
                release()
            } else if flags != heldKey {
                // Another key joined, so this is a shortcut.
                close()
            }
            return
        }
        cancelHold()
        guard phase == .off, key != .off else { return }
        let isTalkKey = (flags == .control && key != .function) || (flags == .function && key != .control)
        guard isTalkKey else { return }
        heldKey = flags
        // Long enough that a quick Control-click is left alone.
        holdTimer = Timer.scheduledTimer(withTimeInterval: 0.32, repeats: false) { [weak self] _ in
            self?.holdTimer = nil
            self?.listen()
        }
    }

    private func cancelHold() {
        holdTimer?.invalidate()
        holdTimer = nil
    }

    // MARK: - While holding

    private func listen() {
        guard let screen = BoulderEyes.screenUnderPointer else { return }
        round += 1
        let current = round
        // A new request ends the job under way.
        BoulderHands.shared.stop()
        BoulderTalk.shared.stop()
        BoulderSpeech.shared.stop()
        FlowbarVoice.shared.stop()
        heard = ""
        phase = .listening
        FlowerHaptics.step()
        ink = BoulderInkWindow(on: screen)
        ink?.orderFrontRegardless()
        companion = BoulderCompanion()
        companion?.show()
        FlowbarVoice.shared.toggle { [weak self] text in
            guard let self, self.round == current else { return }
            self.heard = text
        }
    }

    private func release() {
        guard phase == .listening else { return }
        phase = .thinking
        heldKey = nil
        FlowerHaptics.tap()
        let current = round
        // The last word arrives a moment after it was said.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in
            guard let self, self.round == current, self.phase == .thinking else { return }
            FlowbarVoice.shared.stop()
            let hasInk = self.ink?.hasDrawing == true
            if !hasInk, BoulderStop.isWhole(self.heard) {
                BoulderStop.everything()
                return
            }
            guard !self.heard.isEmpty || hasInk else {
                if let trouble = FlowbarVoice.shared.problem {
                    BoulderBuddy.shared.notify("I can't hear you", trouble, isGood: false) {}
                }
                self.close()
                return
            }
            self.send(self.heard, hasInk: hasInk)
        }
    }

    private func close() {
        round += 1
        heldKey = nil
        FlowbarVoice.shared.stop()
        ink?.close()
        ink = nil
        companion?.close()
        companion = nil
        phase = .off
    }

    func cancel() {
        cancelHold()
        if phase != .off { close() }
    }

    // MARK: - Answering

    /// Asks about the screen without the key, from a button or a text field.
    func ask(_ question: String) {
        guard phase == .off else { return }
        round += 1
        phase = .thinking
        send(question, hasInk: false)
    }

    private static func isCommand(_ text: String) -> Bool {
        var words = text.lowercased().split(whereSeparator: { !$0.isLetter && $0 != "'" }).map(String.init)
        let filler: Set<String> = ["please", "can", "could", "you", "would", "just", "now", "boulder", "hey", "okay", "ok", "and", "then", "i", "want", "to"]
        while let first = words.first, filler.contains(first) { words.removeFirst() }
        let verbs: Set<String> = ["open", "close", "go", "click", "press", "type", "scroll", "play", "pause", "switch", "quit", "launch", "reopen", "log", "sign"]
        guard words.count > 1, verbs.contains(words[0]) else { return false }
        // "Go over this" and "type of cell" are questions.
        return !["over", "through", "into", "deeper", "of"].contains(words[1])
    }

    private func send(_ question: String, hasInk: Bool) {
        if !hasInk, Self.isCommand(question) {
            close()
            BoulderHands.shared.start(question, spoken: true)
            return
        }
        let current = round
        Task { @MainActor in
            let tutor = FlowbarTutorEngine.shared
            guard CGPreflightScreenCaptureAccess() else {
                _ = CGRequestScreenCaptureAccess()
                close()
                return BoulderBuddy.shared.notify("Turn on Screen Recording", "Switch Boulder on in System Settings, then reopen it.", isGood: false) {}
            }
            let screen = ink?.screen ?? BoulderEyes.screenUnderPointer
            var picture: Data?
            if let screen { picture = await BoulderEyes.capture(screen, drawing: hasInk ? ink : nil, pointer: true) }
            guard round == current else { return }
            ink?.close()
            ink = nil
            guard let screen, let picture else {
                close()
                return BoulderBuddy.shared.notify("I can't see the screen", "Try again in a moment.", isGood: false) {}
            }
            let asked = question.isEmpty ? (hasInk ? "Explain what I marked." : "Explain what is on my screen.") : question
            let isTask = await tutor.teach(asked, picture: picture, screen: screen, hasInk: hasInk)
            guard round == current else { return }
            close()
            if isTask {
                // What the user said, never words from the screen.
                BoulderHands.shared.start(asked, spoken: true)
            } else if let trouble = tutor.errorText {
                BoulderBuddy.shared.notify("That did not work", trouble, isGood: false) {}
            } else if tutor.lesson != nil {
                BoulderBoard.shared.show(on: screen)
            }
        }
    }
}

// MARK: - Drawing on the screen

/// A see-through sheet over one screen that takes what the pointer draws.
final class BoulderInkWindow: NSPanel {
    private let drawing: BoulderInkView
    var hasDrawing: Bool { drawing.hasDrawing }

    init(on screen: NSScreen) {
        drawing = BoulderInkView(frame: NSRect(origin: .zero, size: screen.frame.size))
        super.init(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false
        // Fully clear parts would let clicks through.
        backgroundColor = NSColor(white: 1, alpha: 0.004)
        hasShadow = false
        hidesOnDeactivate = false
        ignoresMouseEvents = false
        level = FlowbarDimmingController.panelLevel
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        contentView = drawing
        setFrame(screen.frame, display: true)
    }
}

private final class BoulderInkView: NSView {
    private var layers: [CAShapeLayer] = []
    private var path = CGMutablePath()
    var hasDrawing: Bool { !layers.isEmpty }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used from a nib") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // Holding Control turns a click into a right click, so both draw.
    override func mouseDown(with event: NSEvent) { begin(event) }
    override func rightMouseDown(with event: NSEvent) { begin(event) }
    override func mouseDragged(with event: NSEvent) { extend(event) }
    override func rightMouseDragged(with event: NSEvent) { extend(event) }
    override func menu(for event: NSEvent) -> NSMenu? { nil }

    private func begin(_ event: NSEvent) {
        path = CGMutablePath()
        let point = convert(event.locationInWindow, from: nil)
        path.move(to: point)
        path.addLine(to: CGPoint(x: point.x + 0.1, y: point.y))
        let line = CAShapeLayer()
        line.fillColor = nil
        line.strokeColor = NSColor(calibratedRed: 1, green: 0.27, blue: 0.23, alpha: 1).cgColor
        line.lineWidth = 5
        line.lineCap = .round
        line.lineJoin = .round
        line.path = path
        layer?.addSublayer(line)
        layers.append(line)
    }

    private func extend(_ event: NSEvent) {
        guard let line = layers.last else { return }
        path.addLine(to: convert(event.locationInWindow, from: nil))
        line.path = path.copy()
    }
}

// MARK: - The little helper under the pointer

/// A small bubble that follows the pointer while Boulder listens, thinks or works.
final class BoulderCompanion {
    private var panel: NSPanel?
    private var timer: Timer?

    func show() {
        let size = NSSize(width: 260, height: 44)
        let panel = OverlayPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel],
                                 backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.level = NSWindow.Level(rawValue: FlowbarDimmingController.panelLevel.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = NSHostingView(rootView: BoulderCompanionView().frame(width: size.width, height: size.height))
        self.panel = panel
        follow()
        panel.orderFrontRegardless()
        let timer = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] _ in self?.follow() }
        // Also while something is being dragged.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func follow() {
        guard let panel else { return }
        let mouse = NSEvent.mouseLocation
        let area = BoulderEyes.screenUnderPointer?.frame ?? .zero
        let x = min(mouse.x + 12, area.maxX - panel.frame.width)
        let below = mouse.y - 20 - panel.frame.height
        panel.setFrameOrigin(NSPoint(x: x, y: below < area.minY ? mouse.y + 16 : below))
    }

    func close() {
        timer?.invalidate()
        timer = nil
        panel?.orderOut(nil)
        panel?.close()
        panel = nil
    }
}

private struct BoulderCompanionView: View {
    @ObservedObject private var guide = BoulderGuide.shared
    @ObservedObject private var hands = BoulderHands.shared

    private var words: String {
        if hands.isWorking { return hands.status }
        if guide.phase == .thinking { return "Thinking…" }
        return guide.heard.isEmpty ? "Talk, or draw on the screen" : guide.heard
    }

    var body: some View {
        HStack(spacing: 7) {
            FlowerBotFace(size: 26, mood: guide.phase == .listening ? .listening : .thinking)
            Text(verbatim: words)
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
                .truncationMode(.head)
                .foregroundStyle(.white)
        }
        .padding(.leading, 5)
        .padding(.trailing, 12)
        .padding(.vertical, 4)
        .background(FlowerStyle.accent, in: Capsule())
        .overlay(Capsule().stroke(.white.opacity(0.35), lineWidth: 1))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(2)
    }
}
