// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import Foundation
import AppKit

/// Handles live API requests to Anthropic (Claude), OpenAI (GPT), and Google
/// (Gemini), including multimodal annotated-screenshot attachments and
/// parallel multi-model R&D group synthesis.
final class FlowbarAIService: ObservableObject {
    static let shared = FlowbarAIService()

    @Published var messagesByProvider: [FlowbarAIProvider: [FlowbarChatMessage]] = [
        .group: [],
        .claude: [],
        .gpt: [],
        .gemini: [],
        .grok: [],
        .groq: [],
        .local: [],
        .custom: []
    ]
    @Published var activeProvider: FlowbarAIProvider {
        didSet { UserDefaults.standard.set(activeProvider.rawValue, forKey: Self.providerKey) }
    }
    @Published var activeTutor: FlowbarTutorAgent = FlowbarTutorAgent.builtIn[0]
    @Published var isBusy = false
    @Published var statusLine: String?
    @Published private(set) var availableModels: [FlowbarAIProvider: [String]] = [:]
    @Published private(set) var modelListError: String?
    @Published var pendingAttachmentBase64PNG: String?
    @Published var pendingAttachmentPreview: NSImage?

    private let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 180
        cfg.timeoutIntervalForResource = 240
        return URLSession(configuration: cfg)
    }()

    /// Quick, and part of Google's free plan. Also the stand-in when another
    /// Gemini model is overloaded.
    static let quickGeminiModel = "gemini-3.5-flash-lite"

    private static let providerKey = "flowbar2.activeProvider"

    private init() {
        let saved = UserDefaults.standard.string(forKey: Self.providerKey).flatMap(FlowbarAIProvider.init(rawValue:))
        let settings = FlowbarSettings.shared
        activeProvider = saved
            ?? [FlowbarAIProvider.gemini, .groq, .local, .custom, .claude, .gpt, .grok].first { settings.hasKey(for: $0) }
            ?? .gemini
    }

    /// Runs a typed command, or sends the text to the chosen model. Empties
    /// the field either way.
    func submit(_ draft: inout String) {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isBusy else { return }
        draft = ""
        if let command = FlowbarCommand.parse(text) {
            FlowbarSideDockController.shared.run(command)
            return
        }
        let target = activeProvider
        running = Task { await send(prompt: text, to: target) }
    }

    func messages(for provider: FlowbarAIProvider) -> [FlowbarChatMessage] {
        messagesByProvider[provider] ?? []
    }

    func attachScreenshot(pngData: Data) {
        pendingAttachmentBase64PNG = pngData.base64EncodedString()
        pendingAttachmentPreview = NSImage(data: pngData)
    }

    func clearAttachment() {
        pendingAttachmentBase64PNG = nil
        pendingAttachmentPreview = nil
    }

    @MainActor
    func send(prompt: String, to provider: FlowbarAIProvider) async {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isBusy else { return }

        let image = pendingAttachmentBase64PNG
        let tutor = activeTutor
        let settings = FlowbarSettings.shared
        clearAttachment()

        // Taken before the new message is appended, so it is not sent twice.
        let past = messages(for: provider)
        append(FlowbarChatMessage(role: "user", senderName: "You", provider: provider, text: trimmed,
                                  attachmentBase64PNG: image, agentName: tutor.name), to: provider)

        // Boulder AI is left out of the group when it would only repeat another member.
        let asked = provider == .group
            ? FlowbarAIProvider.models.filter { settings.hasKey(for: $0) && settings.service(behind: $0) == $0 }
            : [provider].filter { settings.hasKey(for: $0) }
        guard !asked.isEmpty else {
            append(FlowbarChatMessage(
                role: "system", senderName: provider.displayName, provider: provider,
                text: provider == .group
                    ? "No AI is set up yet. Open Settings to connect one."
                    : "\(provider.displayName) is not set up yet. Open Settings to connect it."
            ), to: provider)
            return
        }

        isBusy = true
        runningProvider = provider
        statusLine = "Thinking…"
        let conversation = conversationID(for: provider)
        defer {
            isBusy = false
            runningProvider = nil
            statusLine = nil
            if chatIDs[provider] == conversation {
                FlowbarChatHistory.shared.save(id: conversation, provider: provider, messages: messages(for: provider))
                if !Task.isCancelled { announceAnswer(from: provider) }
            }
        }

        let taught = FlowbarTraining.shared.recent(for: tutor.name).flatMap {
            [Turn(role: "user", text: $0.question), Turn(role: "assistant", text: $0.answer)]
        }
        var answers: [(FlowbarAIProvider, String)] = []
        await withTaskGroup(of: (FlowbarAIProvider, String?).self) { group in
            for model in asked {
                let history = taught + Self.history(from: past, for: model)
                group.addTask {
                    let reply = await self.answer(from: model, in: provider, conversation: conversation,
                                                  prompt: trimmed, tutor: tutor, image: image, history: history)
                    return (model, reply)
                }
            }
            for await (model, reply) in group {
                if let reply { answers.append((model, reply)) }
            }
        }

        guard provider == .group, settings.groupDebateSynthesis, answers.count >= 2, !Task.isCancelled else { return }
        statusLine = "Comparing the answers…"
        let digest = answers.map { "### \($0.0.displayName)\n\($0.1)" }.joined(separator: "\n\n")
        let summary = """
        Question: \(trimmed)

        Answers from several AI models:
        \(digest)

        Say where they agree, where they disagree, and give the single strongest answer. Be brief.
        """
        guard let synthesis = try? await query(answers[0].0, prompt: summary,
                                               system: "You compare answers from several AI models fairly.",
                                               image: nil, history: []),
              chatIDs[provider] == conversation else { return }
        append(FlowbarChatMessage(role: "assistant", senderName: "Summary", provider: .group, text: synthesis), to: .group)
    }

    /// Lets the desktop character say that an answer is there, unless the user
    /// is looking at it or hearing it.
    private func announceAnswer(from provider: FlowbarAIProvider) {
        let dock = FlowbarSideDockController.shared
        let isWatching = (dock.isVisible && dock.selectedTab == .chat) || FlowbarMiniBot.shared.isPopupOpen
        guard !isWatching, BoulderTalk.shared.phase == .off, let last = messages(for: provider).last, last.role != "user" else { return }
        BoulderBuddy.shared.notify(last.role == "assistant" ? "\(provider.displayName) answered" : "That did not work", last.text,
                                   isGood: last.role == "assistant") {
            FlowbarAIService.shared.activeProvider = provider
            dock.show(tab: .chat)
        }
    }

    /// Asks one model and shows its answer in `feed` as it arrives.
    @MainActor
    private func answer(from model: FlowbarAIProvider, in feed: FlowbarAIProvider, conversation: UUID, prompt: String,
                        tutor: FlowbarTutorAgent, image: String?, history: [Turn]) async -> String? {
        let settings = FlowbarSettings.shared
        let id = UUID()
        let service = settings.service(behind: model)
        let powered = model == .local ? settings.boulderRoute : nil
        let show: TextHandler = { [weak self] text in
            // A new chat may have replaced this one in the meantime.
            guard let self, self.chatIDs[feed] == conversation else { return }
            if feed != .group { self.statusLine = nil }
            var list = self.messagesByProvider[feed] ?? []
            let (words, actions) = BoulderPlugins.shared.split(text)
            if let index = list.firstIndex(where: { $0.id == id }) {
                list[index].text = words
                if list[index].actions?.count ?? 0 != actions.count { list[index].actions = actions }
            } else {
                list.append(FlowbarChatMessage(id: id, role: "assistant", senderName: model.displayName,
                                               provider: model, text: words, agentName: tutor.name,
                                               actions: actions.isEmpty ? nil : actions, poweredBy: powered?.label))
            }
            self.messagesByProvider[feed] = list
        }
        var system = tutor.systemPrompt
        if let project = BoulderProjects.shared.project(of: conversation), !project.instructions.isEmpty {
            system += "\n\nThis chat belongs to the project “\(project.name)”. The user's instructions for it:\n" + project.instructions
        }
        if settings.fastAnswers { system += " Keep it short: a few sentences unless more is asked for." }
        // Too much for the small trained model, and several models would each offer the same.
        if feed != .group, powered != .trained, powered != .apple {
            // Not waited for, so a slow Shortcuts app cannot hold up an answer.
            Task { await BoulderPlugins.shared.loadShortcuts() }
            system += BoulderPlugins.shared.instructions
        }
        do {
            let reply: String
            do {
                reply = try await query(model, prompt: prompt, system: system, image: image, history: history,
                                        fast: settings.fastAnswers, search: settings.webSearch, onText: show)
            } catch FlowbarAIError.httpError(_, let code, _) where service == .gemini
                        && [429, 500, 503].contains(code) && settings.geminiModel != Self.quickGeminiModel {
                statusLine = "That Gemini model is busy or over its limit. Trying \(Self.quickGeminiModel)…"
                reply = try await query(model, prompt: prompt, system: system, image: image, history: history,
                                        fast: settings.fastAnswers, search: false,
                                        geminiModel: Self.quickGeminiModel, onText: show)
            }
            show(reply)
            return BoulderPlugins.shared.split(reply).text
        } catch {
            // Pressing Stop is not an error; what has arrived stays.
            guard !Task.isCancelled, chatIDs[feed] == conversation else { return nil }
            append(FlowbarChatMessage(role: "system", senderName: model.displayName, provider: model,
                                      text: error.localizedDescription), to: feed)
            return nil
        }
    }

    // MARK: - Conversations

    private var chatIDs: [FlowbarAIProvider: UUID] = [:]
    private var running: Task<Void, Never>?
    private var runningProvider: FlowbarAIProvider?

    private func conversationID(for provider: FlowbarAIProvider) -> UUID {
        if let id = chatIDs[provider] { return id }
        let id = UUID()
        chatIDs[provider] = id
        if let project = BoulderProjects.shared.currentID { BoulderProjects.shared.move(id, to: project) }
        return id
    }

    func stop() {
        running?.cancel()
    }

    /// Files what there is, for when a chat is left before its answer is done.
    private func keep(_ provider: FlowbarAIProvider) {
        guard let id = chatIDs[provider], runningProvider == provider else { return }
        FlowbarChatHistory.shared.save(id: id, provider: provider, messages: messages(for: provider))
    }

    /// Starts over with one model. The old conversation stays in the history.
    func clear(provider: FlowbarAIProvider) {
        if runningProvider == provider { stop() }
        keep(provider)
        chatIDs[provider] = nil
        messagesByProvider[provider] = []
    }

    func open(_ chat: FlowbarSavedChat) {
        BoulderProjects.shared.currentID = BoulderProjects.shared.project(of: chat.id)?.id
        if chatIDs[chat.provider] == chat.id {
            activeProvider = chat.provider
            return
        }
        if runningProvider == chat.provider { stop() }
        keep(chat.provider)
        chatIDs[chat.provider] = chat.id
        messagesByProvider[chat.provider] = chat.messages
        activeProvider = chat.provider
        if let name = chat.messages.last(where: { $0.agentName != nil })?.agentName,
           let agent = FlowbarSettings.shared.allTutors.first(where: { $0.name == name }) {
            activeTutor = agent
        }
    }

    /// Opens a new chat with an agent, on the AI chosen for it. What was open
    /// stays in the side chats.
    func begin(with agent: FlowbarTutorAgent) {
        activeTutor = agent
        activeProvider = FlowbarSettings.shared.provider(for: agent)
        if !messages(for: activeProvider).isEmpty { clear(provider: activeProvider) }
    }

    /// Opens a new chat with a built-in agent and asks something right away.
    func begin(_ agentName: String, asking question: String) {
        guard !isBusy, let agent = FlowbarTutorAgent.builtIn.first(where: { $0.name == agentName }) else { return }
        begin(with: agent)
        let target = activeProvider
        running = Task { await send(prompt: question, to: target) }
    }

    func delete(_ chat: FlowbarSavedChat) {
        if chatIDs[chat.provider] == chat.id {
            if runningProvider == chat.provider { stop() }
            chatIDs[chat.provider] = nil
            messagesByProvider[chat.provider] = []
        }
        FlowbarChatHistory.shared.remove(chat.id)
    }

    func isOpen(_ chat: FlowbarSavedChat) -> Bool {
        activeProvider == chat.provider && chatIDs[chat.provider] == chat.id
    }

    /// Forgets every chat, including the ones on screen.
    func deleteAllChats() {
        stop()
        chatIDs = [:]
        for provider in FlowbarAIProvider.allCases { messagesByProvider[provider] = [] }
        FlowbarChatHistory.shared.removeAll()
    }

    /// Loads the local model before it is needed, so its first answer does
    /// not wait for that.
    func warmUp() {
        let settings = FlowbarSettings.shared
        guard activeProvider == .local, !isBusy else { return }
        let route = settings.boulderRoute
        guard route == .trained || route == .ollama else { return }
        if route == .trained {
            Task { _ = try? await FlowerLocalAI.shared.trainedAddress() }
            return
        }
        guard let url = URL(string: "\(Self.localServer)/api/generate") else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = try? JSONSerialization.data(
            withJSONObject: ["model": settings.localModel, "keep_alive": "30m"]
        )
        session.dataTask(with: request).resume()
    }

    private func append(_ message: FlowbarChatMessage, to provider: FlowbarAIProvider) {
        var list = messagesByProvider[provider] ?? []
        list.append(message)
        messagesByProvider[provider] = list
    }

    /// Recent turns for one model: everything the user said and that model's
    /// own answers. Starts on a user turn, which some providers require.
    private static func history(from messages: [FlowbarChatMessage], for provider: FlowbarAIProvider) -> [Turn] {
        let turns: [Turn] = messages.compactMap { message in
            if message.role == "user" { return Turn(role: "user", text: message.text) }
            if message.role == "assistant", message.provider == provider {
                return Turn(role: "assistant", text: message.text)
            }
            return nil
        }
        return Array(turns.suffix(20).drop(while: { $0.role != "user" }))
    }

    private struct Turn {
        let role: String
        let text: String
    }

    // MARK: - Asking a model

    private typealias TextHandler = @MainActor (String) -> Void

    /// Ollama listens only on this Mac, so nothing sent here leaves it.
    private static let localServer = FlowerLocalAI.ollamaServer
    private static let grokServer = "https://api.x.ai/v1"
    private static let groqServer = "https://api.groq.com/openai/v1"

    /// Pictures of the screen are JPEG, marked-up ones PNG. Services check that the name fits.
    private static func kind(of image: String) -> String { image.hasPrefix("/9j/") ? "image/jpeg" : "image/png" }

    /// One question outside the chat feed, used by the screen tutor.
    func ask(
        _ provider: FlowbarAIProvider,
        prompt: String,
        system: String,
        imageBase64PNG: String?,
        fast: Bool? = nil,
        geminiModel: String? = nil
    ) async throws -> String {
        try await query(provider, prompt: prompt, system: system, image: imageBase64PNG, history: [],
                        fast: fast ?? FlowbarSettings.shared.fastAnswers, geminiModel: geminiModel)
    }

    /// The next reply in a conversation kept elsewhere, used by Boulder Code.
    /// The last turn is the user's.
    func converse(_ provider: FlowbarAIProvider, system: String, turns: [(role: String, text: String)]) async throws -> String {
        guard let last = turns.last else { return "" }
        let history = turns.dropLast().map { Turn(role: $0.role, text: $0.text) }
        do {
            return try await query(provider, prompt: last.text, system: system, image: nil, history: history)
        } catch FlowbarAIError.httpError(_, let code, _) where [429, 500, 503].contains(code) {
            // Free plans allow only so many questions a minute.
            try await Task.sleep(nanoseconds: 20_000_000_000)
            return try await query(provider, prompt: last.text, system: system, image: nil, history: history)
        }
    }

    /// Sends a question and returns the whole answer. `onText` gets everything
    /// received so far, several times a second.
    private func query(
        _ provider: FlowbarAIProvider,
        prompt: String,
        system: String,
        image: String?,
        history: [Turn],
        fast: Bool = false,
        search: Bool = false,
        geminiModel: String? = nil,
        service: BoulderServices.Service? = nil,
        onText: TextHandler? = nil
    ) async throws -> String {
        let settings = FlowbarSettings.shared
        if provider == .local {
            switch settings.boulderRoute {
            case .online:
                // One after another, so a limit or an outage does not stop the answer.
                var trouble: Error = FlowbarAIError.badResponse("None of the connected AIs can look at pictures. Gemini can, and its key is free.")
                for link in BoulderChain.links(seeing: image != nil, searching: search) {
                    let persona = "You are Boulder AI, the assistant in the Mac app Boulder. You run on \(link.name); say so if asked.\n\n"
                    do {
                        return try await query(link.provider, prompt: prompt, system: persona + system, image: image, history: history,
                                               fast: fast, search: search && link.provider.canSearchWeb, geminiModel: geminiModel,
                                               service: link.service, onText: onText)
                    } catch where BoulderChain.isWorthAnotherTry(error) && !Task.isCancelled {
                        trouble = error
                        BoulderChain.rest(link, seconds: 60)
                    }
                }
                throw trouble
            case .apple:
                var words = ""
                if let image {
                    let read = await FlowerLocalAI.words(in: image)
                    words = "\n\nText in the attached picture:\n" + read
                }
                let past = history.suffix(6).map { "\($0.role == "user" ? "User" : "You"): \($0.text)" }
                return try await BoulderAppleModel.answer(
                    prompt: (past + ["User: " + prompt + words]).joined(separator: "\n\n"), system: system
                )
            case .missing:
                throw FlowbarAIError.badResponse("Boulder AI needs one connected AI. Gemini, Groq and OpenRouter have free keys: open Settings.")
            case .trained, .ollama:
                break
            }
        }
        let further = provider == .extra ? service ?? BoulderServices.shared.usable.first : nil
        let auth = try headers(for: provider, service: further)
        var messages: [[String: Any]] = history.map { ["role": $0.role, "content": $0.text] }

        switch provider {
        case .claude:
            var content: [[String: Any]] = []
            if let image {
                content.append([
                    "type": "image",
                    "source": ["type": "base64", "media_type": Self.kind(of: image), "data": image]
                ])
            }
            content.append(["type": "text", "text": prompt])
            messages.append(["role": "user", "content": content])
            var body: [String: Any] = ["model": settings.claudeModel, "max_tokens": 8192, "system": system,
                                       "messages": messages, "stream": true]
            if search {
                body["tools"] = [["type": "web_search_20250305", "name": "web_search", "max_uses": 3] as [String: Any]]
            }
            return try await stream("https://api.anthropic.com/v1/messages", headers: auth, body: body,
                                    provider: "Claude", onText: onText) { event in
                (event["delta"] as? [String: Any])?["text"] as? String
            }

        case .gpt:
            var content: [[String: Any]] = [["type": "input_text", "text": prompt]]
            if let image {
                content.append(["type": "input_image", "image_url": "data:\(Self.kind(of: image));base64,\(image)"])
            }
            messages.append(["role": "user", "content": content])
            var body: [String: Any] = ["model": settings.openAIModel, "instructions": system, "input": messages,
                                       "store": false, "stream": true]
            if search { body["tools"] = [["type": "web_search"]] }
            return try await stream("https://api.openai.com/v1/responses", headers: auth, body: body,
                                    optional: fast ? ["reasoning": ["effort": "low"]] : [:],
                                    provider: "GPT", onText: onText) { event in
                event["type"] as? String == "response.output_text.delta" ? event["delta"] as? String : nil
            }

        case .gemini:
            var contents: [[String: Any]] = history.map {
                ["role": $0.role == "assistant" ? "model" : "user", "parts": [["text": $0.text]]]
            }
            var parts: [[String: Any]] = [["text": prompt]]
            if let image {
                parts.append(["inline_data": ["mime_type": Self.kind(of: image), "data": image]])
            }
            contents.append(["role": "user", "parts": parts])
            var body: [String: Any] = ["systemInstruction": ["parts": [["text": system]]], "contents": contents]
            if search { body["tools"] = [["google_search": [String: Any]()]] }
            let model = (geminiModel ?? settings.geminiModel)
                .addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? ""
            var links: [String] = []
            let answer = try await stream(
                "https://generativelanguage.googleapis.com/v1beta/models/\(model):streamGenerateContent?alt=sse",
                headers: auth, body: body,
                optional: fast ? ["generationConfig": ["thinkingConfig": ["thinkingLevel": "low"]]] : [:],
                provider: "Gemini", onText: onText
            ) { event in
                guard let candidate = (event["candidates"] as? [[String: Any]])?.first else { return nil }
                let grounding = candidate["groundingMetadata"] as? [String: Any]
                for chunk in grounding?["groundingChunks"] as? [[String: Any]] ?? [] {
                    guard let web = chunk["web"] as? [String: Any], let uri = web["uri"] as? String else { continue }
                    let link = "[\(web["title"] as? String ?? "Source")](\(uri))"
                    if !links.contains(link) { links.append(link) }
                }
                let replyParts = (candidate["content"] as? [String: Any])?["parts"] as? [[String: Any]] ?? []
                return replyParts.filter { $0["thought"] as? Bool != true }
                    .compactMap { $0["text"] as? String }.joined()
            }
            return links.isEmpty ? answer : answer + "\n\nSources: " + links.prefix(5).joined(separator: " · ")

        case .local where settings.boulderRoute == .trained:
            let address = try await FlowerLocalAI.shared.trainedAddress()
            var question = prompt
            if let image {
                let words = await FlowerLocalAI.words(in: image)
                question += words.isEmpty ? "\n\n(A picture was attached, but it has no readable text.)"
                    : "\n\nText in the attached picture:\n" + words
            }
            let first: [String: Any] = ["role": "system", "content": system]
            let turn: [String: Any] = ["role": "user", "content": question]
            return try await stream(
                address + "/chat/completions", headers: [:],
                body: ["model": "default_model", "stream": true, "messages": [first] + messages + [turn]],
                provider: "Boulder AI", onText: onText, piece: Self.chatPiece
            )

        case .local:
            var turn: [String: Any] = ["role": "user", "content": prompt]
            if let image { turn["images"] = [image] }
            let first: [String: Any] = ["role": "system", "content": system]
            return try await stream(
                "\(Self.localServer)/api/chat", headers: auth,
                body: ["model": settings.localModel, "stream": true, "keep_alive": "30m",
                       "messages": [first] + messages + [turn]],
                provider: "Boulder AI", onText: onText
            ) { event in
                (event["message"] as? [String: Any])?["content"] as? String
            }

        case .grok, .groq, .custom, .extra:
            let address: String
            if provider == .grok {
                address = Self.grokServer
            } else if provider == .groq {
                address = Self.groqServer
            } else if let further {
                address = further.address
            } else if let base = FlowbarServerClient.url(from: settings.customURL) {
                address = base.absoluteString
            } else {
                throw FlowbarAIError.badResponse("The address of My AI has to start with https://.")
            }
            var content: Any = prompt
            if let image {
                content = [
                    ["type": "text", "text": prompt],
                    ["type": "image_url", "image_url": ["url": "data:\(Self.kind(of: image));base64,\(image)"]]
                ] as [[String: Any]]
            }
            let first: [String: Any] = ["role": "system", "content": system]
            let turn: [String: Any] = ["role": "user", "content": content]
            let model = provider == .grok ? settings.grokModel : (provider == .groq ? settings.groqModel : further?.model ?? settings.customModel)
            return try await stream(
                address + "/chat/completions", headers: auth,
                body: ["model": model, "stream": true,
                       "messages": [first] + messages + [turn]],
                optional: fast && provider == .groq ? ["reasoning_effort": "low"] : [:],
                provider: further?.name ?? provider.displayName, onText: onText, piece: Self.chatPiece
            )

        case .group:
            throw FlowbarAIError.invalidProvider
        }
    }

    /// The new text in an event of an OpenAI-compatible service.
    private static func chatPiece(_ event: [String: Any]) -> String? {
        let choice = (event["choices"] as? [[String: Any]])?.first
        let part = (choice?["delta"] ?? choice?["message"]) as? [String: Any]
        return part?["content"] as? String
    }

    /// Posts a request and puts the answer together from its events. `optional`
    /// holds settings that not every model knows; a model that refuses them is
    /// asked again without.
    private func stream(
        _ address: String,
        headers: [String: String],
        body: [String: Any],
        optional: [String: Any] = [:],
        provider: String,
        onText: TextHandler?,
        piece: ([String: Any]) -> String?
    ) async throws -> String {
        guard let url = URL(string: address) else {
            throw FlowbarAIError.badResponse("The \(provider) model name is not valid.")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }

        let full = body.merging(optional) { current, _ in current }
        request.httpBody = try JSONSerialization.data(withJSONObject: full)
        var (bytes, response) = try await session.bytes(for: request)
        if !optional.isEmpty, (response as? HTTPURLResponse)?.statusCode == 400 {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            (bytes, response) = try await session.bytes(for: request)
        }
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            var detail = ""
            for try await line in bytes.lines {
                detail += line
                if detail.count > 4000 { break }
            }
            throw FlowbarAIError.httpError(provider: provider, code: http.statusCode, detail: Self.reason(in: detail))
        }

        var text = ""
        var shown = Date.distantPast
        for try await line in bytes.lines {
            // Server-sent events start with "data:"; Ollama sends bare JSON.
            let payload = line.hasPrefix("data:") ? String(line.dropFirst(5)) : line
            guard let event = try? JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [String: Any] else { continue }
            let type = event["type"] as? String
            if type == "error" || type == "response.failed" || (event["error"].map { !($0 is NSNull) } ?? false) {
                throw FlowbarAIError.badResponse("\(provider): \(Self.reason(in: payload))")
            }
            guard let part = piece(event), !part.isEmpty else { continue }
            text += part
            if let onText, Date().timeIntervalSince(shown) > 0.05 {
                shown = Date()
                await onText(text)
            }
        }
        try Task.checkCancellation()
        return text.isEmpty ? "(Empty response)" : text
    }

    /// The readable part of an error reply.
    private static func reason(in body: String) -> String {
        let object = try? JSONSerialization.jsonObject(with: Data(body.utf8))
        let top = (object as? [String: Any]) ?? (object as? [[String: Any]])?.first
        let message = (top?["error"] as? [String: Any])?["message"] as? String ?? top?["error"] as? String
        return String((message ?? body).prefix(300))
    }

    private func headers(for provider: FlowbarAIProvider, service: BoulderServices.Service? = nil) throws -> [String: String] {
        let settings = FlowbarSettings.shared
        let raw: String
        switch provider {
        case .claude: raw = settings.claudeAPIKey
        case .gpt: raw = settings.openAIAPIKey
        case .gemini: raw = settings.geminiAPIKey
        case .grok: raw = settings.grokAPIKey
        case .groq: raw = settings.groqAPIKey
        case .local: return [:]
        case .custom:
            // Some self-hosted models need no key.
            let key = settings.customAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
            return key.isEmpty ? [:] : ["authorization": "Bearer \(key)"]
        case .extra:
            guard let service else { throw FlowbarAIError.missingAPIKey("further AI") }
            let key = BoulderServices.shared.key(for: service.id)
            return key.isEmpty ? [:] : ["authorization": "Bearer \(key)"]
        case .group: throw FlowbarAIError.invalidProvider
        }
        let key = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw FlowbarAIError.missingAPIKey(provider.displayName) }
        switch provider {
        case .claude: return ["x-api-key": key, "anthropic-version": "2023-06-01"]
        case .gpt, .grok, .groq: return ["authorization": "Bearer \(key)"]
        // A header keeps the key out of URLs and logs.
        default: return ["x-goog-api-key": key]
        }
    }

    private func json(for request: URLRequest, provider: String) async throws -> [String: Any] {
        let (data, response) = try await session.data(for: request)
        try ensureHTTP200(response, data: data, provider: provider)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw FlowbarAIError.badResponse("\(provider) returned an unexpected reply.")
        }
        return object
    }

    // MARK: - Model lists

    /// Asks the provider which models this key can use, so the picker never
    /// goes stale.
    @MainActor
    func loadModels(for provider: FlowbarAIProvider) async {
        modelListError = nil
        let address: String
        switch provider {
        case .claude: address = "https://api.anthropic.com/v1/models?limit=100"
        case .gpt: address = "https://api.openai.com/v1/models"
        case .gemini: address = "https://generativelanguage.googleapis.com/v1beta/models?pageSize=200"
        case .grok: address = "\(Self.grokServer)/models"
        case .groq: address = "\(Self.groqServer)/models"
        case .local: address = "\(Self.localServer)/api/tags"
        case .custom:
            guard let base = FlowbarServerClient.url(from: FlowbarSettings.shared.customURL) else {
                modelListError = "The address of My AI has to start with https://."
                return
            }
            address = base.appendingPathComponent("models").absoluteString
        case .group, .extra: return
        }
        do {
            guard let url = URL(string: address) else { return }
            var request = URLRequest(url: url)
            for (name, value) in try headers(for: provider) { request.setValue(value, forHTTPHeaderField: name) }
            let object = try await json(for: request, provider: provider.displayName)
            let rows = (object["data"] ?? object["models"]) as? [[String: Any]] ?? []
            let names: [String]
            switch provider {
            case .gemini:
                names = rows.compactMap { row in
                    let methods = row["supportedGenerationMethods"] as? [String] ?? []
                    guard methods.contains("generateContent") else { return nil }
                    return (row["name"] as? String)?.replacingOccurrences(of: "models/", with: "")
                }
            case .gpt:
                let other = ["audio", "image", "realtime", "transcribe", "tts", "embedding", "moderation", "search"]
                names = rows.compactMap { $0["id"] as? String }.filter { id in
                    (id.hasPrefix("gpt-") || id.hasPrefix("o") || id.hasPrefix("chat"))
                        && !id.hasPrefix("omni") && !other.contains { id.contains($0) }
                }
            case .local:
                names = rows.compactMap { $0["name"] as? String }
            default:
                names = rows.compactMap { $0["id"] as? String }
            }
            availableModels[provider] = names.sorted(by: >)
        } catch {
            modelListError = error.localizedDescription
        }
    }

    private func ensureHTTP200(_ response: URLResponse, data: Data, provider: String) throws {
        guard let http = response as? HTTPURLResponse else { return }
        guard (200...299).contains(http.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? ""
            let preview = String(body.prefix(240))
            throw FlowbarAIError.httpError(provider: provider, code: http.statusCode, detail: preview)
        }
    }
}

enum FlowbarAIError: LocalizedError {
    case missingAPIKey(String)
    case httpError(provider: String, code: Int, detail: String)
    case badResponse(String)
    case invalidProvider
    case cancelled

    var errorDescription: String? {
        switch self {
        case .missingAPIKey(let name): return "Missing \(name) API key."
        case .httpError(let provider, let code, let detail):
            switch code {
            case 401, 403: return "\(provider) did not accept the API key. Check it in Settings. (\(detail))"
            case 404: return "\(provider) does not have that model. Press Load models in Settings and pick another."
            case 429: return "\(provider) says you reached its limit. Wait a minute, or pick another model. (\(detail))"
            case 500, 502, 503, 529: return "\(provider) is overloaded right now. Try again shortly, or pick another model."
            default: return "\(provider) answered with error \(code): \(detail)"
            }
        case .badResponse(let msg): return msg
        case .invalidProvider: return "Invalid model provider."
        case .cancelled: return "Request cancelled."
        }
    }
}
