// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import SwiftUI

struct FlowbarDCServerView: View {
    @ObservedObject private var store = FlowbarDCServerStore.shared
    @ObservedObject private var dock = FlowbarSideDockController.shared
    @State private var composer = ""
    @State private var search = ""
    @State private var showingNewChannel = false
    @State private var newChannelName = ""
    @State private var newChannelTopic = ""
    @State private var address = ""
    @State private var inviteCode = ""
    @State private var memberName = ""

    var body: some View {
        Group {
            if !store.isUnlocked {
                lockScreen
            } else {
                VStack(spacing: 8) {
                    modeRow
                    if store.mode == .team && store.membership != "approved" {
                        teamAccess
                    } else {
                        chat
                    }
                }
            }
        }
        .task {
            // New posts from others arrive while this tab is on screen.
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                if dock.isVisible && dock.selectedTab == .server { store.refreshTeam() }
            }
        }
    }

    private var lockScreen: some View {
        VStack(spacing: 10) {
            Image(systemName: "lock.fill")
                .font(.system(size: 26))
                .foregroundStyle(FlowerStyle.accent)
            Text("Chat server locked")
                .font(.system(size: 14, weight: .semibold))
            Text("Opens with Touch ID or your Mac password.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Button("Unlock") { store.unlock() }
                .buttonStyle(.borderedProminent)
            notice
        }
        .padding(FlowerStyle.pad)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var modeRow: some View {
        HStack(spacing: 6) {
            FlowerSegments(
                options: [(value: FlowbarServerMode.local, label: "This Mac"), (value: .team, label: "Team server")],
                selection: store.mode
            ) { store.switchMode(to: $0) }
            FlowerIconButton(symbol: "lock", help: "Lock now (⌃⌥⌘L)") { store.lock() }
        }
        .padding(.horizontal, FlowerStyle.pad)
    }

    private var teamAccess: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                switch store.membership {
                case "pending":
                    Text("Waiting for the developer")
                        .font(.system(size: 13, weight: .semibold))
                    Text("You will see the channels once the developer approves you.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Button("Check again") { store.refreshTeam() }
                    Button("Cancel request") { store.leaveServer() }
                case "revoked":
                    Text("Access removed")
                        .font(.system(size: 13, weight: .semibold))
                    Button("Forget this server") { store.leaveServer() }
                default:
                    Text("Join a team server")
                        .font(.system(size: 13, weight: .semibold))
                    Text("Ask the developer for the address and a one-time invite code.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    TextField("https://server address", text: $address).flowerField()
                    SecureField("Invite code", text: $inviteCode).flowerField()
                    TextField("Your name", text: $memberName).flowerField()
                    Button("Request access") {
                        store.join(address: address, code: inviteCode, name: memberName)
                        inviteCode = ""
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(address.isEmpty || inviteCode.isEmpty || memberName.isEmpty)
                }
                notice
            }
            .padding(FlowerStyle.pad)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private var notice: some View {
        if let text = store.notice {
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(.orange)
                .multilineTextAlignment(.leading)
        }
    }

    private var chat: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(store.channels) { channel in
                            let selected = store.selectedChannel.id == channel.id
                            Button {
                                store.selectedChannelId = channel.id
                                store.refreshTeam()
                            } label: {
                                Text(verbatim: channel.title)
                                    .font(.system(size: 11, weight: selected ? .semibold : .regular))
                                    .foregroundStyle(selected ? Color.primary : Color.secondary)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .background(selected ? FlowerStyle.accent.opacity(0.22) : FlowerStyle.fill, in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .help(channel.topic)
                        }
                    }
                }
                FlowerIconButton(symbol: "plus", help: "New channel", active: showingNewChannel) {
                    showingNewChannel.toggle()
                }
            }
            .padding(.horizontal, FlowerStyle.pad)

            if showingNewChannel {
                HStack(spacing: 6) {
                    TextField("channel-name", text: $newChannelName).flowerField()
                    TextField("Topic", text: $newChannelTopic).flowerField()
                    Button("Add") {
                        store.addChannel(name: newChannelName, topic: newChannelTopic)
                        newChannelName = ""
                        newChannelTopic = ""
                        showingNewChannel = false
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                .padding(.horizontal, FlowerStyle.pad)
            }

            TextField("Search \(store.selectedChannel.title)", text: $search)
                .flowerField()
                .padding(.horizontal, FlowerStyle.pad)

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        let posts = store.messages(in: store.selectedChannel.id, search: search)
                        if posts.isEmpty {
                            Text(search.isEmpty ? "No messages yet." : "Nothing matches.")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity)
                                .padding(.top, 30)
                        }
                        ForEach(posts) { message in
                            row(message).id(message.id)
                        }
                    }
                    .padding(.horizontal, FlowerStyle.pad)
                }
                .onChange(of: store.messages.last?.id) { _, last in
                    if let last { proxy.scrollTo(last, anchor: .bottom) }
                }
            }

            notice.padding(.horizontal, FlowerStyle.pad)
            if let error = store.sendError {
                Text(error)
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
                    .padding(.horizontal, FlowerStyle.pad)
            }

            HStack(spacing: 6) {
                TextField("Message \(store.selectedChannel.title)", text: $composer)
                    .flowerField()
                    .onSubmit { post() }
                FlowerIconButton(symbol: "paperplane.fill", help: "Send", active: !composer.isEmpty) { post() }
            }
            .padding(.horizontal, FlowerStyle.pad)
            .padding(.bottom, 10)
        }
        .onChange(of: store.unsentText) { _, text in
            // Give the draft back, unless something new is already being typed.
            guard let text else { return }
            if composer.isEmpty { composer = text }
            store.unsentText = nil
        }
    }

    private func row(_ message: FlowbarDCMessage) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(message.author)
                    .font(.system(size: 11, weight: .semibold))
                if message.roleTag != "You" {
                    Text(message.roleTag)
                        .font(.system(size: 10))
                        .foregroundStyle(tagColor(for: message.roleTag))
                }
                Text(message.timestamp, style: .time)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                Spacer()
                if store.mode == .local {
                    FlowerIconButton(symbol: message.isPinned ? "pin.fill" : "pin", help: "Pin",
                                     active: message.isPinned) {
                        store.togglePin(messageId: message.id)
                    }
                    FlowerIconButton(symbol: "trash", help: "Delete") {
                        store.delete(messageId: message.id)
                    }
                }
            }
            if let encoded = message.attachmentBase64PNG,
               let data = Data(base64Encoded: encoded),
               let image = NSImage(data: data) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 140)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            // Other people write these, so links are shown as text, not rendered.
            Text(verbatim: message.text)
                .font(.system(size: 12))
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .flowerCard(selected: message.isPinned, padding: 9)
    }

    private func post() {
        let text = composer
        composer = ""
        if let command = FlowbarCommand.parse(text) {
            dock.run(command)
            return
        }
        store.post(text: text)
    }

    private func tagColor(for tag: String) -> Color {
        switch tag.lowercased() {
        case "claude": return FlowbarAIProvider.claude.accentColor
        case "gpt": return FlowbarAIProvider.gpt.accentColor
        case "gemini": return FlowbarAIProvider.gemini.accentColor
        default: return .secondary
        }
    }
}
