// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import SwiftUI

/// The lesson beside the screen: steps, highlights and a whiteboard.
struct FlowbarTeachView: View {
    @ObservedObject private var tutor = FlowbarTutorEngine.shared
    @ObservedObject private var ai = FlowbarAIService.shared
    @State private var question = ""
    @State private var strokes: [[CGPoint]] = []
    @State private var stroke: [CGPoint] = []

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                TextField("What should I explain?", text: $question)
                    .flowerField()
                    .onSubmit { ask() }
                Button("Explain my screen") { ask() }
                    .controlSize(.small)
                    .disabled(tutor.isWorking)
            }
            HStack {
                Menu(ai.activeTutor.name) {
                    ForEach(FlowbarSettings.shared.allTutors) { agent in
                        Button(agent.name) { ai.activeTutor = agent }
                    }
                }
                .fixedSize()
                Spacer()
                Text(tutor.provider.map { "Sends a screenshot to \($0.displayName)" } ?? "No model set up")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if tutor.isWorking {
                        ProgressView().controlSize(.small)
                    }
                    if let error = tutor.errorText {
                        Text(error)
                            .font(.system(size: 11))
                            .foregroundStyle(FlowerStyle.warning)
                    }
                    if let lesson = tutor.lesson {
                        lessonView(lesson)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            whiteboard
        }
        .padding(.horizontal, FlowerStyle.pad)
        .padding(.bottom, 10)
    }

    @ViewBuilder
    private func lessonView(_ lesson: FlowbarLesson) -> some View {
        Text(lesson.title)
            .font(.system(size: 13, weight: .semibold))
        Text(lesson.summary)
            .font(.system(size: 11.5))
            .textSelection(.enabled)

        ForEach(lesson.steps) { step in
            Button {
                tutor.select(step: step.id)
            } label: {
                HStack(alignment: .top, spacing: 8) {
                    Text("\(step.id + 1)")
                        .font(.system(size: 11, weight: .bold))
                    Text(step.text)
                        .font(.system(size: 11.5))
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .flowerCard(selected: tutor.currentStep == step.id, padding: 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }

        HStack {
            Button("Next step") { tutor.select(step: tutor.currentStep + 1) }
                .disabled(tutor.currentStep + 1 >= lesson.steps.count)
            Button("Hide highlight") { tutor.hideHighlight() }
            Spacer()
            Button("Clear lesson") { tutor.clear() }
        }
        .controlSize(.small)
    }

    private var whiteboard: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Whiteboard")
                    .font(.system(size: 11, weight: .semibold))
                Spacer()
                Button("Erase") { strokes = [] }
                    .controlSize(.mini)
                    .disabled(strokes.isEmpty)
            }
            ZStack(alignment: .topLeading) {
                Color.white
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(Array((tutor.lesson?.board ?? []).enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(.black)
                    }
                }
                .padding(8)
                Canvas { context, _ in
                    for points in strokes + [stroke] where points.count > 1 {
                        var path = Path()
                        path.addLines(points)
                        context.stroke(path, with: .color(.blue),
                                       style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { stroke.append($0.location) }
                        .onEnded { _ in
                            strokes.append(stroke)
                            stroke = []
                        }
                )
            }
            .frame(height: 170)
            .clipShape(RoundedRectangle(cornerRadius: FlowerStyle.cardRadius, style: .continuous))
        }
    }

    private func ask() {
        let text = question
        question = ""
        BoulderGuide.shared.ask(text.isEmpty ? "Explain what is on my screen." : text)
    }
}
