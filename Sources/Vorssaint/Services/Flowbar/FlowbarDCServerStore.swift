// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import Foundation

/// Persistent local Discord-style discussion server ("Flowbar R&D Server")
/// with channels, pins, screenshot attachments, and optional outbound Discord
/// webhook syncing.
final class FlowbarDCServerStore: ObservableObject {
    static let shared = FlowbarDCServerStore()

    @Published var channels: [FlowbarDCChannel]
    @Published var selectedChannelId: String = "research-and-dev"
    @Published var messages: [FlowbarDCMessage]
    @Published var lastWebhookStatus: String?

    private struct Snapshot: Codable {
        var channels: [FlowbarDCChannel]
        var messages: [FlowbarDCMessage]
    }

    private var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let dir = base.appendingPathComponent("Flowbar2", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("dc-server.json")
    }

    private init() {
        if let data = try? Data(contentsOf: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Flowbar2/dc-server.json")),
           let snap = try? JSONDecoder().decode(Snapshot.self, from: data) {
            self.channels = snap.channels.isEmpty ? FlowbarDCChannel.defaults : snap.channels
            self.messages = snap.messages
        } else {
            self.channels = FlowbarDCChannel.defaults
            self.messages = [
                FlowbarDCMessage(
                    channelId: "general",
                    author: "Flowbar 2",
                    roleTag: "System",
                    text: "Welcome to your built-in **DC Server**. Save research threads, send AI outputs from Claude / GPT / Gemini, and collect annotated screenshots across channels.",
                    isPinned: true
                ),
                FlowbarDCMessage(
                    channelId: "research-and-dev",
                    author: "R&D Bot",
                    roleTag: "R&D Bot",
                    text: "Tip: Use the **Send to Server** button on any AI message to archive and discuss it here. Configure a Discord Webhook in the **API** tab to mirror posts to a real Discord channel.",
                    isPinned: true
                )
            ]
        }
    }

    var selectedChannel: FlowbarDCChannel {
        channels.first(where: { $0.id == selectedChannelId }) ?? channels[0]
    }

    func messages(in channelId: String, search: String = "") -> [FlowbarDCMessage] {
        let base = messages.filter { $0.channelId == channelId }
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return base }
        return base.filter {
            $0.text.lowercased().contains(q) || $0.author.lowercased().contains(q) || $0.roleTag.lowercased().contains(q)
        }
    }

    func post(
        channelId: String? = nil,
        author: String = "You",
        roleTag: String = "You",
        text: String,
        attachmentBase64PNG: String? = nil,
        syncToWebhook: Bool = true
    ) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty || attachmentBase64PNG != nil else { return }
        let target = channelId ?? selectedChannelId
        let msg = FlowbarDCMessage(
            channelId: target,
            author: author,
            roleTag: roleTag,
            text: trimmed.isEmpty ? "(Annotated screenshot)" : trimmed,
            attachmentBase64PNG: attachmentBase64PNG
        )
        messages.append(msg)
        save()
        if syncToWebhook {
            pushToWebhookIfConfigured(channel: target, author: author, text: msg.text)
        }
    }

    func addChannel(name: String, topic: String) {
        let slug = name
            .lowercased()
            .replacingOccurrences(of: " ", with: "-")
            .filter { $0.isLetter || $0.isNumber || $0 == "-" }
        guard !slug.isEmpty, !channels.contains(where: { $0.id == slug }) else { return }
        channels.append(FlowbarDCChannel(
            id: slug,
            name: slug,
            topic: topic.isEmpty ? "Custom discussion channel" : topic,
            symbol: "number"
        ))
        selectedChannelId = slug
        save()
    }

    func togglePin(messageId: UUID) {
        guard let idx = messages.firstIndex(where: { $0.id == messageId }) else { return }
        messages[idx].isPinned.toggle()
        save()
    }

    func delete(messageId: UUID) {
        messages.removeAll { $0.id == messageId }
        save()
    }

    func save() {
        let snap = Snapshot(channels: channels, messages: messages)
        if let data = try? JSONEncoder().encode(snap) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    private func pushToWebhookIfConfigured(channel: String, author: String, text: String) {
        let raw = FlowbarSettings.shared.discordWebhookURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty, let url = URL(string: raw) else { return }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        let payload: [String: Any] = [
            "username": "Flowbar 2 · #\(channel) · \(author)",
            "content": String(text.prefix(1900))
        ]
        req.httpBody = try? JSONSerialization.data(withJSONObject: payload)

        URLSession.shared.dataTask(with: req) { [weak self] _, resp, err in
            DispatchQueue.main.async {
                if let err {
                    self?.lastWebhookStatus = "Webhook failed: \(err.localizedDescription)"
                } else if let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) {
                    self?.lastWebhookStatus = "Synced to Discord ✓"
                } else {
                    self?.lastWebhookStatus = "Webhook rejected"
                }
            }
        }.resume()
    }
}
