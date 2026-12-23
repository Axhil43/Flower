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
        .flower: [],
        .group: [],
        .claude: [],
        .gpt: [],
        .gemini: []
    ]
    @Published var activeProvider: FlowbarAIProvider = .flower
    @Published var activeTutor: FlowbarTutorAgent = FlowbarTutorAgent.builtIn[0]
    @Published var isBusy = false
    @Published var statusLine: String?
    @Published var pendingAttachmentBase64PNG: String?
    @Published var pendingAttachmentPreview: NSImage?

    private let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 60
        cfg.timeoutIntervalForResource = 90
        return URLSession(configuration: cfg)
    }()

    private var historyURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Flower", isDirectory: true).appendingPathComponent("chat-history.json")
    }

    private init() {
        if let data = try? Data(contentsOf: historyURL),
           let saved = try? JSONDecoder().decode([String: [FlowbarChatMessage]].self, from: data) {
            for (key, messages) in saved {
                if let provider = FlowbarAIProvider(rawValue: key) {
                    messagesByProvider[provider] = messages
                }
            }
        }
    }

    private func saveHistory() {
        let saved = Dictionary(uniqueKeysWithValues: messagesByProvider.map { ($0.key.rawValue, Array($0.value.suffix(80))) })
        guard let data = try? JSONEncoder().encode(saved) else { return }
        do {
            try FileManager.default.createDirectory(at: historyURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: historyURL, options: .atomic)
        } catch {
            statusLine = "Chat history could not be saved."
        }
    }

    func messages(for provider: FlowbarAIProvider) -> [FlowbarChatMessage] {
        messagesByProvider[provider] ?? []
    }

    func clear(provider: FlowbarAIProvider) {
        messagesByProvider[provider] = []
        saveHistory()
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
        guard !trimmed.isEmpty else { return }

        let imageBase64 = pendingAttachmentBase64PNG
        let tutor = activeTutor
        let history = messages(for: provider)
        clearAttachment()

        let userMessage = FlowbarChatMessage(
            role: "user",
            senderName: "You",
            provider: provider,
            text: trimmed,
            attachmentBase64PNG: imageBase64,
            agentName: tutor.name
        )
        append(userMessage, to: provider)

        isBusy = true
        defer {
            isBusy = false
            statusLine = nil
        }

        let settings = FlowbarSettings.shared
        let systemPrompt = tutor.systemPrompt

        if provider == .flower {
            statusLine = "Flower is thinking..."
            do {
                let reply = try await FlowerLocalModel.complete(
                    prompt: trimmed, instructions: systemPrompt, history: history,
                    imageBase64PNG: imageBase64, settings: settings
                )
                append(FlowbarChatMessage(role: "assistant", senderName: "Flower Chatbot",
                                          provider: .flower, text: reply, agentName: tutor.name), to: .flower)
            } catch {
                append(FlowbarChatMessage(role: "system", senderName: "Flower Chatbot",
                                          provider: .flower, text: error.localizedDescription), to: .flower)
            }
            return
        }

        if provider == .group {
            let enabled: [FlowbarAIProvider] = [.claude, .gpt, .gemini].filter { settings.hasKey(for: $0) }
            if enabled.isEmpty {
                append(FlowbarChatMessage(
                    role: "system",
                    senderName: "R&D Coordinator",
                    provider: .group,
                    text: "No API keys configured yet. Open the **API** tab to add your Claude, GPT, or Gemini key — then all configured models will respond together here in parallel."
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
                                imageBase64PNG: imageBase64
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
                    imageBase64PNG: nil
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
                    text: "\(provider.displayName) API key is not set yet. Open the **API** tab to add it."
                ), to: provider)
                return
            }

            statusLine = "Asking \(provider.displayName)..."
            do {
                let reply = try await querySingle(
                    provider: provider,
                    prompt: trimmed,
                    systemPrompt: systemPrompt,
                    imageBase64PNG: imageBase64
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
        saveHistory()
    }

    private func querySingle(
        provider: FlowbarAIProvider,
        prompt: String,
        systemPrompt: String,
        imageBase64PNG: String?
    ) async throws -> String {
        switch provider {
        case .claude:
            return try await callClaude(prompt: prompt, systemPrompt: systemPrompt, imageBase64PNG: imageBase64PNG)
        case .gpt:
            return try await callOpenAI(prompt: prompt, systemPrompt: systemPrompt, imageBase64PNG: imageBase64PNG)
        case .gemini:
            return try await callGemini(prompt: prompt, systemPrompt: systemPrompt, imageBase64PNG: imageBase64PNG)
        case .flower, .group:
            throw FlowbarAIError.invalidProvider
        }
    }

    // MARK: - Anthropic Claude

    private func callClaude(prompt: String, systemPrompt: String, imageBase64PNG: String?) async throws -> String {
        let settings = FlowbarSettings.shared
        let key = settings.claudeAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw FlowbarAIError.missingAPIKey("Claude") }
        let url = URL(string: "https://api.anthropic.com/v1/messages")!
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        req.setValue(key, forHTTPHeaderField: "x-api-key")
        req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")

        var content: [[String: Any]] = []
        if let imageBase64PNG {
            content.append([
                "type": "image",
                "source": [
                    "type": "base64",
                    "media_type": "image/png",
                    "data": imageBase64PNG
                ]
            ])
        }
        content.append(["type": "text", "text": prompt])

        let body: [String: Any] = [
            "model": settings.claudeModel,
            "max_tokens": 1200,
            "system": systemPrompt,
            "messages": [["role": "user", "content": content]]
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, resp) = try await session.data(for: req)
        try ensureHTTP200(resp, data: data, provider: "Claude")
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let blocks = json["content"] as? [[String: Any]] else {
            throw FlowbarAIError.badResponse("Claude returned an unexpected payload.")
        }
        let text = blocks.compactMap { $0["text"] as? String }.joined(separator: "\n")
        return text.isEmpty ? "(Empty response)" : text
    }

    // MARK: - OpenAI GPT

    private func callOpenAI(prompt: String, systemPrompt: String, imageBase64PNG: String?) async throws -> String {
        let settings = FlowbarSettings.shared
        let key = settings.openAIAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw FlowbarAIError.missingAPIKey("OpenAI") }
        let url = URL(string: "https://api.openai.com/v1/chat/completions")!
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        req.setValue("Bearer \(key)", forHTTPHeaderField: "authorization")

        let userContent: Any
        if let imageBase64PNG {
            userContent = [
                ["type": "text", "text": prompt],
                ["type": "image_url", "image_url": ["url": "data:image/png;base64,\(imageBase64PNG)"]]
            ]
        } else {
            userContent = prompt
        }

        let body: [String: Any] = [
            "model": settings.openAIModel,
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": userContent]
            ]
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, resp) = try await session.data(for: req)
        try ensureHTTP200(resp, data: data, provider: "GPT")
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let text = message["content"] as? String else {
            throw FlowbarAIError.badResponse("OpenAI returned an unexpected payload.")
        }
        return text
    }

    // MARK: - Google Gemini

    private func callGemini(prompt: String, systemPrompt: String, imageBase64PNG: String?) async throws -> String {
        let settings = FlowbarSettings.shared
        let key = settings.geminiAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw FlowbarAIError.missingAPIKey("Gemini") }
        let encodedModel = settings.geminiModel.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? "gemini-2.5-flash"
        let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(encodedModel):generateContent?key=\(key)")!
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "content-type")

        var parts: [[String: Any]] = [["text": "\(systemPrompt)\n\n\(prompt)"]]
        if let imageBase64PNG {
            parts.append([
                "inline_data": [
                    "mime_type": "image/png",
                    "data": imageBase64PNG
                ]
            ])
        }

        let body: [String: Any] = [
            "contents": [["parts": parts]]
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, resp) = try await session.data(for: req)
        try ensureHTTP200(resp, data: data, provider: "Gemini")
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let candidates = json["candidates"] as? [[String: Any]],
              let content = candidates.first?["content"] as? [String: Any],
              let resParts = content["parts"] as? [[String: Any]] else {
            throw FlowbarAIError.badResponse("Gemini returned an unexpected payload.")
        }
        let text = resParts.compactMap { $0["text"] as? String }.joined(separator: "\n")
        return text.isEmpty ? "(Empty response)" : text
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
