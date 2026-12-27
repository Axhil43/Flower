// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import Foundation

/// Any number of further AIs, each with an address that works like OpenAI's.
final class BoulderServices: ObservableObject {
    static let shared = BoulderServices()

    struct Service: Identifiable, Codable, Equatable {
        var id = UUID()
        var name: String
        var address: String
        var model: String
        var canSee = false
    }

    struct Preset: Identifiable {
        let name: String
        let address: String
        let model: String
        let canSee: Bool
        /// What it costs, in a few words.
        let price: String
        let keyPage: String
        var id: String { name }
    }

    static let presets = [
        Preset(name: "OpenRouter", address: "https://openrouter.ai/api/v1", model: "openrouter/free", canSee: true,
               price: "free, about 50 questions a day", keyPage: "https://openrouter.ai/settings/keys"),
        Preset(name: "NVIDIA", address: "https://integrate.api.nvidia.com/v1", model: "", canSee: false,
               price: "free for trying things out", keyPage: "https://build.nvidia.com"),
        Preset(name: "Cohere", address: "https://api.cohere.ai/compatibility/v1", model: "", canSee: false,
               price: "free trial key, 1,000 questions a month", keyPage: "https://dashboard.cohere.com/api-keys"),
        Preset(name: "Mistral", address: "https://api.mistral.ai/v1", model: "", canSee: false,
               price: "check its page for prices", keyPage: "https://console.mistral.ai/api-keys"),
        Preset(name: "Cerebras", address: "https://api.cerebras.ai/v1", model: "", canSee: false,
               price: "very fast, short trial", keyPage: "https://cloud.cerebras.ai"),
        Preset(name: "Another service", address: "", model: "", canSee: false, price: "any OpenAI-compatible address", keyPage: "")
    ]

    @Published private(set) var all: [Service] = []
    /// The one picked in the chat's menu. Nil means the first that works.
    @Published var chosenID: UUID?
    @Published private(set) var models: [UUID: [String]] = [:]
    @Published private(set) var problem: String?

    private static let listKey = "boulder.services"

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.listKey), let saved = try? JSONDecoder().decode([Service].self, from: data) {
            all = saved
        }
    }

    /// Ready to be asked, the chosen one first.
    var usable: [Service] {
        let ready = all.filter { !$0.model.isEmpty && FlowbarServerClient.url(from: $0.address) != nil }
        return ready.filter { $0.id == chosenID } + ready.filter { $0.id != chosenID }
    }

    func add(_ preset: Preset) {
        all.append(Service(name: preset.name, address: preset.address, model: preset.model, canSee: preset.canSee))
        save()
    }

    func update(_ service: Service) {
        guard let index = all.firstIndex(where: { $0.id == service.id }), all[index] != service else { return }
        all[index] = service
        save()
    }

    func remove(_ service: Service) {
        all.removeAll { $0.id == service.id }
        FlowbarKeychain.setString("", for: keyName(service.id))
        if chosenID == service.id { chosenID = nil }
        save()
    }

    func key(for id: UUID) -> String { FlowbarKeychain.string(keyName(id)).trimmingCharacters(in: .whitespacesAndNewlines) }

    func setKey(_ key: String, for id: UUID) {
        FlowbarKeychain.setString(key, for: keyName(id))
        objectWillChange.send()
    }

    private func keyName(_ id: UUID) -> String { "boulder.service." + id.uuidString }

    /// Asks the service which models the key can use.
    @MainActor
    func loadModels(for service: Service) async {
        problem = nil
        guard let base = FlowbarServerClient.url(from: service.address) else {
            problem = "The address has to start with https://."
            return
        }
        var request = URLRequest(url: base.appendingPathComponent("models"), timeoutInterval: 20)
        let key = self.key(for: service.id)
        if !key.isEmpty { request.setValue("Bearer \(key)", forHTTPHeaderField: "authorization") }
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard status == 200 else {
                problem = "\(service.name) answered with error \(status). Check the key."
                return
            }
            let body = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            let rows = body?["data"] as? [[String: Any]] ?? body?["models"] as? [[String: Any]] ?? []
            let names = rows.compactMap { ($0["id"] as? String) ?? ($0["name"] as? String) }.sorted()
            models[service.id] = names
            if names.isEmpty { problem = "\(service.name) sent no list. Type the model's name." }
        } catch {
            problem = error.localizedDescription
        }
    }

    private func save() { UserDefaults.standard.set(try? JSONEncoder().encode(all), forKey: Self.listKey) }
}

/// The order in which Boulder AI asks the connected AIs. When one is over its
/// limit or slow to wake, the next one answers.
enum BoulderChain {
    struct Link {
        let provider: FlowbarAIProvider
        var service: BoulderServices.Service?
        var id: String { provider.rawValue + (service?.id.uuidString ?? "") }
        var name: String { service?.name ?? provider.displayName }
    }

    private static let lock = NSLock()
    private static var resting: [String: Date] = [:]

    static func links(seeing: Bool = false, searching: Bool = false) -> [Link] {
        let settings = FlowbarSettings.shared
        // The quickest free ones first, paid ones after.
        var found: [Link] = [FlowbarAIProvider.groq, .gemini].filter { settings.hasKey(for: $0) }.map { Link(provider: $0) }
        found += BoulderServices.shared.usable.map { Link(provider: .extra, service: $0) }
        found += [FlowbarAIProvider.claude, .gpt, .grok, .custom].filter { settings.hasKey(for: $0) }.map { Link(provider: $0) }
        if seeing { found = found.filter { $0.provider != .groq && ($0.service?.canSee ?? true) } }
        if searching { found = found.filter { $0.provider.canSearchWeb } + found.filter { !$0.provider.canSearchWeb } }
        lock.lock()
        let now = Date()
        let tired = resting.filter { $0.value > now }
        lock.unlock()
        return found.filter { tired[$0.id] == nil } + found.filter { tired[$0.id] != nil }
    }

    /// Asked last for a while.
    static func rest(_ link: Link, seconds: TimeInterval) {
        lock.lock()
        resting[link.id] = Date().addingTimeInterval(seconds)
        lock.unlock()
    }

    static func isWorthAnotherTry(_ error: Error) -> Bool {
        if let error = error as? URLError { return error.code != .cancelled }
        switch error as? FlowbarAIError {
        case .httpError, .badResponse, .missingAPIKey: return true
        default: return false
        }
    }
}
