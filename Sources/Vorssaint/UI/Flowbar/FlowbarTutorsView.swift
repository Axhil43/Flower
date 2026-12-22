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
    @State private var newProvider: FlowbarAIProvider = .group

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Personalized AI Tutors & Agents")
                            .font(.system(size: 12.5, weight: .bold))
                        Text("Click any bot to launch it inside your preferred model or the R&D Group.")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        withAnimation { showingCreator.toggle() }
                    } label: {
                        Label(showingCreator ? "Cancel" : "New Bot", systemImage: showingCreator ? "xmark" : "plus")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }

                if showingCreator {
                    VStack(alignment: .leading, spacing: 6) {
                        TextField("Bot name (e.g. AP Human Geo Coach)", text: $newName)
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
                        .pickerStyle(.segmented)
                        .controlSize(.small)
                        TextField("System instructions...", text: $newPrompt, axis: .vertical)
                            .textFieldStyle(.roundedBorder)
                            .lineLimit(2...4)
                            .controlSize(.small)
                        HStack {
                            Spacer()
                            Button("Save Bot") {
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
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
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
                                        .font(.system(size: 7.5, weight: .heavy))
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
                        Button("Use") {
                            ai.activeTutor = tutor
                            ai.activeProvider = tutor.defaultProvider
                            dock.selectedTab = .chat
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    .padding(9)
                    .background(Color.white.opacity(active ? 0.09 : 0.05), in: RoundedRectangle(cornerRadius: 12))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(active ? tutor.accentColor.opacity(0.5) : Color.white.opacity(0.08), lineWidth: 1)
                    )
                }
            }
            .padding(12)
        }
    }
}
