// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import Foundation

struct FlowbarSavedChat: Identifiable, Codable {
    let id: UUID
    var provider: FlowbarAIProvider
    var date: Date
    var messages: [FlowbarChatMessage]

    var title: String {
        let first = messages.first(where: { $0.role == "user" })?.text ?? "Chat"
        let line = first.split(separator: "\n").first.map(String.init) ?? first
        return line.count > 44 ? String(line.prefix(44)) + "…" : line
    }
}

/// Recent AI chats, kept on this Mac without their screenshots.
final class FlowbarChatHistory: ObservableObject {
    static let shared = FlowbarChatHistory()

    private static let limit = 150

    @Published private(set) var chats: [FlowbarSavedChat] = []

    private let url: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        let directory = base.appendingPathComponent("Flowbar2", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent("ai-chats.json")
    }()

    private init() {
        if let data = try? Data(contentsOf: url),
           let saved = try? JSONDecoder().decode([FlowbarSavedChat].self, from: data) {
            chats = saved
        }
    }

    func save(id: UUID, provider: FlowbarAIProvider, messages: [FlowbarChatMessage]) {
        guard messages.contains(where: { $0.role == "user" }) else { return }
        let plain = messages.map { message in
            FlowbarChatMessage(id: message.id, role: message.role, senderName: message.senderName,
                               provider: message.provider, text: message.text, timestamp: message.timestamp,
                               agentName: message.agentName, actions: message.actions, poweredBy: message.poweredBy)
        }
        chats.removeAll { $0.id == id }
        chats.insert(FlowbarSavedChat(id: id, provider: provider, date: Date(), messages: plain), at: 0)
        chats = Array(chats.prefix(Self.limit))
        write()
    }

    func remove(_ id: UUID) {
        chats.removeAll { $0.id == id }
        write()
    }

    func removeAll() {
        chats = []
        write()
    }

    private func write() {
        guard let data = try? JSONEncoder().encode(chats) else { return }
        try? data.write(to: url, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}
