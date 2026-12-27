// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import SwiftUI

/// The left side of Boulder's window: where to go, and the recent chats.
struct BoulderSidebar: View {
    let collapse: () -> Void

    @ObservedObject private var dock = FlowbarSideDockController.shared
    @ObservedObject private var ai = FlowbarAIService.shared
    @ObservedObject private var settings = FlowbarSettings.shared
    @ObservedObject private var history = FlowbarChatHistory.shared
    @ObservedObject private var projects = BoulderProjects.shared
    @AppStorage("boulder.sidebarMore") private var showsMore = false
    @State private var isSearching = false
    @State private var search = ""
    @State private var isDeleting = false
    @FocusState private var searchFocused: Bool

    static let width: CGFloat = 236
    private static let main: [FlowbarSideTab] = [.projects, .notes, .tutors, .code, .plugins]
    private static let more: [FlowbarSideTab] = [.motion, .apps, .teach, .server, .tools, .map]

    private var chats: [FlowbarSavedChat] {
        let words = search.trimmingCharacters(in: .whitespaces)
        guard isSearching, !words.isEmpty else { return history.chats }
        return history.chats.filter { chat in
            chat.title.localizedCaseInsensitiveContains(words) || chat.messages.contains { $0.text.localizedCaseInsensitiveContains(words) }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                FlowerBotFace(size: 26)
                Text("Boulder").font(.system(size: 17, weight: .semibold))
                Spacer()
                FlowerIconButton(symbol: "sidebar.left", help: "Hide the sidebar", action: collapse)
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 10)

            row("New chat", symbol: "plus", selected: dock.selectedTab == .chat && ai.messages(for: ai.activeProvider).isEmpty) {
                projects.currentID = nil
                ai.clear(provider: ai.activeProvider)
                dock.selectedTab = .chat
            }
            row("Search", symbol: "magnifyingglass", selected: isSearching) {
                isSearching.toggle()
                search = ""
                searchFocused = isSearching
            }
            if isSearching {
                TextField("Search your chats", text: $search).flowerField().focused($searchFocused).padding(.horizontal, 6).padding(.vertical, 3)
            }
            ForEach(Self.main) { place($0) }
            row(showsMore ? "Less" : "More", symbol: showsMore ? "chevron.up" : "ellipsis", selected: false) { showsMore.toggle() }
            if showsMore { ForEach(Self.more) { place($0) } }

            Text("Recents")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.top, 14)
                .padding(.bottom, 2)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 1) {
                    if chats.isEmpty {
                        Text(isSearching && !search.isEmpty ? "Nothing found." : "Your chats will be listed here.")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 10)
                    }
                    ForEach(chats) { chat in
                        row(chat.title, symbol: nil, selected: dock.selectedTab == .chat && ai.isOpen(chat)) {
                            ai.open(chat)
                            dock.selectedTab = .chat
                        }
                        .contextMenu { menu(for: chat) }
                    }
                }
            }
            footer
        }
        .padding(.horizontal, 8)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .frame(width: Self.width)
        .frame(maxHeight: .infinity)
        .background(FlowerStyle.side)
        .confirmationDialog("Delete every saved chat?", isPresented: $isDeleting) {
            Button("Delete all", role: .destructive) { ai.deleteAllChats() }
        }
    }

    @ViewBuilder
    private func menu(for chat: FlowbarSavedChat) -> some View {
        Menu("Move to project") {
            ForEach(projects.all) { project in Button(project.name) { projects.move(chat.id, to: project.id) } }
            if projects.project(of: chat.id) != nil {
                Divider()
                Button("No project") { projects.move(chat.id, to: nil) }
            }
        }
        Button("Delete chat", role: .destructive) { ai.delete(chat) }
        Divider()
        Button("Delete all chats…", role: .destructive) { isDeleting = true }
    }

    private var footer: some View {
        HStack(spacing: 9) {
            Text(BoulderName.first.prefix(1).uppercased())
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(FlowerStyle.accent, in: Circle())
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: BoulderName.first).font(.system(size: 12.5, weight: .medium)).lineLimit(1)
                Text(settings.configuredModelCount == 1 ? "1 AI connected" : "\(settings.configuredModelCount) AIs connected")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            FlowerIconButton(symbol: "gearshape", help: "Settings", active: dock.selectedTab == .keys) { dock.selectedTab = .keys }
        }
        .padding(.horizontal, 8)
        .padding(.top, 8)
        .overlay(alignment: .top) { FlowerStyle.stroke.frame(height: 1) }
    }

    private func place(_ tab: FlowbarSideTab) -> some View {
        row(tab.label, symbol: tab.symbol, selected: dock.selectedTab == tab) { dock.selectedTab = tab }
    }

    private func row(_ title: String, symbol: String?, selected: Bool, action: @escaping () -> Void) -> some View {
        BoulderSidebarRow(title: title, symbol: symbol, selected: selected, action: action)
    }
}

private struct BoulderSidebarRow: View {
    let title: String
    let symbol: String?
    let selected: Bool
    let action: () -> Void
    @State private var isOver = false

    var body: some View {
        Button {
            FlowerHaptics.tap()
            action()
        } label: {
            HStack(spacing: 10) {
                if let symbol { Image(systemName: symbol).font(.system(size: 13)).frame(width: 18) }
                Text(verbatim: title).font(.system(size: 13)).lineLimit(1)
                Spacer(minLength: 0)
            }
            .foregroundStyle(Color.primary.opacity(selected ? 1 : 0.82))
            .padding(.horizontal, 10)
            .padding(.vertical, 6.5)
            .background(Color.primary.opacity(selected ? 0.12 : (isOver ? 0.06 : 0)), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isOver = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

enum BoulderName {
    /// The first name of the Mac's user.
    static var first: String { NSFullUserName().split(separator: " ").first.map(String.init) ?? "You" }
}

/// An empty strip that moves the window when dragged.
struct BoulderDragArea: NSViewRepresentable {
    final class Strip: NSView {
        override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }
    func makeNSView(context: Context) -> Strip { Strip() }
    func updateNSView(_ view: Strip, context: Context) {}
}
