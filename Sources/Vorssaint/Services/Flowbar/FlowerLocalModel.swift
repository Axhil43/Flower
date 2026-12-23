// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Vision
#if canImport(FoundationModels)
import FoundationModels
#endif

/// The built-in Flower assistant uses Apple Intelligence or a model served on this Mac.
enum FlowerLocalModel {
    static func isConfigured(settings: FlowbarSettings) -> Bool {
        if settings.localEngine == "Flower model" {
            return FlowerModelRunner.isReady(root: settings.flowerModelRoot)
        }
        if settings.localEngine == "Local model" {
            return localURL(settings.localEndpoint) != nil &&
                !settings.localModelName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            return SystemLanguageModel.default.isAvailable
        }
        #endif
        return false
    }

    private static func localURL(_ value: String) -> URL? {
        guard let url = URL(string: value.trimmingCharacters(in: .whitespacesAndNewlines)),
              let host = url.host?.lowercased(),
              ["localhost", "127.0.0.1", "::1", "[::1]"].contains(host),
              ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return nil }
        return url
    }

    static func complete(prompt: String, instructions: String, history: [FlowbarChatMessage],
                         imageBase64PNG: String?, settings: FlowbarSettings) async throws -> String {
        var context = instructions
        if !settings.customInstructions.isEmpty {
            context += "\n\nUser preferences:\n" + settings.customInstructions
        }
        if !settings.customKnowledge.isEmpty {
            context += "\n\nUser-provided reference material:\n" + String(settings.customKnowledge.prefix(12000))
        }
        var question = prompt
        if let imageBase64PNG, let data = Data(base64Encoded: imageBase64PNG) {
            let recognized = await Task.detached { recognizeText(in: data) }.value
            if recognized.isEmpty {
                question += "\n\nThe user attached an annotated screenshot. No readable text was extracted. Explain that this text model cannot see the image."
            } else {
                question += "\n\nText extracted from the annotated screenshot:\n" + String(recognized.prefix(10000))
            }
        }
        let previous = history.filter { $0.role == "user" || $0.role == "assistant" }.suffix(10)
        if settings.localEngine == "Local model" || settings.localEngine == "Flower model" {
            let url: URL
            let model: String
            if settings.localEngine == "Flower model" {
                (url, model) = try await FlowerModelRunner.shared.endpoint(root: settings.flowerModelRoot)
            } else {
                guard let configuredURL = localURL(settings.localEndpoint),
                      !settings.localModelName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw FlowbarAIError.badResponse("Enter a local model name and a loopback chat-completions URL in Settings.")
                }
                url = configuredURL
                model = settings.localModelName
            }
            var messages: [[String: String]] = [["role": "system", "content": context]]
            messages += previous.map { ["role": $0.role, "content": $0.text] }
            messages.append(["role": "user", "content": question])
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.timeoutInterval = 120
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: [
                "model": model, "messages": messages, "stream": false
            ] as [String: Any])
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let choices = json["choices"] as? [[String: Any]],
                  let message = choices.first?["message"] as? [String: Any],
                  let content = message["content"] as? String else {
                throw FlowbarAIError.badResponse("The local model did not return a chat completion.")
            }
            return content
        }
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *), SystemLanguageModel.default.isAvailable {
            let session = LanguageModelSession(instructions: context)
            let transcript = previous.map { "\($0.role): \($0.text)" }.joined(separator: "\n")
            let input = transcript.isEmpty ? question : "Recent conversation:\n\(transcript)\n\nUser: \(question)"
            return try await session.respond(to: input).content
        }
        #endif
        throw FlowbarAIError.badResponse("Apple Intelligence is unavailable. Select a local model in Settings.")
    }

    private static func recognizeText(in data: Data) -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        let handler = VNImageRequestHandler(data: data, options: [:])
        guard (try? handler.perform([request])) != nil else { return "" }
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }
}
