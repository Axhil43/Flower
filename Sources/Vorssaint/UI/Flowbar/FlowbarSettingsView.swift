// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import SwiftUI

struct FlowbarSettingsView: View {
    @ObservedObject private var settings = FlowbarSettings.shared
    @ObservedObject private var dock = FlowbarSideDockController.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                sectionCard(title: "FLOWER CHATBOT", icon: "sparkle", color: .purple) {
                    Picker("Engine", selection: $settings.localEngine) {
                        Text("Flower model").tag("Flower model")
                        Text("Apple Intelligence").tag("Apple Intelligence")
                        Text("Local model").tag("Local model")
                    }
                    .pickerStyle(.menu)
                    if settings.localEngine == "Flower model" {
                        TextField("FlowerModel directory", text: $settings.flowerModelRoot)
                        Text(FlowerModelRunner.isReady(root: settings.flowerModelRoot) ? "Local Flower adapter is ready." : "Run the local setup in FlowerModel/README.md first.")
                            .font(.system(size: 10)).foregroundStyle(.secondary)
                    } else if settings.localEngine == "Local model" {
                        TextField("Local chat-completions URL", text: $settings.localEndpoint)
                        TextField("Model name", text: $settings.localModelName)
                        Text("Connect a model server running on this Mac, such as Ollama.")
                            .font(.system(size: 10)).foregroundStyle(.secondary)
                    } else {
                        Text("Apple Intelligence requires a supported Mac and macOS 26 or later.")
                            .font(.system(size: 10)).foregroundStyle(.secondary)
                    }
                    Text("Personal instructions").font(.system(size: 11, weight: .semibold))
                    TextEditor(text: $settings.customInstructions)
                        .frame(height: 58)
                        .scrollContentBackground(.hidden)
                        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
                    Text("Reference material").font(.system(size: 11, weight: .semibold))
                    TextEditor(text: $settings.customKnowledge)
                        .frame(height: 78)
                        .scrollContentBackground(.hidden)
                        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
                    Text("These settings provide context to the model. Model training happens separately.")
                        .font(.system(size: 10)).foregroundStyle(.secondary)
                }

                sectionCard(title: "AI MODEL API KEYS", icon: "key.fill", color: .orange) {
                    apiField(label: "Anthropic Claude", placeholder: "sk-ant-...", text: $settings.claudeAPIKey, model: $settings.claudeModel)
                    apiField(label: "OpenAI GPT", placeholder: "sk-...", text: $settings.openAIAPIKey, model: $settings.openAIModel)
                    apiField(label: "Google Gemini", placeholder: "AIza...", text: $settings.geminiAPIKey, model: $settings.geminiModel)
                    Text("Keys are saved locally on your Mac only and sent straight to each provider's API.")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.secondary)
                }

                sectionCard(title: "SIDE DOCK & TRIGGERS", icon: "sidebar.right", color: .blue) {
                    HStack {
                        Text("Screen Edge")
                            .font(.system(size: 11, weight: .semibold))
                        Spacer()
                        Picker("", selection: $settings.dockEdge) {
                            ForEach(FlowbarDockEdge.allCases) { edge in
                                Text(edge.label).tag(edge)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 170)
                        .controlSize(.small)
                    }

                    Toggle("Stage Manager-style edge hover pop-out", isOn: $settings.edgeHoverEnabled)
                        .font(.system(size: 11))
                    Toggle("Keyboard shortcuts (⌃⌥S dock · ⌥⌘A annotate · ⌃⌥F mini)", isOn: $settings.hotkeyEnabled)
                        .font(.system(size: 11))
                    Toggle("Haptic feedback", isOn: $settings.hapticsEnabled)
                        .font(.system(size: 11))
                    Toggle("Pin Side Hub open", isOn: $settings.isPinned)
                        .font(.system(size: 11))

                    HStack {
                        Text("Panel Width")
                            .font(.system(size: 11))
                        Slider(value: $settings.panelWidth, in: 350...540)
                            .controlSize(.small)
                            .onChange(of: settings.panelWidth) { _, _ in
                                if dock.isVisible { dock.show() }
                            }
                        Text("\(Int(settings.panelWidth))pt")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }

                sectionCard(title: "DISCORD SERVER BRIDGE", icon: "number.square.fill", color: Color(red: 0.35, green: 0.40, blue: 0.95)) {
                    TextField("Optional Discord Webhook URL", text: $settings.discordWebhookURL)
                        .textFieldStyle(.roundedBorder)
                        .controlSize(.small)
                    Text("When set, messages posted in your Flowbar DC Server mirror directly to your Discord channel.")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(12)
        }
    }

    private func sectionCard<Content: View>(title: String, icon: String, color: Color, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(color)
                Text(title)
                    .font(.system(size: 9.5, weight: .heavy))
                    .foregroundStyle(.secondary)
            }
            content()
        }
        .padding(11)
        .background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.08), lineWidth: 1))
    }

    private func apiField(label: String, placeholder: String, text: Binding<String>, model: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(label)
                    .font(.system(size: 10.5, weight: .semibold))
                Spacer()
                Circle()
                    .fill(text.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Color.orange.opacity(0.75) : Color.green)
                    .frame(width: 6, height: 6)
            }
            SecureField(placeholder, text: text)
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)
            TextField("Model ID", text: model)
                .textFieldStyle(.roundedBorder)
                .controlSize(.mini)
                .font(.system(size: 10, design: .monospaced))
        }
    }
}
