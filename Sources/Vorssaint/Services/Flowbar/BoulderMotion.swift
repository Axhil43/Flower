// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AppKit
import AVFoundation
import Vision

/// Hand signs in front of the camera: point to move the pointer, pinch to
/// click, and signs that run a request. Pictures are looked at on this Mac and
/// thrown away. It never starts by itself.
final class BoulderMotion: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    static let shared = BoulderMotion()

    enum Sign: String, CaseIterable, Identifiable {
        case swipeLeft, swipeRight, thumbUp, three
        var id: String { rawValue }
        var title: String {
            switch self {
            case .swipeLeft: return "Swipe an open hand left"
            case .swipeRight: return "Swipe an open hand right"
            case .thumbUp: return "Thumb up"
            case .three: return "Three fingers up"
            }
        }
        var symbol: String {
            switch self {
            case .swipeLeft: return "hand.wave"
            case .swipeRight: return "hand.wave.fill"
            case .thumbUp: return "hand.thumbsup"
            case .three: return "hand.raised.fingers.spread"
            }
        }
        /// "listen" makes Boulder take a spoken request.
        var usual: String {
            switch self {
            case .swipeLeft: return "next tab"
            case .swipeRight: return "previous tab"
            case .thumbUp: return "listen"
            case .three: return "open a new tab"
            }
        }
    }

    private enum Pose { case none, point, two, three, open, fist, thumbUp }

    @Published private(set) var isOn = false
    @Published private(set) var problem: String?
    /// What it sees now, in words.
    @Published private(set) var seen = ""
    /// Finger joints for the preview, from 0 to 1, mirrored like a mirror.
    @Published private(set) var joints: [CGPoint] = []
    @Published private(set) var requests: [String: String]

    private(set) var session: AVCaptureSession?
    private let queue = DispatchQueue(label: "boulder.motion")
    private let request = VNDetectHumanHandPoseRequest()
    private var lastFrame = Date.distantPast

    // Used on the main thread only.
    private var pointer: CGPoint?
    private var isPinching = false
    private var pose: Pose = .none
    private var poseSince = Date()
    private var hasActed = false
    private var trail: [(time: Date, x: CGFloat)] = []
    private var lastScroll: CGFloat?
    private var restUntil = Date.distantPast

    private override init() {
        requests = UserDefaults.standard.dictionary(forKey: "boulder.signs") as? [String: String] ?? [:]
        super.init()
        request.maximumHandCount = 1
    }

    func words(for sign: Sign) -> String { requests[sign.rawValue] ?? sign.usual }

    func set(_ words: String, for sign: Sign) {
        requests[sign.rawValue] = words
        UserDefaults.standard.set(requests, forKey: "boulder.signs")
    }

    func toggle() { isOn ? stop() : start() }

    func start() {
        guard !isOn else { return }
        problem = nil
        guard AXIsProcessTrusted() else {
            _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
            problem = "Turn on Accessibility for Boulder, so your hand can move the pointer."
            return
        }
        AVCaptureDevice.requestAccess(for: .video) { granted in
            DispatchQueue.main.async { [weak self] in
                if granted { self?.open() } else {
                    self?.problem = "Allow the camera for Boulder in System Settings, Privacy & Security."
                }
            }
        }
    }

    private func open() {
        guard !isOn else { return }
        guard let camera = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: camera) else {
            problem = "No camera found."
            return
        }
        let session = AVCaptureSession()
        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: queue)
        session.beginConfiguration()
        if session.canSetSessionPreset(.vga640x480) { session.sessionPreset = .vga640x480 }
        guard session.canAddInput(input), session.canAddOutput(output) else {
            session.commitConfiguration()
            problem = "The camera is busy."
            return
        }
        session.addInput(input)
        session.addOutput(output)
        session.commitConfiguration()
        self.session = session
        isOn = true
        seen = "Show me your hand"
        queue.async { session.startRunning() }
    }

    func stop() {
        guard isOn else { return }
        isOn = false
        let old = session
        session = nil
        queue.async { old?.stopRunning() }
        joints = []
        seen = ""
        reset()
    }

    private func reset() {
        pointer = nil
        isPinching = false
        pose = .none
        trail = []
        lastScroll = nil
        hasActed = false
    }

    // MARK: - Seeing the hand, away from the main thread

    func captureOutput(_ output: AVCaptureOutput, didOutput buffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        // About 25 looks a second are enough.
        guard Date().timeIntervalSince(lastFrame) > 0.036 else { return }
        lastFrame = Date()
        let handler = VNImageRequestHandler(cmSampleBuffer: buffer, orientation: .up)
        try? handler.perform([request])
        var points: [VNHumanHandPoseObservation.JointName: CGPoint] = [:]
        if let hand = request.results?.first, let all = try? hand.recognizedPoints(.all) {
            // Mirrored, so the pointer goes where the hand goes, with y from the top.
            for (name, point) in all where point.confidence > 0.35 { points[name] = CGPoint(x: 1 - point.location.x, y: 1 - point.location.y) }
        }
        DispatchQueue.main.async { [weak self] in self?.follow(points) }
    }

    private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot((a.x - b.x) * 4 / 3, a.y - b.y) }

    // MARK: - Acting on it

    private func follow(_ points: [VNHumanHandPoseObservation.JointName: CGPoint]) {
        guard isOn else { return }
        joints = Array(points.values)
        guard let wrist = points[.wrist], let knuckle = points[.middleMCP] else {
            if pose != .none { seen = "Show me your hand" }
            return reset()
        }
        let size = max(distance(wrist, knuckle), 0.04)

        func isStraight(_ tip: VNHumanHandPoseObservation.JointName, _ middle: VNHumanHandPoseObservation.JointName) -> Bool {
            guard let tip = points[tip], let middle = points[middle] else { return false }
            return distance(tip, wrist) > distance(middle, wrist) * 1.12
        }
        let index = isStraight(.indexTip, .indexPIP)
        let middle = isStraight(.middleTip, .middlePIP)
        let ring = isStraight(.ringTip, .ringPIP)
        let little = isStraight(.littleTip, .littlePIP)
        var thumbIsUp = false
        if let thumb = points[.thumbTip], let base = points[.indexMCP] { thumbIsUp = base.y - thumb.y > size * 0.55 }
        var gap = CGFloat.infinity
        if let thumb = points[.thumbTip], let tip = points[.indexTip] { gap = distance(thumb, tip) / size }

        let next: Pose
        if gap < 0.55, !(ring && little && middle && gap > 0.4), pointer != nil {
            next = .point
        } else if index, middle, ring, little {
            next = .open
        } else if index, middle, ring {
            next = .three
        } else if index, middle {
            next = .two
        } else if index {
            next = .point
        } else if !middle, !ring, !little {
            next = thumbIsUp ? .thumbUp : .fist
        } else {
            next = .none
        }
        if next != pose {
            pose = next
            poseSince = Date()
            hasActed = false
            lastScroll = nil
            trail = []
            if next != .point { isPinching = false }
        }
        let held = Date().timeIntervalSince(poseSince)

        switch pose {
        case .point:
            guard !BoulderHands.shared.isWorking else { return }
            point(points[.indexTip], gap: gap)
        case .two:
            seen = "Scrolling"
            scroll(points[.indexTip]?.y)
        case .open:
            seen = "Open hand: swipe left or right"
            swipe(wrist.x)
        case .three:
            seen = Sign.three.title
            if held > 0.7 { act(.three) }
        case .thumbUp:
            seen = Sign.thumbUp.title
            if held > 0.7 { act(.thumbUp) }
        case .fist:
            seen = "Fist: hold it to stop"
            pointer = nil
            if held > 0.9, !hasActed {
                hasActed = true
                BoulderStop.everything()
            }
        case .none:
            seen = "I see your hand"
        }
    }

    private func point(_ tip: CGPoint?, gap: CGFloat) {
        guard let tip, let screen = BoulderEyes.screenUnderPointer else { return }
        let area = CGDisplayBounds(BoulderEyes.displayID(of: screen))
        // The middle of the picture covers the whole screen, so no stretching is needed.
        let x = min(max((tip.x - 0.2) / 0.6, 0), 1)
        let y = min(max((tip.y - 0.15) / 0.55, 0), 1)
        let goal = CGPoint(x: area.minX + x * (area.width - 1), y: area.minY + y * (area.height - 1))
        let old = pointer ?? CGEvent(source: nil)?.location ?? goal
        // Small shakes are smoothed away, big moves go through quickly.
        let far = hypot(goal.x - old.x, goal.y - old.y)
        let pull: CGFloat = far > 160 ? 0.55 : (far > 40 ? 0.32 : 0.14)
        var spot = CGPoint(x: old.x + (goal.x - old.x) * pull, y: old.y + (goal.y - old.y) * pull)
        // Still while the fingers close, so the click lands where it pointed.
        if gap < 0.75 { spot = old }
        pointer = spot
        CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: spot, mouseButton: .left)?.post(tap: .cghidEventTap)

        if !isPinching, gap < 0.32 {
            isPinching = true
            seen = "Click"
            FlowerHaptics.tap()
            for type in [CGEventType.leftMouseDown, .leftMouseUp] {
                let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: spot, mouseButton: .left)
                event?.setIntegerValueField(.mouseEventClickState, value: 1)
                event?.post(tap: .cghidEventTap)
            }
        } else if isPinching, gap > 0.55 {
            isPinching = false
        }
        if !isPinching { seen = "Pointing" }
    }

    private func scroll(_ y: CGFloat?) {
        guard let y else { return }
        if let last = lastScroll {
            let amount = Int32(((y - last) * 900).rounded())
            guard abs(amount) > 2 else { return }
            CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: amount, wheel2: 0, wheel3: 0)?.post(tap: .cghidEventTap)
        }
        lastScroll = y
    }

    private func swipe(_ x: CGFloat) {
        let now = Date()
        trail.append((now, x))
        trail.removeAll { now.timeIntervalSince($0.time) > 0.45 }
        guard now > restUntil, let first = trail.first else { return }
        let way = x - first.x
        guard abs(way) > 0.24 else { return }
        trail = []
        restUntil = now.addingTimeInterval(0.9)
        hasActed = false
        act(way < 0 ? .swipeLeft : .swipeRight)
    }

    private func act(_ sign: Sign) {
        guard !hasActed else { return }
        hasActed = true
        let request = words(for: sign).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !request.isEmpty else { return }
        FlowerHaptics.alert()
        if sign == .thumbUp, BoulderHands.shared.question != nil { return BoulderHands.shared.answer(true) }
        if request.lowercased() == "listen" { return BoulderWake.shared.summon() }
        if BoulderPhrases.isCommand(request) || BoulderPhrases.words(request).count < 4 {
            BoulderHands.shared.start(request)
        } else {
            BoulderGuide.shared.ask(request)
        }
    }
}
