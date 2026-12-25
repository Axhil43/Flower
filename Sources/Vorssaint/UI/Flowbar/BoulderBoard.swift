// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AppKit
import SwiftUI

/// The whiteboard that stands beside the screen while Boulder teaches. It
/// writes along with the voice and points at the parts it talks about.
final class BoulderBoard: ObservableObject {
    static let shared = BoulderBoard()

    private static let size = NSSize(width: 380, height: 560)
    private var panel: FlowbarDockPanel?
    /// How many steps have been explained so far. Nil shows everything.
    @Published private(set) var progress: Int?
    private var round = 0

    private init() {}

    var isOpen: Bool { panel?.isVisible == true }

    func show(on screen: NSScreen) {
        if panel == nil { panel = makePanel() }
        guard let panel else { return }
        let area = screen.visibleFrame
        // On the side the pointer is not on, so it covers less of the work.
        let onLeft = NSEvent.mouseLocation.x > area.midX + area.width * 0.2
        let x = onLeft ? area.minX + 14 : area.maxX - Self.size.width - 14
        let height = min(Self.size.height, area.height - 28)
        panel.setFrame(NSRect(x: x, y: area.midY - height / 2, width: Self.size.width, height: height), display: true)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.25
            panel.animator().alphaValue = 1
        }
        FlowerHaptics.step()
        narrate()
    }

    func close() {
        round += 1
        BoulderSpeech.shared.stop()
        FlowbarTutorEngine.shared.clear()
        panel?.orderOut(nil)
    }

    /// Says the lesson step by step, marking each part as it comes up.
    func narrate() {
        guard let lesson = FlowbarTutorEngine.shared.lesson else { return }
        round += 1
        guard !BoulderSpeech.shared.isMuted else {
            progress = nil
            FlowbarTutorEngine.shared.select(step: 0)
            return
        }
        progress = 0
        let current = round
        BoulderSpeech.shared.say(lesson.summary) { [weak self] in self?.explain(step: 0, of: lesson, round: current) }
    }

    func stopTalking() {
        round += 1
        progress = nil
        BoulderSpeech.shared.stop()
    }

    private func explain(step: Int, of lesson: FlowbarLesson, round current: Int) {
        guard round == current, lesson.steps.indices.contains(step) else {
            if round == current { progress = nil }
            return
        }
        FlowbarTutorEngine.shared.select(step: step)
        progress = step + 1
        FlowerHaptics.tap()
        BoulderSpeech.shared.say(lesson.steps[step].text) { [weak self] in
            self?.explain(step: step + 1, of: lesson, round: current)
        }
    }

    private func makePanel() -> FlowbarDockPanel {
        let panel = FlowbarDockPanel(contentRect: NSRect(origin: .zero, size: Self.size),
                                     styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.isFloatingPanel = true
        panel.level = FlowbarDimmingController.panelLevel
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.appearance = NSAppearance(named: .aqua)
        panel.onDismiss = { [weak self] in self?.close() }
        panel.contentView = NSHostingView(rootView: BoulderBoardView())
        return panel
    }
}

struct BoulderBoardView: View {
    @ObservedObject private var board = BoulderBoard.shared
    @ObservedObject private var tutor = FlowbarTutorEngine.shared
    @ObservedObject private var speech = BoulderSpeech.shared
    @ObservedObject private var guide = BoulderGuide.shared
    @State private var strokes: [[CGPoint]] = []
    @State private var stroke: [CGPoint] = []
    @State private var question = ""

    var body: some View {
        VStack(spacing: 8) {
            header.onFlowerFrame()
            VStack(alignment: .leading, spacing: 10) {
                if let lesson = tutor.lesson {
                    whiteboard(lesson)
                    steps(lesson)
                }
                HStack(spacing: 6) {
                    TextField("Ask more about this", text: $question).flowerField().onSubmit(ask)
                    if guide.phase == .thinking { ProgressView().controlSize(.small) }
                }
                Text("Or hold \(guide.key.label) and talk.")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .flowerInterior()
        }
        .padding(FlowerStyle.gap)
        .background(FlowerStyle.accent)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(.white.opacity(0.25), lineWidth: 1))
        .onChange(of: tutor.lesson?.title) { _, _ in strokes = [] }
    }

    private var header: some View {
        HStack(spacing: 4) {
            FlowerBotFace(size: 28, mood: speech.isSpeaking ? .listening : .idle)
            Text(verbatim: tutor.lesson?.title ?? "Whiteboard")
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
            Spacer(minLength: 4)
            BoulderVoiceMenu()
            FlowerIconButton(symbol: speech.isMuted ? "speaker.slash" : (speech.isSpeaking ? "stop.fill" : "speaker.wave.2"),
                             help: speech.isMuted ? "Turn the voice on" : (speech.isSpeaking ? "Stop talking" : "Say it again")) {
                if speech.isMuted {
                    speech.isMuted = false
                    board.narrate()
                } else if speech.isSpeaking {
                    board.stopTalking()
                } else {
                    board.narrate()
                }
            }
            FlowerIconButton(symbol: "xmark", help: "Close (Esc)") { board.close() }
        }
        .padding(.horizontal, 6)
    }

    /// How much of the board is written, in step with the voice.
    private func written(_ lesson: FlowbarLesson) -> Int {
        guard let progress = board.progress, !lesson.steps.isEmpty else { return lesson.board.count }
        return Int((Double(progress) / Double(lesson.steps.count) * Double(lesson.board.count)).rounded(.up))
    }

    private func whiteboard(_ lesson: FlowbarLesson) -> some View {
        ZStack(alignment: .topLeading) {
            Canvas { context, size in
                var grid = Path()
                for x in stride(from: CGFloat(20), to: size.width, by: 20) {
                    grid.move(to: CGPoint(x: x, y: 0))
                    grid.addLine(to: CGPoint(x: x, y: size.height))
                }
                for y in stride(from: CGFloat(20), to: size.height, by: 20) {
                    grid.move(to: CGPoint(x: 0, y: y))
                    grid.addLine(to: CGPoint(x: size.width, y: y))
                }
                context.stroke(grid, with: .color(FlowerStyle.accent.opacity(0.09)), lineWidth: 1)
            }
            VStack(alignment: .leading, spacing: 7) {
                ForEach(Array(lesson.board.enumerated()), id: \.offset) { index, line in
                    BoulderHandwriting(text: line, isWritten: index < written(lesson), isFirst: index == 0)
                }
            }
            .padding(12)
            Canvas { context, _ in
                for points in strokes + [stroke] where points.count > 1 {
                    var path = Path()
                    path.addLines(points)
                    context.stroke(path, with: .color(Color(red: 0.85, green: 0.22, blue: 0.24)),
                                   style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { stroke.append($0.location) }
                .onEnded { _ in
                    strokes.append(stroke)
                    stroke = []
                })
        }
        .frame(height: 230)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(FlowerStyle.accent.opacity(0.35), lineWidth: 1.5))
        .overlay(alignment: .bottomTrailing) {
            if !strokes.isEmpty {
                Button("Erase my drawing") { strokes = [] }
                    .controlSize(.small)
                    .padding(8)
            }
        }
    }

    private func steps(_ lesson: FlowbarLesson) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    Text(LocalizedStringKey(lesson.summary))
                        .font(.system(size: 12))
                        .textSelection(.enabled)
                    ForEach(lesson.steps) { step in
                        Button {
                            board.stopTalking()
                            tutor.select(step: step.id)
                            speech.say(step.text)
                        } label: {
                            HStack(alignment: .top, spacing: 8) {
                                Text("\(step.id + 1)")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 19, height: 19)
                                    .background(FlowerStyle.accent, in: Circle())
                                Text(verbatim: step.text)
                                    .font(.system(size: 12))
                                    .multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                            }
                            .flowerCard(selected: tutor.currentStep == step.id, padding: 7)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .id(step.id)
                    }
                }
            }
            .onChange(of: tutor.currentStep) { _, step in withAnimation { proxy.scrollTo(step, anchor: .center) } }
        }
    }

    private func ask() {
        let text = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, guide.phase == .off else { return }
        question = ""
        board.stopTalking()
        guide.ask(text)
    }
}

/// A line that writes itself from left to right.
private struct BoulderHandwriting: View {
    let text: String
    let isWritten: Bool
    let isFirst: Bool
    @Environment(\.accessibilityReduceMotion) private var isStill

    var body: some View {
        Text(verbatim: text)
            .font(.custom("Noteworthy-Bold", size: isFirst ? 18 : 16))
            .foregroundStyle(isFirst ? FlowerStyle.accent : Color(red: 0.12, green: 0.18, blue: 0.30))
            .fixedSize(horizontal: false, vertical: true)
            .mask(alignment: .leading) {
                GeometryReader { area in
                    Rectangle().frame(width: isWritten ? area.size.width + 8 : 0)
                }
            }
            .animation(isStill ? nil : .easeInOut(duration: min(Double(text.count) * 0.035, 1.6)), value: isWritten)
    }
}

/// Voices by accent, with how fast they talk.
struct BoulderVoiceMenu: View {
    @ObservedObject private var speech = BoulderSpeech.shared

    var body: some View {
        Menu {
            ForEach(speech.accentNames, id: \.self) { accent in
                Menu(accent) {
                    ForEach(speech.voices.filter { $0.accent == accent }) { voice in
                        Button {
                            speech.voiceID = voice.id
                            speech.isMuted = false
                            speech.say("Hello, I'm Boulder. This is how I sound.")
                        } label: {
                            if voice.id == speech.voiceID { Label(voice.name, systemImage: "checkmark") } else { Text(voice.name) }
                        }
                    }
                }
            }
            Divider()
            Button("Slower") { speech.speed = max(speech.speed - 0.05, 0.3) }
            Button("Faster") { speech.speed = min(speech.speed + 0.05, 0.65) }
        } label: {
            Image(systemName: "person.wave.2").font(.system(size: 12, weight: .medium))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .frame(width: 30)
        .help("Choose a voice")
    }
}
