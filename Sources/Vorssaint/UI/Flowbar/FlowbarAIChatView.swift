// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import SwiftUI

/// The main chat: a greeting with starting points, then the conversation.
struct FlowbarAIChatView: View {
    @ObservedObject private var ai = FlowbarAIService.shared
    @ObservedObject private var settings = FlowbarSettings.shared
    @ObservedObject private var dock = FlowbarSideDockController.shared
    @ObservedObject private var projects = BoulderProjects.shared
    @State private var draft = ""
    @State private var newKey = ""
    /// The answer being corrected, if any.
    @State private var lesson: FlowbarTrainingExample?

    private struct Starter: Identifiable {
        let tutor: String
        let title: String
        let symbol: String
        /// Put in the message box to finish. Nil looks at the screen instead.
        let opening: String?
        var id: String { tutor }
    }

    private static let starters = [
        Starter(tutor: "Screen Explainer", title: "Explain my screen", symbol: "viewfinder", opening: nil),
        Starter(tutor: "Study Tutor", title: "Help me study", symbol: "graduationcap", opening: "Help me understand "),
        Starter(tutor: "Code Reviewer", title: "Review my code", symbol: "chevron.left.forwardslash.chevron.right",
                opening: "Review this code: "),
        Starter(tutor: "Exam Coach", title: "Quiz me", symbol: "checklist", opening: "Quiz me on "),
        Starter(tutor: "Task Planner", title: "Plan my day", symbol: "calendar", opening: "Help me plan "),
        Starter(tutor: "Research Analyst", title: "Research a topic", symbol: "magnifyingglass", opening: "Research ")
    ]

    private var messages: [FlowbarChatMessage] { ai.messages(for: ai.activeProvider) }

    var body: some View {
        VStack(spacing: 10) {
            toolbar
            if messages.isEmpty {
                home
            } else {
                FlowerMessageList(messages: messages, teach: beginTeaching)
                if lesson != nil { lessonEditor.frame(maxWidth: 760) }
                composer.padding(.bottom, 14)
            }
        }
        .padding(.horizontal, FlowerStyle.pad)
        .background { if messages.isEmpty { glow } }
    }

    private var composer: some View {
        FlowerComposer(draft: $draft) { ai.submit(&draft) }.frame(maxWidth: 760)
    }

    /// A soft light behind the start page.
    private var glow: some View {
        GeometryReader { area in
            RadialGradient(colors: [Color(red: 0.06, green: 0.32, blue: 0.40).opacity(0.55), Color(red: 0.05, green: 0.12, blue: 0.24).opacity(0.35), .clear],
                           center: UnitPoint(x: 0.5, y: 0.72), startRadius: 0, endRadius: max(area.size.width, area.size.height) * 0.55)
        }
        .allowsHitTesting(false)
    }

    private var toolbar: some View {
        HStack(spacing: 6) {
            Menu {
                ForEach(settings.allTutors) { tutor in
                    Button(tutor.name) { ai.begin(with: tutor) }
                }
            } label: {
                Text(ai.activeTutor.name)
                    .font(.system(size: 12, weight: .medium))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Choose an agent")
            if let project = projects.current {
                Label(project.name, systemImage: "folder").font(.system(size: 11.5)).foregroundStyle(.secondary)
            }
            if ai.activeProvider == .group {
                Toggle("Summarize together", isOn: $settings.groupDebateSynthesis)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11))
            }
            Spacer()
            FlowerIconButton(symbol: "square.and.pencil", help: "New chat") {
                ai.clear(provider: ai.activeProvider)
            }
        }
    }

    private var home: some View {
        GeometryReader { area in
            ScrollView {
                VStack(spacing: 20) {
                    FlowerBotFace(size: 104, mood: ai.isBusy ? .thinking : .idle)
                    VStack(spacing: 6) {
                        Text("Hey, \(BoulderName.first)")
                            .font(.system(size: 34, weight: .medium))
                        Text("I'm Boulder. What should we work on?")
                            .font(.system(size: 14.5))
                            .foregroundStyle(.secondary)
                    }
                    if !settings.hasKey(for: ai.activeProvider) { setUp.frame(maxWidth: 560) }
                    composer
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 168), spacing: 8)], spacing: 8) {
                        ForEach(Self.starters) { starter in
                            Button { begin(starter) } label: {
                                Label(starter.title, systemImage: starter.symbol)
                                    .font(.system(size: 12.5))
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 9)
                                    .background(FlowerStyle.fill, in: Capsule())
                                    .overlay(Capsule().stroke(FlowerStyle.stroke, lineWidth: 1))
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(maxWidth: 620)
                }
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity, minHeight: area.size.height)
            }
        }
    }

    /// The shortest way to a working AI: Boulder AI if anything is connected,
    /// otherwise a free key pasted right here.
    @ViewBuilder
    private var setUp: some View {
        if settings.hasKey(for: .local) {
            HStack {
                Text("\(ai.activeProvider.displayName) is not set up yet.")
                    .font(.system(size: 11))
                Spacer()
                Button("Use Boulder AI") { ai.activeProvider = .local }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                Button("Set up") { dock.selectedTab = .keys }
                    .controlSize(.small)
            }
            .flowerCard()
        } else {
            VStack(alignment: .leading, spacing: 7) {
                Text("Give Boulder a brain. It's free and downloads nothing.")
                    .font(.system(size: 12, weight: .semibold))
                if let page = URL(string: "https://aistudio.google.com/apikey") {
                    Link("1. Get a free key from Google", destination: page)
                        .font(.system(size: 12))
                }
                Text("2. Copy it and paste it here:").font(.system(size: 12))
                HStack(spacing: 6) {
                    SecureField("Google key", text: $newKey).flowerField().onSubmit(useKey)
                    Button("Use it", action: useKey)
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .disabled(newKey.isEmpty)
                }
            }
            .flowerCard(tint: FlowerStyle.accent)
        }
    }

    private func useKey() {
        let key = newKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        settings.geminiAPIKey = key
        ai.activeProvider = .local
        newKey = ""
        FlowerHaptics.step()
    }

    private func begin(_ starter: Starter) {
        FlowerHaptics.tap()
        if let tutor = FlowbarTutorAgent.builtIn.first(where: { $0.name == starter.tutor }) {
            ai.activeTutor = tutor
        }
        if let opening = starter.opening {
            draft = opening
        } else {
            dock.run(.explain(""))
        }
    }

    // MARK: - Teaching the user's own AI

    private func beginTeaching(_ message: FlowbarChatMessage) {
        guard let index = messages.firstIndex(where: { $0.id == message.id }),
              let question = messages[..<index].last(where: { $0.role == "user" }) else { return }
        lesson = FlowbarTrainingExample(question: question.text, answer: message.text,
                                        tutor: message.agentName,
                                        provider: taughtBy(message))
    }

    /// Answers that came from a company's AI count as that company's, also
    /// when Boulder AI passed them on, and so stay out of training files.
    private func taughtBy(_ message: FlowbarChatMessage) -> String {
        guard message.provider == .local, let service = message.poweredBy else { return message.provider.rawValue }
        let own = [BoulderRoute.trained.label, BoulderRoute.ollama.label]
        return own.contains(service) ? message.provider.rawValue : FlowbarAIProvider.group.rawValue
    }

    private var lessonEditor: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Teach \(lesson?.tutor ?? "Boulder") a better answer")
                .font(.system(size: 12, weight: .semibold))
            Text(verbatim: lesson?.question ?? "")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(2)
            TextEditor(text: Binding(get: { lesson?.answer ?? "" }, set: { lesson?.answer = $0 }))
                .font(.system(size: 12))
                .scrollContentBackground(.hidden)
                .frame(height: 90)
                .flowerCard(padding: 4)
            HStack {
                Spacer()
                Button("Cancel") { lesson = nil }
                Button("Teach") {
                    if let lesson {
                        FlowbarTraining.shared.add(question: lesson.question, answer: lesson.answer,
                                                   tutor: lesson.tutor, provider: lesson.provider)
                    }
                    lesson = nil
                    FlowerHaptics.step()
                }
                .buttonStyle(.borderedProminent)
            }
            .controlSize(.small)
        }
        .flowerCard()
    }
}
