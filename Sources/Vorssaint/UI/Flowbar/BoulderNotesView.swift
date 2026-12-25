// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import SwiftUI

struct BoulderNotesView: View {
    @ObservedObject private var store = BoulderNotes.shared
    @ObservedObject private var ai = FlowbarAIService.shared
    @State private var open: BoulderNote?
    @State private var search = ""

    private var notes: [BoulderNote] {
        let words = search.trimmingCharacters(in: .whitespaces)
        guard !words.isEmpty else { return store.notes }
        return store.notes.filter {
            $0.title.localizedCaseInsensitiveContains(words) || $0.text.localizedCaseInsensitiveContains(words)
        }
    }

    var body: some View {
        Group {
            if open != nil { editor } else { list }
        }
        .padding(.horizontal, FlowerStyle.pad)
        .padding(.bottom, 10)
        .onDisappear { store.write() }
    }

    private var list: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                TextField("Search notes", text: $search).flowerField()
                Button("New note") {
                    let id = store.add(title: "", text: "")
                    open = store.notes.first { $0.id == id }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
            ScrollView {
                LazyVStack(spacing: 8) {
                    if notes.isEmpty {
                        VStack(spacing: 8) {
                            FlowerBotFace(size: 70)
                            Text(search.isEmpty ? "No notes yet" : "Nothing found")
                                .font(.system(size: 13, weight: .semibold))
                            if search.isEmpty {
                                Text("Write one, or press the note button under an answer in the chat.")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                            }
                        }
                        .padding(.top, 60)
                    }
                    ForEach(notes) { note in
                        Button { open = note } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(verbatim: note.title.isEmpty ? "Untitled" : note.title)
                                    .font(.system(size: 12, weight: .semibold))
                                    .lineLimit(1)
                                Text(verbatim: note.text)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .flowerCard()
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .contextMenu { Button("Delete note", role: .destructive) { store.remove(note.id) } }
                    }
                }
            }
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                FlowerIconButton(symbol: "chevron.left", help: "All notes") {
                    store.write()
                    open = nil
                }
                TextField("Title", text: field(\.title))
                    .textFieldStyle(.plain)
                    .font(.system(size: 15, weight: .semibold))
                FlowerIconButton(symbol: "trash", help: "Delete this note") {
                    if let open { store.remove(open.id) }
                    open = nil
                }
            }
            TextEditor(text: field(\.text))
                .font(.system(size: 13))
                .scrollContentBackground(.hidden)
                .flowerCard(padding: 6)
            HStack(spacing: 6) {
                ask("Summarize", "Note Maker", "Summarize this note.")
                ask("Quiz me", "Exam Coach", "Quiz me on this note, one question at a time.")
                ask("Flashcards", "Note Maker", "Make flashcards from this note.")
                Spacer()
            }
            .controlSize(.small)
            .disabled(ai.isBusy || (open?.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true))
        }
    }

    private func field(_ part: WritableKeyPath<BoulderNote, String>) -> Binding<String> {
        Binding(get: { open?[keyPath: part] ?? "" }, set: { text in
            guard var note = open else { return }
            note[keyPath: part] = text
            open = note
            store.update(note)
        })
    }

    private func ask(_ title: String, _ agent: String, _ request: String) -> some View {
        Button(title) {
            guard let open else { return }
            store.write()
            FlowbarAIService.shared.begin(agent, asking: request + "\n\n" + open.title + "\n" + open.text)
            FlowbarSideDockController.shared.selectedTab = .chat
        }
    }
}
