// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import SwiftUI

/// The drawer beside the chat: agents on top, earlier chats below.
struct BoulderSideChats: View {
    let close: () -> Void

    @ObservedObject private var ai = FlowbarAIService.shared
    @ObservedObject private var settings = FlowbarSettings.shared
    @ObservedObject private var history = FlowbarChatHistory.shared
    @State private var search = ""
    @State private var deleting = false

    private var chats: [FlowbarSavedChat] {
        let words = search.trimmingCharacters(in: .whitespaces)
        guard !words.isEmpty else { return history.chats }
        return history.chats.filter { chat in
            chat.title.localizedCaseInsensitiveContains(words)
                || chat.messages.contains { $0.text.localizedCaseInsensitiveContains(words) }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Boulder AI").font(.system(size: 13, weight: .semibold))
                Spacer()
                FlowerIconButton(symbol: "sidebar.left", help: "Close the side chats", action: close)
            }
            Button {
                ai.clear(provider: ai.activeProvider)
                close()
            } label: {
                Label("New chat", systemImage: "square.and.pencil")
                    .font(.system(size: 12, weight: .medium))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .foregroundStyle(.white)
                    .background(FlowerStyle.accent, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            TextField("Search chats", text: $search).flowerField()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    if search.isEmpty {
                        heading("Agents")
                        ForEach(settings.allTutors) { agent in
                            row(agent.name, symbol: agent.sfSymbol, color: agent.accentColor,
                                selected: ai.activeTutor.id == agent.id) {
                                ai.begin(with: agent)
                                close()
                            }
                        }
                        heading("Side chats").padding(.top, 8)
                    }
                    if chats.isEmpty {
                        Text(search.isEmpty ? "Your chats will be listed here." : "Nothing found.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 8)
                    }
                    ForEach(chats) { chat in
                        row(chat.title, symbol: chat.provider.sfSymbol, color: chat.provider.accentColor,
                            selected: ai.isOpen(chat)) {
                            ai.open(chat)
                            close()
                        }
                        .contextMenu { Button("Delete chat", role: .destructive) { ai.delete(chat) } }
                    }
                }
            }
            if !history.chats.isEmpty {
                Button("Delete all chats") { deleting = true }
                    .buttonStyle(.plain)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .confirmationDialog("Delete every saved chat?", isPresented: $deleting) {
                        Button("Delete all", role: .destructive) { ai.deleteAllChats() }
                    }
            }
        }
        .padding(12)
        .frame(width: 236)
        .frame(maxHeight: .infinity)
        .background(Color(red: 0.95, green: 0.975, blue: 0.98))
        .overlay(alignment: .trailing) { FlowerStyle.stroke.frame(width: 1) }
    }

    private func heading(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
    }

    private func row(_ title: String, symbol: String, color: Color, selected: Bool,
                     action: @escaping () -> Void) -> some View {
        Button {
            FlowerHaptics.tap()
            action()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(color)
                    .frame(width: 18)
                Text(verbatim: title)
                    .font(.system(size: 12, weight: selected ? .semibold : .regular))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(selected ? FlowerStyle.accent.opacity(0.13) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
