// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import SwiftUI

/// Private messages: a list of conversations, then one conversation with
/// bubbles. Everything is behind the lock.
struct FlowbarDCServerView: View {
    @ObservedObject private var store = FlowbarDCServerStore.shared
    @ObservedObject private var dock = FlowbarSideDockController.shared
    @State private var search = ""
    @State private var composing = false
    @State private var recipient = ""
    @State private var recipientMissing = false
    @ObservedObject private var host = FlowbarServerHost.shared
    @State private var inviteText = ""
    @State private var managing = false
    @State private var copiedInvite = false
    @State private var username = ""
    @State private var showingSafety = false
    @State private var erasing = false
    @FocusState private var recipientFocused: Bool

    var body: some View {
        Group {
            if !store.isUnlocked {
                lockScreen
            } else if store.mode == .team && store.membership != "approved" {
                VStack(spacing: 8) {
                    modeRow
                    teamAccess
                }
            } else if store.isConversationOpen {
                conversation
            } else {
                list
            }
        }
        .overlay { if composing && store.isUnlocked { newMessage } }
        .onChange(of: store.isUnlocked) { _, _ in
            // Nothing typed stays behind the lock screen.
            search = ""
            closeNewMessage()
        }
        .task {
            // New messages from others arrive while this tab is on screen.
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 2_500_000_000)
                if dock.isVisible && dock.selectedTab == .server { store.refreshTeam() }
            }
        }
    }

    // MARK: - Lock and access

    private var lockScreen: some View {
        VStack(spacing: 10) {
            Image(systemName: "lock.fill")
                .font(.system(size: 26))
                .foregroundStyle(FlowerStyle.accent)
            Text("Messages are locked")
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
                options: [(value: FlowbarServerMode.team, label: "People"), (value: .local, label: "My notes")],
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
                    Text("Almost in")
                        .font(.system(size: 13, weight: .semibold))
                    Text("The owner has to let you in. This page opens by itself when they do.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Button("Check again") { store.refreshTeam() }
                    Button("Cancel request") { store.leaveServer() }
                case "revoked":
                    Text("Access removed")
                        .font(.system(size: 13, weight: .semibold))
                    Button("Forget this server") { store.leaveServer() }
                default:
                    if FlowbarServerClient.Home.current != nil && !host.isEnabled {
                        signUpCard
                        DisclosureGroup("Other ways to start") {
                            VStack(spacing: 8) {
                                joinCard
                                ownServerCard
                            }
                            .padding(.top, 6)
                        }
                        .font(.system(size: 11))
                    } else {
                        joinCard
                        ownServerCard
                    }
                }
                notice
            }
            .padding(FlowerStyle.pad)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onChange(of: store.membership) { _, _ in inviteText = "" }
    }

    private var signUpCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Create your username")
                .font(.system(size: 14, weight: .semibold))
            Text("Friends find you by it. Your friend who runs this server lets you in.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            TextField("@username", text: $username)
                .flowerField()
                .onSubmit { store.signUp(name: username) }
            Button("Create") { store.signUp(name: username) }
                .buttonStyle(.borderedProminent)
                .disabled(username.isEmpty || store.isJoining)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .flowerCard()
    }

    private var joinCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("I have an invite")
                .font(.system(size: 14, weight: .semibold))
            TextField("Paste the invite link", text: $inviteText).flowerField()
            TextField("Pick a username", text: $username).flowerField()
            Button("Join") { store.join(invite: inviteText, name: username) }
                .buttonStyle(.borderedProminent)
                .disabled(inviteText.isEmpty || username.isEmpty || store.isJoining)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .flowerCard()
    }

    private var ownServerCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Start my own private server")
                .font(.system(size: 14, weight: .semibold))
            Text("It runs on this Mac while Boulder is open. You decide who gets in.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            HStack(spacing: 6) {
                TextField("Pick a username", text: $username).flowerField()
                Button("Start") { store.startOwnServer(name: username) }
                    .disabled(username.isEmpty || store.isJoining)
            }
            if store.isJoining { ProgressView().controlSize(.small) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .flowerCard()
    }

    // MARK: - Letting people in

    /// Shown to the owner above the conversations.
    @ViewBuilder
    private var ownerTools: some View {
        if store.isOwner {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(store.people.filter { $0.status == "pending" }) { person in
                    HStack(spacing: 6) {
                        Text(verbatim: "@\(person.name) wants to join")
                            .font(.system(size: 12, weight: .medium))
                        Spacer()
                        Button("Decline") { store.setStatus("declined", of: person) }
                        Button("Let in") { store.setStatus("approved", of: person) }
                            .buttonStyle(.borderedProminent)
                    }
                    .controlSize(.small)
                    .flowerCard(selected: true, padding: 9)
                }

                HStack(spacing: 6) {
                    Button { composing = true } label: {
                        Label("Add friend", systemImage: "person.badge.plus")
                    }
                    .buttonStyle(.borderedProminent)
                    Button(managing ? "Hide members" : "Members") { managing.toggle() }
                    Spacer()
                }
                .controlSize(.small)

                if managing { memberList }
            }
            .padding(.horizontal, FlowerStyle.pad)
        }
        // Also shown before the server has answered, when it may be the reason.
        if host.isEnabled { hostProblem.padding(.horizontal, FlowerStyle.pad) }
    }

    private var memberList: some View {
        VStack(spacing: 4) {
            ForEach(store.people.filter { $0.status != "pending" }) { person in
                HStack {
                    Text(verbatim: "@\(person.name)")
                        .font(.system(size: 12))
                    Text(person.admin ? "owner" : (person.status == "revoked" ? "removed" : ""))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Spacer()
                    if !person.admin {
                        if person.status == "revoked" {
                            Button("Let back in") { store.setStatus("approved", of: person) }
                        } else {
                            Button("Remove") { store.setStatus("revoked", of: person) }
                        }
                    }
                }
                .controlSize(.small)
            }
            ForEach(store.expected, id: \.self) { name in
                HStack {
                    Text(verbatim: "@\(name)")
                        .font(.system(size: 12))
                    Text("added, not signed up yet")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Cancel") { store.cancelAdding(name) }
                }
                .controlSize(.small)
            }
            if store.readableCount > 0 {
                Divider()
                HStack {
                    Text("\(store.readableCount) messages are from before encryption.")
                        .font(.system(size: 11))
                    Spacer()
                    Button("Erase them", role: .destructive) { erasing = true }
                }
                .controlSize(.small)
                .confirmationDialog("Erase these messages for everyone?", isPresented: $erasing) {
                    Button("Erase", role: .destructive) { store.eraseReadableMessages() }
                }
            }
            Divider()
            HStack(spacing: 6) {
                Button("Copy Boulder for a friend") { Task { await host.packForFriend() } }
                Button(copiedInvite ? "Link copied" : "Copy invite link") { invite() }
                    .disabled(host.publicAddress == nil)
                Spacer()
            }
            .controlSize(.small)
        }
        .flowerCard(padding: 9)
    }

    @ViewBuilder
    private var hostProblem: some View {
        if let problem = host.problem {
            VStack(alignment: .leading, spacing: 6) {
                Text(problem)
                    .font(.system(size: 11))
                    .foregroundStyle(FlowerStyle.warning)
                HStack(spacing: 6) {
                    if let link = host.setupLink { Link("Allow Funnel", destination: link) }
                    Button("Try again") { host.startIfEnabled() }
                        .controlSize(.small)
                }
                .font(.system(size: 11))
            }
        }
    }

    private func invite() {
        store.makeInvite { message in
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(message, forType: .string)
            FlowerHaptics.step()
            copiedInvite = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 20) { copiedInvite = false }
        }
    }

    @ViewBuilder
    private var notice: some View {
        if let text = store.notice {
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(FlowerStyle.warning)
                .multilineTextAlignment(.leading)
        }
    }

    // MARK: - Conversations

    private var shownConversations: [FlowbarDCChannel] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return store.conversations }
        return store.conversations.filter {
            $0.title.lowercased().contains(query) || ($0.lastText ?? "").lowercased().contains(query)
        }
    }

    private var list: some View {
        VStack(spacing: 10) {
            modeRow
            HStack {
                Text(store.mode == .team ? "Messages" : "My notes")
                    .font(.system(size: 20, weight: .bold))
                Spacer()
                FlowerIconButton(symbol: "square.and.pencil", help: store.mode == .team ? "New message" : "New notebook") {
                    composing = true
                }
            }
            .padding(.horizontal, FlowerStyle.pad)

            if store.mode == .team { ownerTools }

            TextField(store.mode == .team ? "Search or @username" : "Search", text: $search)
                .flowerField()
                .onSubmit { if store.startChat(with: search) { search = "" } }
                .padding(.horizontal, FlowerStyle.pad)

            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(shownConversations) { row($0) }
                    if shownConversations.isEmpty {
                        Text("Nothing matches.")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .padding(.top, 30)
                    }
                }
                .padding(.horizontal, FlowerStyle.pad - 6)
            }

            notice.padding(.horizontal, FlowerStyle.pad)
            if store.mode == .team {
                HStack {
                    Text(verbatim: "@\(store.myName)")
                        .font(.system(size: 11, weight: .medium))
                    Spacer()
                    Menu("Account") {
                        Button(store.isOwner || host.isEnabled ? "Stop my server and sign out" : "Sign out and forget this server", role: .destructive) { store.leaveServer() }
                    }
                    .menuStyle(.borderlessButton)
                    .font(.system(size: 11))
                    .fixedSize()
                }
                .padding(.horizontal, FlowerStyle.pad)
                .padding(.bottom, 8)
            }
        }
    }

    private func row(_ channel: FlowbarDCChannel) -> some View {
        Button {
            FlowerHaptics.tap()
            store.openConversation(channel.id)
        } label: {
            HStack(spacing: 10) {
                avatar(channel, size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(verbatim: channel.name)
                            .font(.system(size: 13, weight: .semibold))
                            .lineLimit(1)
                        Spacer()
                        if let date = channel.lastDate {
                            Text(shortDate(date))
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }
                    }
                    Text(verbatim: channel.lastText ?? channel.topic)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if store.isUnread(channel) {
                    Circle()
                        .fill(FlowerStyle.accent)
                        .frame(width: 9, height: 9)
                        .accessibilityLabel("Unread")
                }
            }
            .padding(8)
            .background(store.selectedChannelId == channel.id ? FlowerStyle.fill : Color.clear,
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func shortDate(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) { return date.formatted(date: .omitted, time: .shortened) }
        if Calendar.current.isDateInYesterday(date) { return "Yesterday" }
        return date.formatted(date: .numeric, time: .omitted)
    }

    private func avatar(_ channel: FlowbarDCChannel, size: CGFloat) -> some View {
        Circle()
            .fill(channel.isPerson ? FlowerStyle.accent.opacity(0.35) : Color.primary.opacity(0.12))
            .frame(width: size, height: size)
            .overlay {
                Text(verbatim: channel.isPerson ? String(channel.name.prefix(1)).uppercased() : "#")
                    .font(.system(size: size * 0.42, weight: .semibold))
            }
            .accessibilityHidden(true)
    }

    // MARK: - New message

    private var suggestions: [FlowbarDCChannel] {
        let query = recipient.trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).lowercased()
        return Array(store.channels.filter { $0.isPerson && (query.isEmpty || $0.name.lowercased().contains(query)) }.prefix(4))
    }

    private var newMessage: some View {
        ZStack {
            Color.black.opacity(0.3)
                .onTapGesture { closeNewMessage() }
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(store.mode == .team ? "New Message" : "New Notebook")
                        .font(.system(size: 14, weight: .bold))
                    Spacer()
                    Button("Cancel") { closeNewMessage() }
                        .buttonStyle(.plain)
                        .foregroundStyle(FlowerStyle.accent)
                }
                TextField(store.mode == .team ? "To: @username" : "Name", text: $recipient)
                    .flowerField()
                    .focused($recipientFocused)
                    .onSubmit(startChat)

                if store.mode == .team {
                    ForEach(suggestions) { person in
                        Button {
                            store.openConversation(person.id)
                            closeNewMessage()
                        } label: {
                            HStack(spacing: 8) {
                                avatar(person, size: 22)
                                Text(verbatim: person.title)
                                    .font(.system(size: 12))
                                Spacer()
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    Text(recipientMissing ? (store.isOwner ? "They have not signed up yet. You can add them now." : "Nobody here has that name.")
                         : "Start with # to make a channel for everyone.")
                        .font(.system(size: 11))
                        .foregroundStyle(recipientMissing ? FlowerStyle.warning : Color.secondary)
                }
                if recipientMissing && store.mode == .local {
                    Text("Use letters A to Z or numbers in the name.")
                        .font(.system(size: 11))
                        .foregroundStyle(FlowerStyle.warning)
                }
                if recipientMissing && store.isOwner {
                    Button {
                        store.addPerson(recipient)
                        managing = true
                        closeNewMessage()
                    } label: {
                        Text(verbatim: "Add @\(recipient.trimmingCharacters(in: CharacterSet(charactersIn: "@ ")))")
                            .frame(maxWidth: .infinity)
                    }
                    .controlSize(.large)
                    Text("Whoever signs up with this name comes straight in, so agree on the name first.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Button(action: startChat) {
                    Text(store.mode == .team ? "Start Chat" : "Create")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(recipient.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(16)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(FlowerStyle.stroke, lineWidth: 1))
            .padding(22)
        }
        .onAppear { recipientFocused = true }
        .onChange(of: recipient) { _, _ in recipientMissing = false }
    }

    private func startChat() {
        let name = recipient.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        if store.mode == .local || name.hasPrefix("#") {
            guard store.addChannel(name: name, topic: "") else {
                recipientMissing = true
                return
            }
            store.isConversationOpen = true
            closeNewMessage()
        } else if store.startChat(with: name) {
            closeNewMessage()
        } else {
            recipientMissing = true
        }
    }

    private func closeNewMessage() {
        composing = false
        recipient = ""
        recipientMissing = false
    }

    // MARK: - One conversation

    private var conversation: some View {
        let channel = store.selectedChannel
        let posts = store.messages(in: channel.id)
        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                FlowerIconButton(symbol: "chevron.left", help: "All messages") { store.isConversationOpen = false }
                avatar(channel, size: 28)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: channel.name)
                        .font(.system(size: 13, weight: .semibold))
                    if !channel.isPerson {
                        Text(verbatim: channel.topic)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer()
                if store.mode == .team {
                    FlowerIconButton(symbol: "lock.fill", help: "End-to-end encrypted") { showingSafety.toggle() }
                        .popover(isPresented: $showingSafety) { safety(channel) }
                }
                FlowerIconButton(symbol: "eye.slash", help: "Panic: hide and lock now (⌥⌘`)") { dock.panic() }
            }
            .padding(.horizontal, FlowerStyle.pad)

            if let room = store.untrustedRoom(for: channel) { keyWarning(room, in: channel) }

            feed(channel, posts)

            notice.padding(.horizontal, FlowerStyle.pad)
            if let error = store.sendError {
                Text(error)
                    .font(.system(size: 11))
                    .foregroundStyle(FlowerStyle.warning)
                    .padding(.horizontal, FlowerStyle.pad)
            }

            messageField
        }
    }

    /// What encryption covers here, and digits to compare with the other person.
    private func safety(_ channel: FlowbarDCChannel) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("End-to-end encrypted")
                .font(.system(size: 13, weight: .semibold))
            Text(channel.isPerson
                 ? "Only you and @\(channel.name) can read this. The server only stores locked text."
                 : "Only members can read this. The server only stores locked text.")
            if channel.isPerson {
                if let code = store.safetyCode(for: channel) {
                    Text(verbatim: code)
                        .font(.system(size: 13, weight: .medium, design: .monospaced))
                        .textSelection(.enabled)
                    Text("Read these numbers to each other. If they match, nobody is in between.")
                        .foregroundStyle(.secondary)
                } else {
                    Text("They have to open the newest Boulder once first.")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .font(.system(size: 11))
        .fixedSize(horizontal: false, vertical: true)
        .padding(14)
        .frame(width: 270, alignment: .leading)
    }

    private func keyWarning(_ room: String, in channel: FlowbarDCChannel) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(channel.isPerson ? "@\(channel.name) has a new security key" : "The owner has a new security key")
                .font(.system(size: 12, weight: .semibold))
            Text("This happens with a new Mac. Ask them in person or by phone before you trust it.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Button("Trust new key") { store.trustNewKey(of: room) }
                .controlSize(.small)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .flowerCard(selected: true, tint: FlowerStyle.warning)
        .padding(.horizontal, FlowerStyle.pad)
    }

    private func feed(_ channel: FlowbarDCChannel, _ posts: [FlowbarDCMessage]) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 4) {
                    if posts.isEmpty {
                        Text("No messages yet. Say hello.")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .padding(.top, 40)
                    }
                    ForEach(posts.indices, id: \.self) { index in
                        entry(posts[index], after: index > 0 ? posts[index - 1] : nil, in: channel)
                    }
                    Color.clear.frame(height: 1).id("end")
                }
                .padding(.horizontal, FlowerStyle.pad)
            }
            .onAppear { proxy.scrollTo("end", anchor: .bottom) }
            .onChange(of: posts.count) { _, _ in
                withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo("end", anchor: .bottom) }
            }
        }
    }

    /// A message, under the time when there was a pause before it.
    @ViewBuilder
    private func entry(_ post: FlowbarDCMessage, after previous: FlowbarDCMessage?, in channel: FlowbarDCChannel) -> some View {
        if startsNewStretch(post, after: previous) {
            Text(post.timestamp, format: .dateTime.weekday(.abbreviated).hour().minute())
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.top, 10)
        }
        bubble(post, showsAuthor: !channel.isPerson
               && (previous?.author != post.author || previous?.roleTag != post.roleTag))
    }

    private func startsNewStretch(_ post: FlowbarDCMessage, after previous: FlowbarDCMessage?) -> Bool {
        guard let previous else { return true }
        return post.timestamp.timeIntervalSince(previous.timestamp) > 1800
    }

    /// Each conversation keeps its own unsent text.
    private var composer: Binding<String> {
        let id = store.selectedChannel.id
        return Binding(get: { store.drafts[id] ?? "" }, set: { store.drafts[id] = $0 })
    }

    private var messageField: some View {
        HStack(alignment: .bottom, spacing: 6) {
            TextField("Message", text: composer, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .lineLimit(1...5)
                .onSubmit(post)
                .padding(.leading, 8)
                .padding(.vertical, 5)
            Button(action: post) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(composer.wrappedValue.isEmpty ? Color.secondary.opacity(0.4) : FlowerStyle.accent, in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(composer.wrappedValue.isEmpty)
            .accessibilityLabel("Send")
        }
        .padding(5)
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(FlowerStyle.stroke, lineWidth: 1))
        .padding(.horizontal, FlowerStyle.pad)
        .padding(.bottom, 10)
    }

    private func bubble(_ message: FlowbarDCMessage, showsAuthor: Bool) -> some View {
        let mine = store.isMine(message)
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: 17, bottomLeadingRadius: mine ? 17 : 5,
            bottomTrailingRadius: mine ? 5 : 17, topTrailingRadius: 17, style: .continuous
        )
        return VStack(alignment: mine ? .trailing : .leading, spacing: 2) {
            if showsAuthor && !mine {
                Text(verbatim: message.roleTag == "You" ? message.author : "\(message.roleTag), sent by \(message.author)")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 10)
                    .padding(.top, 4)
            }
            VStack(alignment: .leading, spacing: 6) {
                if let encoded = message.attachmentBase64PNG,
                   let data = Data(base64Encoded: encoded),
                   let image = NSImage(data: data) {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 160)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                // Other people write these, so links are shown as text, not rendered.
                Text(verbatim: message.text)
                    .font(.system(size: 13))
                    .foregroundStyle(mine ? Color.white : Color.primary)
                    .textSelection(.enabled)
                if message.isUnsealed == true && store.mode == .team {
                    Text("Not encrypted")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(mine ? Color.white.opacity(0.8) : FlowerStyle.warning)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(mine ? FlowerStyle.accent : Color.primary.opacity(0.08), in: shape)
        }
        .padding(mine ? .leading : .trailing, 54)
        .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
        .contextMenu {
            Button("Copy") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(message.text, forType: .string)
            }
            if store.mode == .local {
                Button("Delete", role: .destructive) { store.delete(messageId: message.id) }
            }
        }
    }

    private func post() {
        let text = composer.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
        composer.wrappedValue = ""
        guard !text.isEmpty else { return }
        if let command = FlowbarCommand.parse(text) {
            dock.run(command)
            return
        }
        FlowerHaptics.tap()
        store.post(text: text)
    }
}
