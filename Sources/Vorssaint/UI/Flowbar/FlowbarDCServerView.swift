// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import SwiftUI

struct FlowbarDCServerView: View {
    @ObservedObject private var store = FlowbarDCServerStore.shared
    @State private var composer = ""
    @State private var search = ""
    @State private var showingNewChannel = false
    @State private var newChannelName = ""
    @State private var newChannelTopic = ""

    private var visibleMessages: [FlowbarDCMessage] {
        store.messages(in: store.selectedChannelId, search: search)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Server Header
            HStack(spacing: 8) {
                Image(systemName: "server.rack")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(Color(red: 0.42, green: 0.48, blue: 1.0))
                VStack(alignment: .leading, spacing: 0) {
                    Text("Flowbar R&D Server")
                        .font(.system(size: 11.5, weight: .bold))
                    Text("#\(store.selectedChannel.name) · \(store.selectedChannel.topic)")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Button {
                    showingNewChannel.toggle()
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(Color.accentColor)
                }
                .buttonStyle(.plain)
                .help("Create channel")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            // Horizontal Channel Rail
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(store.channels) { ch in
                        let selected = store.selectedChannelId == ch.id
                        Button {
                            store.selectedChannelId = ch.id
                        } label: {
                            HStack(spacing: 4) {
                                Text("#")
                                    .foregroundStyle(.secondary)
                                Text(ch.name)
                                    .font(.system(size: 10, weight: selected ? .bold : .medium))
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4.5)
                            .background(
                                selected ? Color(red: 0.35, green: 0.40, blue: 0.95).opacity(0.32) : Color.white.opacity(0.06),
                                in: Capsule()
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 6)
            }

            if showingNewChannel {
                HStack(spacing: 6) {
                    TextField("channel-name", text: $newChannelName)
                        .textFieldStyle(.roundedBorder)
                        .controlSize(.small)
                    TextField("Topic", text: $newChannelTopic)
                        .textFieldStyle(.roundedBorder)
                        .controlSize(.small)
                    Button("Add") {
                        store.addChannel(name: newChannelName, topic: newChannelTopic)
                        newChannelName = ""
                        newChannelTopic = ""
                        showingNewChannel = false
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 6)
            }

            // Search bar
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                TextField("Search #\(store.selectedChannel.name)...", text: $search)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11))
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
            .padding(.horizontal, 12)
            .padding(.bottom, 6)

            Divider().opacity(0.2)

            // Messages
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(visibleMessages) { msg in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(msg.author)
                                    .font(.system(size: 11, weight: .bold))
                                Text(msg.roleTag.uppercased())
                                    .font(.system(size: 7.5, weight: .heavy))
                                    .padding(.horizontal, 4.5)
                                    .padding(.vertical, 1.5)
                                    .background(tagColor(for: msg.roleTag).opacity(0.25), in: Capsule())
                                    .foregroundStyle(tagColor(for: msg.roleTag))
                                if msg.isPinned {
                                    Image(systemName: "pin.fill")
                                        .font(.system(size: 8.5))
                                        .foregroundStyle(.yellow)
                                }
                                Spacer()
                                Text(msg.timestamp, style: .time)
                                    .font(.system(size: 9))
                                    .foregroundStyle(.secondary)
                                Button {
                                    store.togglePin(messageId: msg.id)
                                } label: {
                                    Image(systemName: msg.isPinned ? "pin.slash" : "pin")
                                        .font(.system(size: 9))
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                                Button {
                                    store.delete(messageId: msg.id)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 9))
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                            if let b64 = msg.attachmentBase64PNG,
                               let data = Data(base64Encoded: b64),
                               let img = NSImage(data: data) {
                                Image(nsImage: img)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(maxHeight: 140)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                            Text(LocalizedStringKey(msg.text))
                                .font(.system(size: 11.2))
                                .textSelection(.enabled)
                        }
                        .padding(9)
                        .background(Color.white.opacity(msg.isPinned ? 0.08 : 0.045), in: RoundedRectangle(cornerRadius: 10))
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }

            if let status = store.lastWebhookStatus {
                Text(status)
                    .font(.system(size: 9.5))
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 2)
            }

            // Composer
            HStack(spacing: 6) {
                TextField("Message #\(store.selectedChannel.name)...", text: $composer)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                    .onSubmit { post() }

                Button {
                    post()
                } label: {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 13))
                        .frame(width: 30, height: 30)
                        .background(Color(red: 0.35, green: 0.40, blue: 0.95), in: RoundedRectangle(cornerRadius: 8))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
        }
    }

    private func post() {
        let text = composer
        composer = ""
        store.post(text: text)
    }

    private func tagColor(for tag: String) -> Color {
        switch tag.lowercased() {
        case "claude": return FlowbarAIProvider.claude.accentColor
        case "gpt": return FlowbarAIProvider.gpt.accentColor
        case "gemini": return FlowbarAIProvider.gemini.accentColor
        case "r&d", "r&d bot": return FlowbarAIProvider.group.accentColor
        case "system": return .yellow
        default: return .cyan
        }
    }
}
