// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import SwiftUI

/// Projects: a list, then one with its instructions and chats.
struct BoulderProjectsView: View {
    @ObservedObject private var projects = BoulderProjects.shared
    @ObservedObject private var history = FlowbarChatHistory.shared
    @State private var openID: UUID?
    @State private var name = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let project = projects.all.first(where: { $0.id == openID }) { detail(project) } else { list }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(FlowerStyle.pad)
        }
    }

    @ViewBuilder
    private var list: some View {
        Text("Projects").font(.system(size: 22, weight: .semibold))
        Text("Keep chats about one thing together. Boulder follows a project's instructions in all of them.")
            .font(.system(size: 12.5))
            .foregroundStyle(.secondary)
        HStack(spacing: 8) {
            TextField("New project, such as Biology fair", text: $name).flowerField().onSubmit(create)
            Button("Create", action: create)
                .buttonStyle(.borderedProminent)
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 10)], spacing: 10) {
            ForEach(projects.all) { project in
                Button { openID = project.id } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Image(systemName: "folder").foregroundStyle(FlowerStyle.accent)
                        Text(verbatim: project.name).font(.system(size: 13.5, weight: .semibold)).lineLimit(1)
                        Text(project.chats.count == 1 ? "1 chat" : "\(project.chats.count) chats")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .flowerCard(padding: 14)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func create() {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        openID = projects.add(title)
        name = ""
    }

    @ViewBuilder
    private func detail(_ project: BoulderProjects.Project) -> some View {
        HStack(spacing: 8) {
            FlowerIconButton(symbol: "chevron.left", help: "All projects") { openID = nil }
            TextField("Name", text: Binding(get: { project.name }, set: { text in
                var changed = project
                changed.name = text
                projects.update(changed)
            }))
            .textFieldStyle(.plain)
            .font(.system(size: 20, weight: .semibold))
            Button("New chat here") {
                FlowbarAIService.shared.clear(provider: FlowbarAIService.shared.activeProvider)
                projects.currentID = project.id
                FlowbarSideDockController.shared.selectedTab = .chat
            }
            .buttonStyle(.borderedProminent)
            FlowerIconButton(symbol: "trash", help: "Delete the project. Its chats stay.") {
                openID = nil
                projects.remove(project.id)
            }
        }
        Text("Instructions").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
        TextEditor(text: Binding(get: { project.instructions }, set: { text in
            var changed = project
            changed.instructions = text
            projects.update(changed)
        }))
        .font(.system(size: 13))
        .scrollContentBackground(.hidden)
        .frame(height: 110)
        .flowerCard(padding: 6)
        Text("Chats").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
        let chats = history.chats.filter { project.chats.contains($0.id) }
        if chats.isEmpty {
            Text("None yet. Start one here, or right-click a chat in the list and move it.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        ForEach(chats) { chat in
            Button {
                FlowbarAIService.shared.open(chat)
                FlowbarSideDockController.shared.selectedTab = .chat
            } label: {
                HStack {
                    Text(verbatim: chat.title).font(.system(size: 13)).lineLimit(1)
                    Spacer()
                    Text(chat.date, style: .date).font(.system(size: 11)).foregroundStyle(.secondary)
                }
                .flowerCard()
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

/// Everything kept: notes, and the pathways to look up.
struct BoulderLibraryView: View {
    @AppStorage("boulder.libraryPage") private var page = 0

    var body: some View {
        VStack(spacing: 10) {
            FlowerSegments(options: [(value: 0, label: "Notes"), (value: 1, label: "Biochemical pathways")], selection: page) { page = $0 }
                .frame(maxWidth: 340)
            if page == 1 { BoulderPathwaysView() } else { BoulderNotesView() }
        }
    }
}
