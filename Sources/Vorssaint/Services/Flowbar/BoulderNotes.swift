// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import Foundation

struct BoulderNote: Identifiable, Codable, Equatable {
    var id = UUID()
    var title: String
    var text: String
    var date = Date()
}

/// The user's notes, kept in a file on this Mac.
final class BoulderNotes: ObservableObject {
    static let shared = BoulderNotes()

    @Published private(set) var notes: [BoulderNote] = []

    private let url: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        let directory = base.appendingPathComponent("Flowbar2", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent("notes.json")
    }()
    private var saving: DispatchWorkItem?

    private init() {
        guard let data = try? Data(contentsOf: url) else { return }
        if let saved = try? JSONDecoder().decode([BoulderNote].self, from: data) {
            notes = saved
        } else {
            // Unreadable, so it is kept aside rather than written over.
            try? FileManager.default.moveItem(at: url, to: url.appendingPathExtension("damaged-\(Int(Date().timeIntervalSince1970))"))
        }
    }

    @discardableResult
    func add(title: String, text: String) -> UUID {
        let note = BoulderNote(title: title, text: text)
        notes.insert(note, at: 0)
        write()
        return note.id
    }

    func update(_ note: BoulderNote) {
        guard let index = notes.firstIndex(where: { $0.id == note.id }), notes[index] != note else { return }
        notes[index] = note
        notes[index].date = Date()
        // Not on every key press.
        saving?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.write() }
        saving = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    func remove(_ id: UUID) {
        notes.removeAll { $0.id == id }
        write()
    }

    func write() {
        saving?.cancel()
        saving = nil
        guard let data = try? JSONEncoder().encode(notes) else { return }
        try? data.write(to: url, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}
