// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import Foundation

/// Chats that belong together, with instructions every answer in them follows.
final class BoulderProjects: ObservableObject {
    static let shared = BoulderProjects()

    struct Project: Identifiable, Codable, Equatable {
        var id = UUID()
        var name: String
        var instructions = ""
        var chats: [UUID] = []
    }

    @Published private(set) var all: [Project] = []
    /// New chats go here. Nil keeps them outside of projects.
    @Published var currentID: UUID?

    private static let key = "boulder.projects"

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.key), let saved = try? JSONDecoder().decode([Project].self, from: data) {
            all = saved
        }
    }

    var current: Project? { all.first { $0.id == currentID } }

    func project(of chat: UUID) -> Project? { all.first { $0.chats.contains(chat) } }

    @discardableResult
    func add(_ name: String) -> UUID {
        let project = Project(name: name)
        all.insert(project, at: 0)
        save()
        return project.id
    }

    func update(_ project: Project) {
        guard let index = all.firstIndex(where: { $0.id == project.id }) else { return }
        all[index] = project
        save()
    }

    /// Its chats stay in the list of recent ones.
    func remove(_ id: UUID) {
        all.removeAll { $0.id == id }
        if currentID == id { currentID = nil }
        save()
    }

    /// Files a chat under a project, or under none.
    func move(_ chat: UUID, to id: UUID?) {
        for index in all.indices { all[index].chats.removeAll { $0 == chat } }
        if let index = all.firstIndex(where: { $0.id == id }) { all[index].chats.insert(chat, at: 0) }
        save()
    }

    private func save() { UserDefaults.standard.set(try? JSONEncoder().encode(all), forKey: Self.key) }
}
