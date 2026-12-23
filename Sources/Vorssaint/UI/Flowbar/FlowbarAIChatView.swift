// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import SwiftUI

/// The main chat: a greeting with starting points, then the conversation.
struct FlowbarAIChatView: View {
    @ObservedObject private var ai = FlowbarAIService.shared
    @ObservedObject private var settings = FlowbarSettings.shared
    @ObservedObject private var dock = FlowbarSideDockController.shared
    @ObservedObject private var history = FlowbarChatHistory.shared
    @State private var draft = ""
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
            }
            if lesson != nil { lessonEditor }
            FlowerComposer(draft: $draft) { ai.submit(&draft) }
        }
        .padding(.horizontal, FlowerStyle.pad)
        .padding(.bottom, 10)
    }

    private var toolbar: some View {
        HStack(spacing: 6) {
            Menu {
                ForEach(settings.allTutors) { tutor in
                    Button(tutor.name) { ai.activeTutor = tutor }
                }
            } label: {
                Text(ai.activeTutor.name)
                    .font(.system(size: 11, weight: .medium))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Choose a tutor")

            if ai.activeProvider == .group {
                Toggle("Summarize together", isOn: $settings.groupDebateSynthesis)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11))
            }
            Spacer()
            Menu {
                ForEach(history.chats) { chat in
                    Button("\(chat.title) (\(chat.provider.displayName))") { ai.open(chat) }
                }
                if history.chats.isEmpty {
                    Text("No earlier chats")
                } else {
                    Divider()
                    Button("Delete all chats", role: .destructive) { ai.deleteAllChats() }
                }
            } label: {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 12, weight: .medium))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Earlier chats")
            .accessibilityLabel("Earlier chats")
            FlowerIconButton(symbol: "square.and.pencil", help: "New chat") {
                ai.clear(provider: ai.activeProvider)
            }
        }
    }

    private var home: some View {
        ScrollView {
            VStack(spacing: 14) {
                FlowerBotFace(size: 92, mood: ai.isBusy ? .thinking : .idle)
                    .padding(.top, 22)
                VStack(spacing: 4) {
                    Text(greeting)
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(LinearGradient(
                            colors: [Color(red: 0.95, green: 0.47, blue: 0.62), FlowerStyle.accent],
                            startPoint: .leading, endPoint: .trailing
                        ))
                    Text("What should we work on?")
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                }

                if !settings.hasKey(for: ai.activeProvider) {
                    HStack {
                        Text("\(ai.activeProvider.displayName) is not set up yet.")
                            .font(.system(size: 11))
                        Spacer()
                        Button("Set up") { dock.selectedTab = .keys }
                            .controlSize(.small)
                    }
                    .flowerCard()
                }

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(Self.starters) { starter in
                        Button { begin(starter) } label: {
                            HStack(spacing: 9) {
                                Image(systemName: starter.symbol)
                                    .font(.system(size: 13))
                                    .foregroundStyle(FlowerStyle.accent)
                                    .frame(width: 18)
                                Text(starter.title)
                                    .font(.system(size: 12, weight: .medium))
                                Spacer(minLength: 0)
                            }
                            .padding(.vertical, 4)
                            .flowerCard()
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var greeting: String {
        let first = NSFullUserName().split(separator: " ").first.map(String.init) ?? ""
        return first.isEmpty ? "Hello" : "Hello, \(first)"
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
                                        tutor: message.agentName, provider: message.provider.rawValue)
    }

    private var lessonEditor: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Teach \(lesson?.tutor ?? "Flower") a better answer")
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
