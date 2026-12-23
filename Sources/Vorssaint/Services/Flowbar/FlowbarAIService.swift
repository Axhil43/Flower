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

    private static let providerKey = "flowbar2.activeProvider"

    private init() {
        let saved = UserDefaults.standard.string(forKey: Self.providerKey).flatMap(FlowbarAIProvider.init(rawValue:))
        let settings = FlowbarSettings.shared
        activeProvider = saved
            ?? [FlowbarAIProvider.local, .custom, .claude, .gpt, .gemini].first { settings.hasKey(for: $0) }
            ?? .local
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
        Task { await send(prompt: text, to: target) }
    }

    func messages(for provider: FlowbarAIProvider) -> [FlowbarChatMessage] {
        messagesByProvider[provider] ?? []
    }

    func clear(provider: FlowbarAIProvider) {
        messagesByProvider[provider] = []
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

        let imageBase64 = pendingAttachmentBase64PNG
        let tutor = activeTutor
        clearAttachment()

        let userMessage = FlowbarChatMessage(
            role: "user",
            senderName: "You",
            provider: provider,
            text: trimmed,
            attachmentBase64PNG: imageBase64,
            agentName: tutor.name
        )
        // Taken before the new message is appended, so it is not sent twice.
        let past = messages(for: provider)
        append(userMessage, to: provider)

        isBusy = true
        defer {
            isBusy = false
            statusLine = nil
        }

        let settings = FlowbarSettings.shared
        let systemPrompt = tutor.systemPrompt

        if provider == .group {
            let enabled: [FlowbarAIProvider] = [.claude, .gpt, .gemini, .local, .custom].filter { settings.hasKey(for: $0) }
            if enabled.isEmpty {
                append(FlowbarChatMessage(
                    role: "system",
                    senderName: "R&D Coordinator",
                    provider: .group,
                    text: "No AI is set up yet. Add one or more in Settings and they will all answer here together."
                ), to: .group)
                return
            }

            statusLine = "Querying \(enabled.map(\.shortName).joined(separator: ", ")) in parallel..."
            var roundOneResults: [(FlowbarAIProvider, String)] = []

            await withTaskGroup(of: (FlowbarAIProvider, Result<String, Error>).self) { group in
                for model in enabled {
                    group.addTask { [weak self] in
                        guard let self else { return (model, .failure(FlowbarAIError.cancelled)) }
                        do {
                            let reply = try await self.querySingle(
                                provider: model,
                                prompt: trimmed,
                                systemPrompt: systemPrompt,
                                imageBase64PNG: imageBase64,
                                history: Self.history(from: past, for: model)
                            )
                            return (model, .success(reply))
                        } catch {
                            return (model, .failure(error))
                        }
                    }
                }

                for await (model, result) in group {
                    switch result {
                    case .success(let reply):
                        roundOneResults.append((model, reply))
                        append(FlowbarChatMessage(
                            role: "assistant",
                            senderName: model.displayName,
                            provider: model,
                            text: reply,
                            agentName: tutor.name
                        ), to: .group)
                    case .failure(let error):
                        append(FlowbarChatMessage(
                            role: "system",
                            senderName: model.displayName,
                            provider: model,
                            text: "Error: \(error.localizedDescription)"
                        ), to: .group)
                    }
                }
            }

            if settings.groupDebateSynthesis && roundOneResults.count >= 2,
               let synthesizer = roundOneResults.first?.0 {
                statusLine = "Synthesizing group consensus via \(synthesizer.shortName)..."
                let digest = roundOneResults.map { "### \($0.0.displayName)\n\($0.1)" }.joined(separator: "\n\n")
                let synthesisPrompt = """
                User question: \(trimmed)

                Here are the independent responses from the R&D group:
                \(digest)

                Write a concise **Group Consensus & Best Next Action** section that highlights where the models agree, where they disagree, and the single strongest answer.
                """
                if let synthesis = try? await querySingle(
                    provider: synthesizer,
                    prompt: synthesisPrompt,
                    systemPrompt: "You are the neutral R&D Group Moderator synthesizing multiple AI models into one clear takeaway.",
                    imageBase64PNG: nil,
                    history: []
                ) {
                    append(FlowbarChatMessage(
                        role: "assistant",
                        senderName: "R&D Synthesis",
                        provider: .group,
                        text: synthesis,
                        agentName: "Moderator"
                    ), to: .group)
                }
            }
        } else {
            guard settings.hasKey(for: provider) else {
                append(FlowbarChatMessage(
                    role: "system",
                    senderName: provider.displayName,
                    provider: provider,
                    text: "\(provider.displayName) is not set up yet. Open Settings to connect it."
                ), to: provider)
                return
            }

            statusLine = "Asking \(provider.displayName)..."
            do {
                let reply = try await querySingle(
                    provider: provider,
                    prompt: trimmed,
                    systemPrompt: systemPrompt,
                    imageBase64PNG: imageBase64,
                    history: Self.history(from: past, for: provider)
                )
                append(FlowbarChatMessage(
                    role: "assistant",
                    senderName: provider.displayName,
                    provider: provider,
                    text: reply,
                    agentName: tutor.name
                ), to: provider)
            } catch {
                append(FlowbarChatMessage(
                    role: "system",
                    senderName: provider.displayName,
                    provider: provider,
                    text: "Error: \(error.localizedDescription)"
                ), to: provider)
            }
        }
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

    private func querySingle(
        provider: FlowbarAIProvider,
        prompt: String,
        systemPrompt: String,
        imageBase64PNG: String?,
        history: [Turn]
    ) async throws -> String {
        let settings = FlowbarSettings.shared
        var messages: [[String: Any]] = history.map { ["role": $0.role, "content": $0.text] }

        switch provider {
        case .claude:
            var content: [[String: Any]] = []
            if let imageBase64PNG {
                content.append([
                    "type": "image",
                    "source": ["type": "base64", "media_type": "image/png", "data": imageBase64PNG]
                ])
            }
            content.append(["type": "text", "text": prompt])
            messages.append(["role": "user", "content": content])
            let json = try await postJSON(
                "https://api.anthropic.com/v1/messages",
                headers: try headers(for: provider),
                body: ["model": settings.claudeModel, "max_tokens": 4096, "system": systemPrompt, "messages": messages],
                provider: "Claude"
            )
            guard let blocks = json["content"] as? [[String: Any]] else {
                throw FlowbarAIError.badResponse("Claude returned an unexpected reply.")
            }
            return joined(blocks.compactMap { $0["text"] as? String })

        case .gpt:
            var content: [[String: Any]] = [["type": "input_text", "text": prompt]]
            if let imageBase64PNG {
                content.append(["type": "input_image", "image_url": "data:image/png;base64,\(imageBase64PNG)"])
            }
            messages.append(["role": "user", "content": content])
            let json = try await postJSON(
                "https://api.openai.com/v1/responses",
                headers: try headers(for: provider),
                body: ["model": settings.openAIModel, "instructions": systemPrompt, "input": messages, "store": false],
                provider: "GPT"
            )
            guard let output = json["output"] as? [[String: Any]] else {
                throw FlowbarAIError.badResponse("OpenAI returned an unexpected reply.")
            }
            let parts = output.flatMap { $0["content"] as? [[String: Any]] ?? [] }
            return joined(parts.compactMap { $0["text"] as? String })

        case .gemini:
            var contents: [[String: Any]] = history.map {
                ["role": $0.role == "assistant" ? "model" : "user", "parts": [["text": $0.text]]]
            }
            var parts: [[String: Any]] = [["text": prompt]]
            if let imageBase64PNG {
                parts.append(["inline_data": ["mime_type": "image/png", "data": imageBase64PNG]])
            }
            contents.append(["role": "user", "parts": parts])
            let model = settings.geminiModel.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? ""
            let json = try await postJSON(
                "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent",
                headers: try headers(for: provider),
                body: ["systemInstruction": ["parts": [["text": systemPrompt]]], "contents": contents],
                provider: "Gemini"
            )
            guard let candidates = json["candidates"] as? [[String: Any]],
                  let content = candidates.first?["content"] as? [String: Any],
                  let replyParts = content["parts"] as? [[String: Any]] else {
                throw FlowbarAIError.badResponse("Gemini returned an unexpected reply.")
            }
            return joined(replyParts.compactMap { $0["text"] as? String })

        case .local:
            var turns: [[String: Any]] = [["role": "system", "content": systemPrompt]]
            turns.append(contentsOf: Self.taughtTurns())
            turns.append(contentsOf: messages)
            var turn: [String: Any] = ["role": "user", "content": prompt]
            if let imageBase64PNG { turn["images"] = [imageBase64PNG] }
            turns.append(turn)
            let json = try await postJSON(
                "\(Self.localServer)/api/chat",
                headers: [:],
                body: ["model": settings.localModel, "messages": turns, "stream": false],
                provider: "Flower AI"
            )
            guard let message = json["message"] as? [String: Any],
                  let text = message["content"] as? String else {
                throw FlowbarAIError.badResponse("Flower AI returned an unexpected reply.")
            }
            return joined([text])

        case .custom:
            guard let base = FlowbarServerClient.url(from: settings.customURL) else {
                throw FlowbarAIError.badResponse("The address of My AI has to start with https://.")
            }
            var turns: [[String: Any]] = [["role": "system", "content": systemPrompt]]
            turns.append(contentsOf: Self.taughtTurns())
            turns.append(contentsOf: messages)
            if let imageBase64PNG {
                let parts: [[String: Any]] = [
                    ["type": "text", "text": prompt],
                    ["type": "image_url", "image_url": ["url": "data:image/png;base64,\(imageBase64PNG)"]]
                ]
                turns.append(["role": "user", "content": parts])
            } else {
                turns.append(["role": "user", "content": prompt])
            }
            let json = try await postJSON(
                base.appendingPathComponent("chat/completions").absoluteString,
                headers: try headers(for: provider),
                body: ["model": settings.customModel, "messages": turns],
                provider: "My AI"
            )
            guard let choices = json["choices"] as? [[String: Any]],
                  let message = choices.first?["message"] as? [String: Any],
                  let text = message["content"] as? String else {
                throw FlowbarAIError.badResponse("My AI returned an unexpected reply.")
            }
            return joined([text])

        case .group:
            throw FlowbarAIError.invalidProvider
        }
    }

    /// What the user has taught, shown to their own models as earlier turns.
    private static func taughtTurns() -> [[String: Any]] {
        FlowbarTraining.shared.recent.flatMap { example -> [[String: Any]] in
            [["role": "user", "content": example.question], ["role": "assistant", "content": example.answer]]
        }
    }

    /// Ollama listens only on this Mac, so nothing sent here leaves it.
    private static let localServer = "http://127.0.0.1:11434"

    /// One question outside the chat feed, used by the screen tutor.
    func ask(
        _ provider: FlowbarAIProvider,
        prompt: String,
        system: String,
        imageBase64PNG: String?
    ) async throws -> String {
        try await querySingle(
            provider: provider,
            prompt: prompt,
            systemPrompt: system,
            imageBase64PNG: imageBase64PNG,
            history: []
        )
    }

    private func joined(_ texts: [String]) -> String {
        let text = texts.joined(separator: "\n")
        return text.isEmpty ? "(Empty response)" : text
    }

    private func headers(for provider: FlowbarAIProvider) throws -> [String: String] {
        let settings = FlowbarSettings.shared
        let raw: String
        switch provider {
        case .claude: raw = settings.claudeAPIKey
        case .gpt: raw = settings.openAIAPIKey
        case .gemini: raw = settings.geminiAPIKey
        case .local: return [:]
        case .custom:
            // Some self-hosted models need no key.
            let key = settings.customAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
            return key.isEmpty ? [:] : ["authorization": "Bearer \(key)"]
        case .group: throw FlowbarAIError.invalidProvider
        }
        let key = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw FlowbarAIError.missingAPIKey(provider.displayName) }
        switch provider {
        case .claude: return ["x-api-key": key, "anthropic-version": "2023-06-01"]
        case .gpt: return ["authorization": "Bearer \(key)"]
        // A header keeps the key out of URLs and logs.
        default: return ["x-goog-api-key": key]
        }
    }

    private func postJSON(
        _ address: String,
        headers: [String: String],
        body: [String: Any],
        provider: String
    ) async throws -> [String: Any] {
        guard let url = URL(string: address) else {
            throw FlowbarAIError.badResponse("The \(provider) model name is not valid.")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try await json(for: request, provider: provider)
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
        case .local: address = "\(Self.localServer)/api/tags"
        case .custom:
            guard let base = FlowbarServerClient.url(from: FlowbarSettings.shared.customURL) else {
                modelListError = "The address of My AI has to start with https://."
                return
            }
            address = base.appendingPathComponent("models").absoluteString
        case .group: return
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
        case .httpError(let provider, let code, let detail): return "\(provider) HTTP \(code): \(detail)"
        case .badResponse(let msg): return msg
        case .invalidProvider: return "Invalid model provider."
        case .cancelled: return "Request cancelled."
        }
    }
}
