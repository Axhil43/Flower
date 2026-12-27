// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AppKit
import Combine
import SwiftUI

/// Where the camera notch is. On displays without one, a place of the same size.
enum BoulderNotch {
    static var screen: NSScreen? {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.screens.first
    }

    static func size(on screen: NSScreen) -> CGSize {
        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea, right.minX > left.maxX {
            return CGSize(width: right.minX - left.maxX, height: max(screen.safeAreaInsets.top, 24))
        }
        return CGSize(width: 170, height: min(max(screen.frame.maxY - screen.visibleFrame.maxY, 24), 40))
    }
}

/// Boulder around the notch: a quiet face when idle, that widens while it
/// listens, talks or works, and drops down to say when something is done.
final class BoulderIsland: ObservableObject {
    static let shared = BoulderIsland()

    enum Look: Equatable {
        case idle
        case listening(String)
        case thinking(String)
        case speaking
        case working(String)
        case question(String)
        case notice(String, String, Bool)
    }

    @Published private(set) var look: Look = .idle
    @Published private(set) var notch = CGSize(width: 185, height: 32)
    /// Goes up with each thing worth noticing, which makes the notch bounce.
    @Published private(set) var knocks = 0
    @Published var isEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: "boulder.island")
            refresh()
        }
    }

    static let windowSize = NSSize(width: 620, height: 210)
    private var panel: NSPanel?
    private var watchers: [AnyCancellable] = []
    private var isHidden = false

    private init() {
        isEnabled = UserDefaults.standard.object(forKey: "boulder.island") == nil ? true : UserDefaults.standard.bool(forKey: "boulder.island")
    }

    func start() {
        guard watchers.isEmpty else { return }
        let sources: [AnyPublisher<Void, Never>] = [
            BoulderGuide.shared.objectWillChange.eraseToAnyPublisher(),
            BoulderHands.shared.objectWillChange.eraseToAnyPublisher(),
            BoulderSpeech.shared.objectWillChange.eraseToAnyPublisher(),
            BoulderTalk.shared.objectWillChange.eraseToAnyPublisher(),
            BoulderWake.shared.objectWillChange.eraseToAnyPublisher(),
            BoulderBuddy.shared.objectWillChange.eraseToAnyPublisher(),
            BoulderCode.shared.objectWillChange.eraseToAnyPublisher(),
            FlowbarAIService.shared.objectWillChange.eraseToAnyPublisher(),
            FlowbarSideDockController.shared.objectWillChange.eraseToAnyPublisher(),
            NotchService.shared.objectWillChange.eraseToAnyPublisher(),
            NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
                .map { _ in }.eraseToAnyPublisher()
        ]
        Publishers.MergeMany(sources)
            .throttle(for: .milliseconds(80), scheduler: DispatchQueue.main, latest: true)
            // They announce a change just before it happens.
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.refresh() }
            .store(in: &watchers)
        refresh()
    }

    func setHidden(_ hidden: Bool) {
        isHidden = hidden
        refresh()
    }

    /// While Boulder sits there, the older notch features wait for its button.
    var ownsNotch: Bool { panel?.isVisible == true }

    func press() {
        if case .notice = look, let notice = BoulderBuddy.shared.notice {
            BoulderBuddy.shared.dismissNotice()
            notice.open()
        } else {
            FlowbarSideDockController.shared.toggle()
        }
    }

    // MARK: - What to show

    private var wanted: Look {
        let hands = BoulderHands.shared
        let guide = BoulderGuide.shared
        let talk = BoulderTalk.shared
        if let question = hands.question { return .question(question) }
        if BoulderWake.shared.isAwake { return .listening(BoulderWake.shared.command) }
        if hands.isWorking { return .working(hands.status) }
        if guide.phase == .listening { return .listening(guide.heard) }
        if guide.phase == .thinking { return .thinking("Looking at it…") }
        if talk.phase == .listening { return .listening(talk.heard) }
        if let notice = BoulderBuddy.shared.notice { return .notice(notice.title, notice.text, notice.isGood) }
        if talk.phase == .speaking || BoulderSpeech.shared.isSpeaking { return .speaking }
        if BoulderCode.shared.isWorking { return .working("Boulder Code is working") }
        if FlowbarAIService.shared.isBusy { return .thinking("Thinking…") }
        return .idle
    }

    private func refresh() {
        let next = wanted
        if next != look {
            var isNews = false
            if case .notice = next { isNews = true }
            if case .question = next { isNews = true }
            look = next
            if isNews {
                knocks += 1
                FlowerHaptics.alert()
            }
        }
        let dock = FlowbarSideDockController.shared
        let old = NotchService.shared
        // The notch itself belongs to sound, apps, timers and so on. Boulder
        // shows there only while it has something to show, and never covers
        // an open page for less than a notice.
        var isMinor = false
        switch next {
        case .idle, .thinking, .speaking: isMinor = true
        case .working: isMinor = !BoulderHands.shared.isWorking
        case .listening, .question, .notice: break
        }
        let isTaken = NotchSupport.isEnabled() && (next == .idle || (isMinor && (old.expanded || old.captureControls != nil)))
        // A question while it works must always be seen.
        let isNeeded = BoulderHands.shared.isWorking
        let isCovered = dock.isVisible && dock.activeEdge == .top
        guard isNeeded || (isEnabled && !isHidden && !isTaken && !isCovered), let screen = BoulderNotch.screen else {
            panel?.orderOut(nil)
            return
        }
        if panel == nil { panel = makePanel() }
        let size = BoulderNotch.size(on: screen)
        if size != notch { notch = size }
        let frame = NSRect(x: screen.frame.midX - Self.windowSize.width / 2, y: screen.frame.maxY - Self.windowSize.height,
                           width: Self.windowSize.width, height: Self.windowSize.height)
        if panel?.frame != frame { panel?.setFrame(frame, display: true) }
        // Full screen apps get it only when there is something to show.
        let quiet: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        let wantedBehavior = next == .idle ? quiet : quiet.union(.fullScreenAuxiliary)
        if panel?.collectionBehavior != wantedBehavior { panel?.collectionBehavior = wantedBehavior }
        if panel?.isVisible == false || isCovered { panel?.orderFrontRegardless() }
    }

    private func makePanel() -> NSPanel {
        let panel = OverlayPanel(contentRect: NSRect(origin: .zero, size: Self.windowSize),
                                 styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.level = FlowbarDimmingController.panelLevel
        panel.contentView = BoulderIslandHost(rootView: BoulderIslandView())
        return panel
    }
}

/// Takes the first click without bringing Boulder to the front.
private final class BoulderIslandHost: NSHostingView<BoulderIslandView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

struct BoulderIslandView: View {
    @ObservedObject private var island = BoulderIsland.shared
    @State private var isOver = false
    @State private var isKnocking = false
    @Environment(\.accessibilityReduceMotion) private var isStill

    private var words: String? {
        switch island.look {
        case .idle, .speaking: return nil
        case .listening(let text): return text.isEmpty ? "I'm listening…" : text
        case .thinking(let text), .working(let text): return text
        case .question(let text): return text
        case .notice(_, let text, _): return text
        }
    }

    private var extraHeight: CGFloat {
        switch island.look {
        case .idle: return isOver ? 5 : 0
        case .speaking: return 4
        case .listening, .thinking, .working: return 32
        case .question: return 76
        case .notice: return 58
        }
    }

    private var wings: CGFloat {
        switch island.look {
        case .idle: return isOver ? 50 : 40
        case .speaking: return 58
        case .listening, .thinking, .working: return 84
        case .question, .notice: return 104
        }
    }

    private var mood: FlowerBotFace.Mood {
        switch island.look {
        case .listening, .speaking: return .listening
        case .thinking, .working: return .thinking
        default: return .idle
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            content
                .frame(width: island.notch.width + wings * 2, height: island.notch.height + extraHeight, alignment: .top)
                .background(Color.black)
                .clipShape(shape)
                .overlay(shape.stroke(glow, lineWidth: 1.5))
                .contentShape(shape)
                .onTapGesture { BoulderIsland.shared.press() }
                .accessibilityElement(children: .contain)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { BoulderIsland.shared.press() }
            .scaleEffect(isKnocking ? 1.07 : 1, anchor: .top)
            .onHover { over in
                isOver = over
                if over { FlowerHaptics.tap() }
            }
            .accessibilityLabel("Boulder")
            Spacer(minLength: 0)
        }
        .frame(width: BoulderIsland.windowSize.width, height: BoulderIsland.windowSize.height)
        .animation(isStill ? nil : .spring(response: 0.36, dampingFraction: 0.68), value: island.look)
        .animation(isStill ? nil : .spring(response: 0.3, dampingFraction: 0.7), value: isOver)
        .onChange(of: island.knocks) { _, _ in knock() }
        .environment(\.colorScheme, .dark)
    }

    private var shape: UnevenRoundedRectangle {
        let radius: CGFloat = extraHeight > 20 ? 24 : 12
        return UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius, style: .continuous)
    }

    private var glow: Color {
        switch island.look {
        case .idle: return .clear
        case .notice(_, _, let isGood): return isGood ? Color.green.opacity(0.7) : Color.orange.opacity(0.8)
        case .question: return Color.orange.opacity(0.8)
        default: return Color(red: 0.25, green: 0.85, blue: 0.80).opacity(0.7)
        }
    }

    private var content: some View {
        VStack(spacing: 2) {
            HStack {
                FlowerBotFace(size: min(island.notch.height - 6, 28), mood: mood).padding(.leading, 9)
                Spacer()
                trailing.padding(.trailing, 12)
            }
            .frame(height: island.notch.height)
            if let words {
                VStack(spacing: 7) {
                    if case .notice(let title, _, _) = island.look {
                        Text(verbatim: title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    }
                    Text(verbatim: words)
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(isLong ? 2 : 1)
                        .truncationMode(isLong ? .tail : .head)
                        .multilineTextAlignment(.center)
                    if case .question = island.look {
                        HStack(spacing: 10) {
                            Button("No") { BoulderHands.shared.answer(false) }
                            Button("Yes") { BoulderHands.shared.answer(true) }.buttonStyle(.borderedProminent)
                        }
                        .controlSize(.small)
                        .tint(FlowerStyle.accent)
                    }
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .transition(.opacity)
            }
        }
    }

    private var isLong: Bool {
        switch island.look {
        case .notice, .question: return true
        default: return false
        }
    }

    @ViewBuilder
    private var trailing: some View {
        switch island.look {
        case .idle:
            Image(systemName: "mountain.2.fill").font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
        case .listening:
            BoulderWave(isMicrophone: true)
        case .speaking:
            BoulderWave(isMicrophone: false)
        case .thinking:
            ProgressView().controlSize(.mini)
        case .working:
            if BoulderHands.shared.isWorking {
                Button { BoulderHands.shared.stop() } label: {
                    Image(systemName: "stop.circle.fill").font(.system(size: 15)).foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .help("Stop (Esc)")
            } else {
                ProgressView().controlSize(.mini)
            }
        case .question:
            Image(systemName: "hand.raised.fill").font(.system(size: 12)).foregroundStyle(.orange)
        case .notice(_, _, let isGood):
            Image(systemName: isGood ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .font(.system(size: 14))
                .foregroundStyle(isGood ? Color.green : Color.orange)
        }
    }

    /// A short double bounce, like a knock.
    private func knock() {
        guard !isStill else { return }
        for index in 0..<4 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(index) * 0.11) {
                withAnimation(.spring(response: 0.16, dampingFraction: 0.45)) { isKnocking = index % 2 == 0 }
            }
        }
    }
}

/// Bars that dance with the voice: the microphone's level, or on their own
/// while Boulder talks.
private struct BoulderWave: View {
    let isMicrophone: Bool
    @ObservedObject private var meter = BoulderMeter.shared

    var body: some View {
        let strength: CGFloat = isMicrophone ? min(CGFloat(meter.level) * 1.6 + 0.12, 1) : 0.75
        return TimelineView(.animation(minimumInterval: 1 / 24)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 2.5) {
                ForEach(0..<5, id: \.self) { bar in
                    let sway = 0.5 + 0.5 * sin(time * 9 + Double(bar) * 1.3)
                    Capsule()
                        .fill(Color(red: 0.35, green: 0.93, blue: 0.86))
                        .frame(width: 3, height: 4 + 14 * CGFloat(sway) * strength)
                }
            }
            .frame(height: 20)
        }
    }
}
