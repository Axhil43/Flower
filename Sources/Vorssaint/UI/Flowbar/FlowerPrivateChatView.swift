// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

struct FlowerPrivateChatView: View {
    @ObservedObject private var chat = FlowerPrivateChat.shared
    @State private var server = ""
    @State private var username = ""
    @State private var password = ""
    @State private var draft = ""
    @State private var newRoom = ""
    @State private var invite = ""
    @State private var showingCreate = false
    @State private var direct = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Private GC", systemImage: chat.userID == nil ? "lock.fill" : "bubble.left.and.bubble.right.fill")
                    .font(.system(size: 18, weight: .bold))
                Spacer()
                if chat.userID != nil {
                    Button("Lock") { chat.lock() }.buttonStyle(.bordered)
                }
            }
            if chat.userID == nil {
                Spacer(minLength: 8)
                FlowerAvatar(size: 52)
                Text("Unlock your conversations").font(.system(size: 15, weight: .semibold))
                Text("Connect to your private Matrix homeserver with an account your administrator has approved.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
                TextField("https://matrix.example.com", text: $server).textFieldStyle(.roundedBorder)
                TextField("Matrix username", text: $username).textFieldStyle(.roundedBorder)
                SecureField("Password", text: $password).textFieldStyle(.roundedBorder)
                Button {
                    let pass = password
                    password = ""
                    Task { await chat.login(server: server, username: username, password: pass) }
                } label: {
                    Text(chat.busy ? "Connecting…" : "Unlock").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(chat.busy || server.isEmpty || username.isEmpty || password.isEmpty)
                Text("Locking ends this session. Room messages in this client are not end-to-end encrypted.")
                    .font(.system(size: 10)).foregroundStyle(.secondary)
                Spacer()
            } else {
                HStack {
                    Text(chat.userID ?? "").font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                    Spacer()
                    Button { Task { await chat.refresh() } } label: { Image(systemName: "arrow.clockwise") }
                    Menu {
                        Button("New private room") { direct = false; showingCreate = true }
                        Button("New direct message") { direct = true; showingCreate = true }
                    } label: { Image(systemName: "plus") }
                }
                if showingCreate {
                    VStack(spacing: 6) {
                        if !direct { TextField("Room name", text: $newRoom).textFieldStyle(.roundedBorder) }
                        TextField(direct ? "Recipient @user:server" : "Invite @user:server (optional)", text: $invite)
                            .textFieldStyle(.roundedBorder)
                        HStack {
                            Button("Cancel") { showingCreate = false }
                            Spacer()
                            Button("Create") {
                                Task {
                                    await chat.create(name: newRoom, invite: invite, direct: direct)
                                    if chat.error == nil { showingCreate = false; newRoom = ""; invite = "" }
                                }
                            }.buttonStyle(.borderedProminent)
                        }
                    }
                }
                ScrollView(.horizontal) {
                    HStack(spacing: 5) {
                        ForEach(chat.rooms) { room in
                            Button {
                                Task { await chat.select(room.id) }
                            } label: {
                                Text((room.invited ? "Invite · " : "") + room.name)
                                    .font(.system(size: 10, weight: .medium))
                                    .padding(6)
                                    .background(chat.selectedRoom == room.id ? Color.accentColor.opacity(0.3) : Color.white.opacity(0.07), in: Capsule())
                            }.buttonStyle(.plain)
                        }
                    }
                }
                if let room = chat.rooms.first(where: { $0.id == chat.selectedRoom }), room.invited {
                    Button("Accept invitation") { Task { await chat.join(room.id) } }.buttonStyle(.borderedProminent)
                } else if chat.rooms.first(where: { $0.id == chat.selectedRoom })?.encrypted == true {
                    Text("This room uses end-to-end encryption, which this client does not yet support.")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 10) {
                            ForEach(chat.messages) { message in
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(message.sender).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                                    Text(message.text).font(.system(size: 12)).textSelection(.enabled)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(8)
                                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                            }
                        }
                    }.frame(maxHeight: .infinity)
                    HStack {
                        TextField("Message this room…", text: $draft).textFieldStyle(.roundedBorder).onSubmit(send)
                        Button(action: send) { Image(systemName: "arrow.up.circle.fill") }
                            .buttonStyle(.plain)
                            .disabled(chat.selectedRoom == nil || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            if let error = chat.error {
                Text(error).font(.system(size: 10)).foregroundStyle(.orange).textSelection(.enabled)
            }
        }
        .padding(14)
    }

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        Task {
            await chat.send(text)
            if chat.error == nil { draft = "" }
        }
    }
}
