// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Where Boulder AI gets its answers right now.
enum BoulderRoute: Equatable {
    case trained
    case ollama
    /// One of the AIs the user connected. Needs no storage.
    case online(FlowbarAIProvider)
    /// The model that is part of macOS. Needs no storage and no key.
    case apple
    case missing

    var label: String {
        switch self {
        case .trained: return "your trained model"
        case .ollama: return "Ollama"
        case .online(let provider): return provider.displayName
        case .apple: return "Apple Intelligence"
        case .missing: return "nothing yet"
        }
    }
}

extension FlowbarSettings {
    /// Falls back by itself, so Boulder AI answers as soon as any AI is there.
    var boulderRoute: BoulderRoute {
        if localEnabled, localEngine == .ollama { return .ollama }
        if localEnabled, localEngine == .trained, FlowerLocalAI.shared.isReady { return .trained }
        // The ones with a free plan come first.
        if let provider = [FlowbarAIProvider.gemini, .groq, .claude, .gpt, .grok, .custom].first(where: { hasKey(for: $0) }) {
            return .online(provider)
        }
        return BoulderAppleModel.isAvailable ? .apple : .missing
    }

    /// The service that really gets the question.
    func service(behind provider: FlowbarAIProvider) -> FlowbarAIProvider {
        if provider == .local, case .online(let real) = boulderRoute { return real }
        return provider
    }

    /// The AI an agent uses: the one picked for it, or Boulder AI.
    func provider(for agent: FlowbarTutorAgent) -> FlowbarAIProvider {
        let picked = agentModels[agent.id.uuidString].flatMap(FlowbarAIProvider.init(rawValue:)) ?? agent.defaultProvider
        return hasKey(for: picked) ? picked : .local
    }
}

enum BoulderAppleModel {
    static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) { return SystemLanguageModel.default.isAvailable }
        #endif
        return false
    }

    static func answer(prompt: String, system: String) async throws -> String {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *), SystemLanguageModel.default.isAvailable {
            let session = LanguageModelSession(instructions: system)
            // It reads only a few pages at a time.
            return try await session.respond(to: String(prompt.suffix(8000))).content
        }
        #endif
        throw FlowbarAIError.badResponse("Apple Intelligence is not available on this Mac.")
    }
}
