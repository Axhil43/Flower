// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import ApplicationServices
import SwiftUI

struct FlowbarSettingsView: View {
    @ObservedObject private var settings = FlowbarSettings.shared
    @ObservedObject private var dock = FlowbarSideDockController.shared
    @ObservedObject private var ai = FlowbarAIService.shared
    @ObservedObject private var local = FlowerLocalAI.shared
    @ObservedObject private var training = FlowbarTraining.shared
    @ObservedObject private var knownPlaces = BoulderPlaces.shared
    @State private var placeName = ""
    @State private var placeAddress = ""
    @ObservedObject private var services = BoulderServices.shared
    @ObservedObject private var wake = BoulderWake.shared
    @ObservedObject private var guide = BoulderGuide.shared
    @ObservedObject private var speech = BoulderSpeech.shared
    @ObservedObject private var island = BoulderIsland.shared
    @State private var canRecordScreen = CGPreflightScreenCaptureAccess()
    @State private var hasAccessibility = AXIsProcessTrusted()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                section("AI models") {
                    apiField("Claude", .claude, key: $settings.claudeAPIKey, model: $settings.claudeModel)
                    apiField("GPT", .gpt, key: $settings.openAIAPIKey, model: $settings.openAIModel)
                    apiField("Gemini", .gemini, key: $settings.geminiAPIKey, model: $settings.geminiModel)
                    apiField("Grok (by xAI)", .grok, key: $settings.grokAPIKey, model: $settings.grokModel)
                    apiField("Groq (fast, has a free plan)", .groq, key: $settings.groqAPIKey, model: $settings.groqModel)
                    HStack(spacing: 10) {
                        Text("Get a key:")
                        keyLink("Gemini", "https://aistudio.google.com/apikey")
                        keyLink("Grok", "https://console.x.ai")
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

                section("Add more AIs") { moreServices }

                section("Boulder AI") { flowerChatbot }

                section("My AI (your own model)") {
                    TextField("Address, such as https://example.com/v1", text: $settings.customURL).flowerField()
                    TextField("Model name", text: $settings.customModel).flowerField()
                    SecureField("API key, if it needs one", text: $settings.customAPIKey).flowerField()
                    caption("Connects a model you trained and host, or any service with an OpenAI-compatible API.")
                }

                section("Teach your AI") {
                    caption("Press the graduation cap under an answer to correct it. Each tutor gets its last 4 corrections along with every question. Train uses the ones from Boulder AI and My AI.")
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

                section("Talk and draw") {
                    heyBoulder
                    HStack {
                        label("Hold to talk")
                        Spacer()
                        Picker("Hold to talk", selection: $guide.key) {
                            ForEach(BoulderGuide.Key.allCases, id: \.self) { key in Text(key.label).tag(key) }
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
                    if !hasAccessibility {
                        HStack {
                            caption("Boulder can't hear the key yet. Allow Accessibility.")
                            Spacer()
                            Button("Allow…") {
                                _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
                            }
                            .controlSize(.small)
                        }
                    }
                    caption("Hold the key, talk, and draw on the screen if you like. Let go and Boulder explains it, or does it. If Fn opens emoji on your Mac, use Control.")
                    HStack {
                        label("Voice")
                        Spacer()
                        Picker("Voice", selection: $speech.voiceID) {
                            ForEach(speech.accentNames, id: \.self) { accent in
                                Section(accent) {
                                    ForEach(speech.voices.filter { $0.accent == accent }) { voice in
                                        Text("\(accent): \(voice.name)").tag(voice.id)
                                    }
                                }
                            }
                        }
                        .labelsHidden()
                        .frame(maxWidth: 260)
                        Button("Hear it") { speech.say(BoulderSpeech.sample) }.controlSize(.small)
                    }
                    HStack {
                        label("Speed")
                        Slider(value: $speech.speed, in: 0.3...0.65).controlSize(.small)
                    }
                    Toggle("Don't speak", isOn: $speech.isMuted)
                    caption(speech.note ?? "“Studio” voices come from Gemini and sound the most human, but a free key covers only about 10 replies a day, and what is said goes to Google. “Natural” ones run on your Mac without a limit.")
                    Button("Get natural Mac voices…") { BoulderSpeech.openVoiceDownloads() }.controlSize(.small)
                }

                section("Places") { places }

                section("Window and notch") {
                    HStack {
                        label("Boulder opens at")
                        Spacer()
                        Picker("Screen edge", selection: $settings.dockEdge) {
                            ForEach(FlowbarDockEdge.allCases) { edge in
                                Text(edge.label).tag(edge)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 330)
                    }
                    Toggle("Show Boulder in the notch", isOn: $island.isEnabled)
                    Toggle("Open when the pointer touches the side", isOn: $settings.edgeHoverEnabled)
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
                    permission("Screen Recording", "Explaining, watching and using your Mac", granted: canRecordScreen) {
                        _ = CGRequestScreenCaptureAccess()
                        openPrivacy("Privacy_ScreenCapture")
                    }
                    permission("Accessibility", "Hold to talk, clicking and typing", granted: hasAccessibility) {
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
        .task { await speech.loadStudioVoices() }
        .task { if settings.localEngine == .ollama && settings.localEnabled { await ai.loadModels(for: .local) } }
        .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) { _ in
            guard dock.isVisible else { return }
            canRecordScreen = CGPreflightScreenCaptureAccess()
            hasAccessibility = AXIsProcessTrusted()
        }
    }

    @ViewBuilder
    private var moreServices: some View {
        caption("The more you add, the less often Boulder has to wait. Each key is free to make unless it says so.")
        ForEach(services.all) { BoulderServiceRow(service: $0) }
        Menu("Add an AI") {
            ForEach(BoulderServices.presets) { preset in
                Button("\(preset.name): \(preset.price)") { services.add(preset) }
            }
        }
        .fixedSize()
        if let problem = services.problem { caption(problem) }
    }

    @ViewBuilder
    private var places: some View {
        caption("Teach Boulder where things are. Open a page and say “remember this page as home access center”, or add it here. Then “go to home access center” opens it at once.")
        ForEach(knownPlaces.all) { place in
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    label(place.name)
                    caption(place.address).lineLimit(1)
                }
                Spacer()
                FlowerIconButton(symbol: "trash", help: "Forget this place") { knownPlaces.remove(place) }
            }
        }
        HStack {
            TextField("Name", text: $placeName).flowerField()
            TextField("Address", text: $placeAddress).flowerField()
            Button("Add") {
                if knownPlaces.add(placeName, address: placeAddress) {
                    placeName = ""
                    placeAddress = ""
                }
            }
            .controlSize(.small)
            .disabled(placeName.isEmpty || placeAddress.isEmpty)
        }
    }

    @ViewBuilder
    private var heyBoulder: some View {
        Toggle("Listen for “Boulder”", isOn: $wake.isOn)
        caption(wake.problem ?? "Say “Boulder, close this tab”. For half a minute after that, leave the name out: “go to my other tab”. Say “stop” to end anything. The microphone stays on, so your Mac shows its orange dot. Speech is recognized on your Mac.")
        if wake.isOn {
            caption(wake.isListening ? "Listening now. Last heard: \(wake.lastWords.isEmpty ? "nothing yet" : wake.lastWords)" : "Resting for a moment.")
        }
    }

    @ViewBuilder
    private var flowerChatbot: some View {
        FlowerSegments(options: FlowerLocalEngine.allCases.map { (value: $0, label: $0.label) },
                       selection: settings.localEngine) { settings.localEngine = $0 }
        caption("Answers now come from \(settings.boulderRoute.label).")
        if settings.localEngine == .online {
            caption("Asks your AIs in turn: Groq, Gemini, the ones you added, then Claude and GPT. When one is over its limit, the next one answers. Takes no space on your Mac.")
        } else if settings.localEngine == .trained {
            if local.isReady {
                HStack(spacing: 6) {
                    Button("Train with my \(training.exportable.count) corrections") { Task { await local.train() } }
                        .disabled(training.exportable.isEmpty)
                    if local.hasOwnTraining {
                        Button("Undo training") { local.forgetTraining() }
                    }
                }
                .disabled(local.step != nil)
                caption("Correct its answers in the chat with the graduation cap, then train. It takes a few minutes. It is a small model, so check what it says.")
            } else {
                Button("Set up") { Task { await local.setUpTrained() } }
                    .buttonStyle(.borderedProminent)
                    .disabled(local.step != nil)
                caption("Installs the small model you trained. It downloads about 2 GB and needs 5 GB free.")
            }
        } else {
            HStack(spacing: 6) {
                TextField("Model name", text: $settings.localModel).flowerField()
                Menu("Models") {
                    ForEach(FlowerLocalAI.suggestedModels, id: \.self) { id in
                        Button(id) { settings.localModel = id }
                    }
                    ForEach(ai.availableModels[.local] ?? [], id: \.self) { id in
                        Button("\(id) (downloaded)") { settings.localModel = id }
                    }
                }
                .fixedSize()
            }
            HStack(spacing: 10) {
                Button("Download and use") { Task { await local.setUpOllama(model: settings.localModel) } }
                    .buttonStyle(.borderedProminent)
                    .disabled(local.step != nil || settings.localModel.isEmpty)
                if local.needsOllama { keyLink("Get Ollama", "https://ollama.com/download") }
            }
            caption("Runs open models with the free Ollama app. They take 2 to 4 GB each.")
        }
        if let step = local.step {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(step)
                Spacer()
                Button("Stop") { local.cancel() }
            }
        }
        if let problem = local.problem {
            Text(problem)
                .foregroundStyle(FlowerStyle.warning)
                .fixedSize(horizontal: false, vertical: true)
        }
        if settings.localEngine == .ollama || (settings.localEngine == .trained && local.isReady) {
            Toggle("Use it for Boulder AI", isOn: $settings.localEnabled)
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

/// One of the AIs the user added: its key, model and address.
private struct BoulderServiceRow: View {
    let service: BoulderServices.Service
    @ObservedObject private var services = BoulderServices.shared
    @State private var key = ""

    private var preset: BoulderServices.Preset? { BoulderServices.presets.first { !$0.address.isEmpty && $0.address == service.address } }

    private func field(_ path: WritableKeyPath<BoulderServices.Service, String>) -> Binding<String> {
        Binding(get: { service[keyPath: path] }, set: { text in
            var changed = service
            changed[keyPath: path] = text
            services.update(changed)
        })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                TextField("Name", text: field(\.name)).textFieldStyle(.plain).font(.system(size: 12.5, weight: .semibold))
                if let page = preset.flatMap({ URL(string: $0.keyPage) }) { Link("Get a key", destination: page).font(.system(size: 11)) }
                FlowerIconButton(symbol: "trash", help: "Remove this AI") { services.remove(service) }
            }
            SecureField("API key", text: $key).flowerField().onChange(of: key) { _, text in services.setKey(text, for: service.id) }
            if preset == nil { TextField("Address, such as https://example.com/v1", text: field(\.address)).flowerField() }
            HStack(spacing: 6) {
                TextField("Model", text: field(\.model)).flowerField()
                if let names = services.models[service.id], !names.isEmpty {
                    Menu("Models") {
                        ForEach(names, id: \.self) { name in Button(name) { field(\.model).wrappedValue = name } }
                    }
                    .fixedSize()
                } else {
                    Button("Load models") { Task { await services.loadModels(for: service) } }.controlSize(.small)
                }
            }
            Toggle("Can look at pictures", isOn: Binding(get: { service.canSee }, set: { on in
                var changed = service
                changed.canSee = on
                services.update(changed)
            }))
        }
        .flowerCard()
        .onAppear { key = services.key(for: service.id) }
    }
}
