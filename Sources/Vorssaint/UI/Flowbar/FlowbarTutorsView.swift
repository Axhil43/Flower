// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import SwiftUI

struct FlowbarTutorsView: View {
    @ObservedObject private var settings = FlowbarSettings.shared
    @ObservedObject private var ai = FlowbarAIService.shared
    @ObservedObject private var dock = FlowbarSideDockController.shared
    @State private var showingCreator = false
    @State private var newName = ""
    @State private var newRole = ""
    @State private var newPrompt = ""
    @State private var newProvider: FlowbarAIProvider = .local

    @AppStorage("boulder.showsPathways") private var showsPathways = false

    var body: some View {
        VStack(spacing: 0) {
            FlowerSegments(options: [(value: false, label: "Agents"), (value: true, label: "Biochemical pathways")],
                           selection: showsPathways) { showsPathways = $0 }
                .padding(.horizontal, 12)
            if showsPathways { BoulderPathwaysView() } else { agents }
        }
    }

    private var agents: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Your agents")
                            .font(.system(size: 12.5, weight: .bold))
                        Text("Each one can use its own AI. Boulder AI works right away.")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        withAnimation { showingCreator.toggle() }
                    } label: {
                        Label(showingCreator ? "Cancel" : "New agent", systemImage: showingCreator ? "xmark" : "plus")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }

                if showingCreator {
                    VStack(alignment: .leading, spacing: 6) {
                        TextField("Name, such as AP Human Geo Coach", text: $newName)
                            .textFieldStyle(.roundedBorder)
                            .controlSize(.small)
                        TextField("Short role", text: $newRole)
                            .textFieldStyle(.roundedBorder)
                            .controlSize(.small)
                        Picker("Default model", selection: $newProvider) {
                            ForEach(FlowbarAIProvider.allCases) { p in
                                Text(p.displayName).tag(p)
                            }
                        }
                        .pickerStyle(.menu)
                        .controlSize(.small)
                        TextField("System instructions...", text: $newPrompt, axis: .vertical)
                            .textFieldStyle(.roundedBorder)
                            .lineLimit(2...4)
                            .controlSize(.small)
                        HStack {
                            Spacer()
                            Button("Save agent") {
                                let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                                guard !name.isEmpty else { return }
                                let agent = FlowbarTutorAgent(
                                    id: UUID(),
                                    name: name,
                                    role: newRole.isEmpty ? "Custom assistant" : newRole,
                                    systemPrompt: newPrompt.isEmpty ? "You are \(name), a helpful specialized tutor and research assistant." : newPrompt,
                                    sfSymbol: "sparkles.rectangle.stack.fill",
                                    defaultProvider: newProvider,
                                    accentHex: "#5EA0FF"
                                )
                                settings.customTutors.append(agent)
                                ai.activeTutor = agent
                                newName = ""; newRole = ""; newPrompt = ""
                                showingCreator = false
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                    }
                    .padding(10)
                    .background(FlowerStyle.fill, in: RoundedRectangle(cornerRadius: 12))
                }

                ForEach(settings.allTutors) { tutor in
                    let active = ai.activeTutor.id == tutor.id
                    HStack(spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10)
                                .fill(tutor.accentColor.opacity(0.22))
                                .frame(width: 36, height: 36)
                            Image(systemName: tutor.sfSymbol)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(tutor.accentColor)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 5) {
                                Text(tutor.name)
                                    .font(.system(size: 12, weight: .bold))
                                if active {
                                    Text("ACTIVE")
                                        .font(.system(size: 10, weight: .heavy))
                                        .padding(.horizontal, 4.5)
                                        .padding(.vertical, 1.5)
                                        .background(Color.green.opacity(0.25), in: Capsule())
                                        .foregroundStyle(.green)
                                }
                            }
                            Text(tutor.role)
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Menu {
                            ForEach([FlowbarAIProvider.local, .gemini, .claude, .gpt, .grok, .groq, .custom, .group]) { choice in
                                Button(settings.hasKey(for: choice) ? choice.displayName : "\(choice.displayName) (not set up)") {
                                    settings.agentModels[tutor.id.uuidString] = choice.rawValue
                                }
                            }
                        } label: {
                            Text(settings.provider(for: tutor).displayName).font(.system(size: 10.5))
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                        .help("Which AI this agent uses")
                        Button("Chat") {
                            ai.begin(with: tutor)
                            dock.selectedTab = .chat
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    .padding(9)
                    .background(Color.primary.opacity(active ? 0.09 : 0.05), in: RoundedRectangle(cornerRadius: 12))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(active ? tutor.accentColor.opacity(0.5) : FlowerStyle.fill, lineWidth: 1)
                    )
                }
            }
            .padding(12)
        }
    }
}
