// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AppKit
import UniformTypeIdentifiers

/// A question with the answer the user wants their own AI to give.
struct FlowbarTrainingExample: Identifiable, Codable, Equatable {
    var id = UUID()
    var question: String
    var answer: String
    /// The tutor it was taught to. Nil counts for all of them.
    var tutor: String?
    /// The model whose answer was corrected.
    var provider: String?

    /// Corrections of a company's model stay out of training files, because
    /// those companies limit training other models on their output.
    var isExportable: Bool {
        provider.flatMap(FlowbarAIProvider.init(rawValue:))?.isOwn ?? true
    }
}

/// Corrections the user has taught. The newest ones for a tutor go along with
/// every question to it, whichever model answers.
final class FlowbarTraining: ObservableObject {
    static let shared = FlowbarTraining()

    private static let key = "flowbar2.trainingExamples"
    /// Small models lose the question when too much comes before it.
    private static let sentWithQuestions = 4

    @Published private(set) var examples: [FlowbarTrainingExample] {
        didSet {
            if let data = try? JSONEncoder().encode(examples) {
                UserDefaults.standard.set(data, forKey: Self.key)
            }
        }
    }

    private init() {
        let data = UserDefaults.standard.data(forKey: Self.key) ?? Data()
        examples = (try? JSONDecoder().decode([FlowbarTrainingExample].self, from: data)) ?? []
    }

    var exportable: [FlowbarTrainingExample] { examples.filter(\.isExportable) }

    func recent(for tutor: String) -> [FlowbarTrainingExample] {
        Array(examples.filter { $0.tutor == nil || $0.tutor == tutor }.suffix(Self.sentWithQuestions))
    }

    func add(question: String, answer: String, tutor: String?, provider: String?) {
        let question = question.trimmingCharacters(in: .whitespacesAndNewlines)
        let answer = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !answer.isEmpty else { return }
        // A corrected answer replaces the earlier one.
        examples = examples.filter { $0.question != question || $0.tutor != tutor }
            + [FlowbarTrainingExample(question: question, answer: answer, tutor: tutor, provider: provider)]
    }

    func remove(_ id: UUID) {
        examples.removeAll { $0.id == id }
    }

    /// One chat per line, the layout common fine-tuning tools read.
    func export() {
        let lines: [String] = exportable.compactMap { example in
            let row: [String: Any] = ["messages": [
                ["role": "user", "content": example.question],
                ["role": "assistant", "content": example.answer]
            ]]
            guard let data = try? JSONSerialization.data(withJSONObject: row, options: [.sortedKeys]) else { return nil }
            return String(decoding: data, as: UTF8.self)
        }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "flower-training.jsonl"
        panel.allowedContentTypes = [UTType(filenameExtension: "jsonl") ?? .plainText]
        panel.level = FlowbarDimmingController.panelLevel
        NSApp.activate(ignoringOtherApps: true)
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                try Data((lines.joined(separator: "\n") + "\n").utf8).write(to: url, options: .atomic)
            } catch {
                NSSound.beep()
            }
        }
    }
}
