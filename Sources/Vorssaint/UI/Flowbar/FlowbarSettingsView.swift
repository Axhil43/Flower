// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import ApplicationServices
import SwiftUI

struct FlowbarSettingsView: View {
    @ObservedObject private var settings = FlowbarSettings.shared
    @ObservedObject private var dock = FlowbarSideDockController.shared
    @ObservedObject private var ai = FlowbarAIService.shared
    @ObservedObject private var training = FlowbarTraining.shared
    @State private var canRecordScreen = CGPreflightScreenCaptureAccess()
    @State private var hasAccessibility = AXIsProcessTrusted()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                section("AI models") {
                    apiField("Claude", .claude, key: $settings.claudeAPIKey, model: $settings.claudeModel)
                    apiField("GPT", .gpt, key: $settings.openAIAPIKey, model: $settings.openAIModel)
                    apiField("Gemini", .gemini, key: $settings.geminiAPIKey, model: $settings.geminiModel)
                    apiField("Groq", .groq, key: $settings.groqAPIKey, model: $settings.groqModel)
                    HStack(spacing: 10) {
                        Text("Get a key:")
                        keyLink("Gemini", "https://aistudio.google.com/apikey")
                        keyLink("Groq", "https://console.groq.com/keys")
                        keyLink("Claude", "https://platform.claude.com/settings/keys")
                        keyLink("GPT", "https://platform.openai.com/api-keys")
                    }
                    Toggle("Fast answers: short, with less thinking", isOn: $settings.fastAnswers)
                    if let error = ai.modelListError {
                        caption(error)
                    }
                    caption("Keys are kept in your keychain and sent only to their own provider.")
                }

                section("Flower AI with Ollama (free, on this Mac)") {
                    Toggle("Use a local model", isOn: $settings.localEnabled)
                    HStack(spacing: 6) {
                        TextField("Model name", text: $settings.localModel).flowerField()
                        if let models = ai.availableModels[.local], !models.isEmpty {
                            Menu("Models") {
                                ForEach(models, id: \.self) { id in
                                    Button(id) { settings.localModel = id }
                                }
                            }
                            .fixedSize()
                        } else {
                            Button("Load models") { Task { await ai.loadModels(for: .local) } }
                                .controlSize(.small)
                        }
                    }
                    caption("Install Ollama from ollama.com, then run \"ollama pull gemma3\" in Terminal. Answers are weaker than the paid models.")
                }

                section("My AI (your own model)") {
                    TextField("Address, such as https://example.com/v1", text: $settings.customURL).flowerField()
                    TextField("Model name", text: $settings.customModel).flowerField()
                    SecureField("API key, if it needs one", text: $settings.customAPIKey).flowerField()
                    caption("Connects a model you trained and host, or any service with an OpenAI-compatible API.")
                }

                section("Teach your AI") {
                    caption("Press the graduation cap under an answer to correct it. Each tutor gets its last 4 corrections along with every question. Export saves the ones from Flower AI and My AI for training a model.")
                    ForEach(training.examples) { example in
                        HStack {
                            Text(verbatim: example.question)
                                .font(.system(size: 11))
                                .lineLimit(1)
                            Spacer()
                            FlowerIconButton(symbol: "trash", help: "Forget this example") { training.remove(example.id) }
                        }
                    }
                    Button("Export \(training.exportable.count) examples…") { training.export() }
                        .controlSize(.small)
                        .disabled(training.exportable.isEmpty)
                }

                section("Side panel") {
                    HStack {
                        label("Screen edge")
                        Spacer()
                        Picker("Screen edge", selection: $settings.dockEdge) {
                            ForEach(FlowbarDockEdge.allCases) { edge in
                                Text(edge.label).tag(edge)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 180)
                    }
                    Toggle("Open when the pointer touches the edge", isOn: $settings.edgeHoverEnabled)
                    Toggle("Close when the pointer leaves", isOn: $settings.autoHide)
                    Toggle("Show the mini bot", isOn: $settings.miniBotEnabled)
                    Toggle("Trackpad haptics", isOn: $settings.hapticsEnabled)
                    HStack {
                        label("Width")
                        Slider(value: $settings.panelWidth, in: 360...560) { editing in
                            if !editing && dock.isVisible { dock.show() }
                        }
                        .controlSize(.small)
                    }
                }

                section("Shortcuts") {
                    Toggle("Keyboard shortcuts", isOn: $settings.hotkeyEnabled)
                    ForEach(FlowbarShortcut.allCases, id: \.rawValue) { shortcut in
                        HStack {
                            label(shortcut.title)
                            Spacer()
                            if dock.failedShortcuts.contains(shortcut) {
                                caption("in use elsewhere")
                            }
                            Text(shortcut.keys)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                    }
                    caption("Or type a command in a message field: \(FlowbarCommand.helpText)")
                }

                section("Permissions") {
                    permission("Screen Recording", "Screenshots and annotation", granted: canRecordScreen) {
                        _ = CGRequestScreenCaptureAccess()
                        openPrivacy("Privacy_ScreenCapture")
                    }
                    permission("Accessibility", "Window and mouse tools", granted: hasAccessibility) {
                        openPrivacy("Privacy_Accessibility")
                    }
                    caption("macOS requires you to switch these on yourself. Reopen the app after changing Screen Recording.")
                }

                section("Discord mirror") {
                    SecureField("Webhook URL (optional)", text: $settings.discordWebhookURL).flowerField()
                    caption("If set, posts from This Mac are also copied to Discord, outside the lock. Leave empty to keep them private.")
                }
            }
            .toggleStyle(.checkbox)
            .font(.system(size: 11))
            .padding(FlowerStyle.pad)
        }
        .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) { _ in
            guard dock.isVisible else { return }
            canRecordScreen = CGPreflightScreenCaptureAccess()
            hasAccessibility = AXIsProcessTrusted()
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .flowerCard()
    }

    @ViewBuilder
    private func keyLink(_ name: String, _ address: String) -> some View {
        if let url = URL(string: address) { Link(name, destination: url) }
    }

    private func label(_ text: String) -> some View {
        Text(text).font(.system(size: 11))
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func permission(_ name: String, _ use: String, granted: Bool, allow: @escaping () -> Void) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                label(name)
                caption(use)
            }
            Spacer()
            if granted {
                Label("Allowed", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.green)
            } else {
                Button("Allow…", action: allow).controlSize(.small)
            }
        }
    }

    private func openPrivacy(_ pane: String) {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") else { return }
        NSWorkspace.shared.open(url)
    }

    private func apiField(_ name: String, _ provider: FlowbarAIProvider,
                          key: Binding<String>, model: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            label(name)
            SecureField("API key", text: key).flowerField()
            HStack(spacing: 6) {
                TextField("Model ID", text: model).flowerField()
                if let models = ai.availableModels[provider], !models.isEmpty {
                    Menu("Models") {
                        ForEach(models, id: \.self) { id in
                            Button(id) { model.wrappedValue = id }
                        }
                    }
                    .fixedSize()
                } else {
                    Button("Load models") {
                        Task { await ai.loadModels(for: provider) }
                    }
                    .controlSize(.small)
                    .disabled(key.wrappedValue.isEmpty)
                }
            }
        }
    }
}
