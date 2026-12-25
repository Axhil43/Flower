// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AppKit
import Foundation
import Vision

/// What answers as Boulder AI on this Mac.
enum FlowerLocalEngine: String, CaseIterable {
    /// Whichever AI is connected, with nothing to download.
    case online
    /// Boulder's own trained adapter on a small Qwen model.
    case trained
    /// Any model in Ollama.
    case ollama

    var label: String {
        switch self {
        case .online: return "No download"
        case .trained: return "My trained AI"
        case .ollama: return "Ollama"
        }
    }
}

/// Sets up, trains and runs the AI that lives on this Mac.
final class FlowerLocalAI: ObservableObject {
    static let shared = FlowerLocalAI()

    struct Failure: LocalizedError {
        let errorDescription: String?
    }

    /// What is happening now, such as "Downloading… 40%". Nil when idle.
    @Published private(set) var step: String?
    @Published private(set) var problem: String?
    @Published private(set) var needsOllama = false
    @Published private(set) var isReady = FlowerLocalAI.isInstalled

    static let ollamaServer = "http://127.0.0.1:11434"
    static let suggestedModels = ["llama3.2:3b", "gemma3:4b", "qwen3:4b"]
    private static let port = "11435"
    /// Enough for a small set of examples, and a few minutes on a laptop.
    private static let trainingSteps = 200

    private var server: Process?
    private var job: Process?
    private var stopTimer: Timer?
    private var isCancelled = false

    private init() {
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.cancel()
            self?.server?.terminate()
        }
    }

    // MARK: - Places

    private static var root: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Flower/FlowerModel", isDirectory: true)
    }
    private static var shipped: URL? { Bundle.main.resourceURL?.appendingPathComponent("FlowerModel", isDirectory: true) }
    private static var python: URL { root.appendingPathComponent("runtime/bin/python") }
    private static var base: URL { root.appendingPathComponent("models/base", isDirectory: true) }
    /// The user's own training, if there is any, otherwise the one that came with Boulder.
    private static var trainedAdapter: URL { root.appendingPathComponent("adapters-mine", isDirectory: true) }
    private static var adapter: URL {
        if hasWeights(trainedAdapter) { return trainedAdapter }
        return root.appendingPathComponent("adapters", isDirectory: true)
    }

    private static func hasWeights(_ folder: URL) -> Bool {
        FileManager.default.fileExists(atPath: folder.appendingPathComponent("adapters.safetensors").path)
    }

    private static var isInstalled: Bool {
        FileManager.default.isExecutableFile(atPath: python.path)
            && FileManager.default.fileExists(atPath: root.appendingPathComponent("ready").path)
            && hasWeights(adapter)
    }

    var hasOwnTraining: Bool { Self.hasWeights(Self.trainedAdapter) }

    // MARK: - The trained model

    /// Downloads what the trained model needs, about 2 GB in all.
    @MainActor
    func setUpTrained() async {
        await run("Getting ready…") {
            #if !arch(arm64)
            throw Failure(errorDescription: "The trained model needs a Mac with Apple silicon. Use Ollama instead.")
            #else
            guard let shipped = Self.shipped,
                  FileManager.default.fileExists(atPath: shipped.appendingPathComponent("setup.sh").path) else {
                throw Failure(errorDescription: "This copy of Boulder came without its model. Build it again.")
            }
            let home = URL(fileURLWithPath: NSHomeDirectory())
            let free = try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
                .volumeAvailableCapacityForImportantUsage
            if let free, free < 5_000_000_000 {
                throw Failure(errorDescription: "This needs 5 GB of free space, and your Mac has less. Empty the Trash or delete something large, then try again.")
            }
            try await self.work("/bin/bash", [shipped.appendingPathComponent("setup.sh").path, Self.root.path]) { line in
                line.hasPrefix("STEP ") ? String(line.dropFirst(5)) : nil
            }
            self.isReady = Self.isInstalled
            guard self.isReady else { throw Failure(errorDescription: "The setup did not finish. Try again.") }
            self.choose(.trained)
            #endif
        }
    }

    /// Trains Boulder again on its own examples plus everything it was taught.
    @MainActor
    func train() async {
        await run("Preparing your examples…") {
            guard Self.isInstalled, let shipped = Self.shipped else {
                throw Failure(errorDescription: "Set up the trained model first.")
            }
            let files = FileManager.default
            let data = Self.root.appendingPathComponent("training", isDirectory: true)
            let fresh = Self.root.appendingPathComponent("adapters-new", isDirectory: true)
            try? files.removeItem(at: data)
            try? files.removeItem(at: fresh)
            try files.createDirectory(at: data, withIntermediateDirectories: true)

            var lines = try String(contentsOf: shipped.appendingPathComponent("data/train.jsonl"), encoding: .utf8)
                .split(separator: "\n").map(String.init)
            for example in FlowbarTraining.shared.exportable {
                let row: [String: Any] = ["messages": [
                    ["role": "system", "content": "You are Flower, a clear and helpful study assistant."],
                    ["role": "user", "content": example.question],
                    ["role": "assistant", "content": example.answer]
                ]]
                let line = String(decoding: try JSONSerialization.data(withJSONObject: row), as: UTF8.self)
                // Taught answers count more than the examples Boulder came with.
                lines += [line, line, line]
            }
            try Data((lines.joined(separator: "\n") + "\n").utf8).write(to: data.appendingPathComponent("train.jsonl"))
            try files.copyItem(at: shipped.appendingPathComponent("data/valid.jsonl"),
                               to: data.appendingPathComponent("valid.jsonl"))

            // The running model would compete for memory.
            self.stopServer()
            try await self.work(Self.python.path, [
                "-m", "mlx_lm", "lora", "--model", Self.base.path, "--train", "--data", data.path,
                "--adapter-path", fresh.path, "--iters", String(Self.trainingSteps), "--batch-size", "2",
                "--num-layers", "8", "--learning-rate", "1e-5", "--max-seq-length", "1024",
                "--mask-prompt", "--steps-per-eval", "100", "--save-every", "1000"
            ]) { line in
                // A row of its progress table: the step, then the loss.
                guard line.range(of: "^\\s+[0-9]+\\s+(val|[0-9]+\\.[0-9]+)", options: .regularExpression) != nil,
                      let done = line.split(separator: " ").first.flatMap({ Int($0) }) else { return nil }
                return "Training… \(min(done * 100 / Self.trainingSteps, 100))%"
            }
            guard Self.hasWeights(fresh) else { throw Failure(errorDescription: "Training ended without a result.") }
            try? files.removeItem(at: Self.trainedAdapter)
            try files.moveItem(at: fresh, to: Self.trainedAdapter)
            try? files.removeItem(at: data)
            self.choose(.trained)
        }
    }

    /// Goes back to the training that came with Boulder.
    @MainActor
    func forgetTraining() {
        guard step == nil else { return }
        stopServer()
        try? FileManager.default.removeItem(at: Self.trainedAdapter)
        objectWillChange.send()
    }

    func cancel() {
        pull?.cancel()
        guard let job, job.isRunning else { return }
        isCancelled = true
        // The setup script waits for the program it started, so that goes first.
        let children = Process()
        children.executableURL = URL(fileURLWithPath: "/usr/bin/pkill")
        children.arguments = ["-P", String(job.processIdentifier)]
        if (try? children.run()) != nil { children.waitUntilExit() }
        job.terminate()
    }

    /// Starts the trained model if needed and returns its address.
    @MainActor
    func trainedAddress() async throws -> String {
        guard Self.isInstalled else {
            throw Failure(errorDescription: "Boulder AI is not set up yet. Open Settings and press Set up.")
        }
        guard step == nil else { throw Failure(errorDescription: "Boulder is still training. Ask again when it is done.") }
        stopTimer?.invalidate()
        // Frees about a gigabyte of memory once nobody has asked for a while.
        stopTimer = Timer.scheduledTimer(withTimeInterval: 1200, repeats: false) { [weak self] _ in self?.stopServer() }

        let address = "http://127.0.0.1:\(Self.port)/v1"
        if server?.isRunning != true {
            // Left over from a Boulder that did not quit normally.
            let sweep = Process()
            sweep.executableURL = URL(fileURLWithPath: "/usr/bin/pkill")
            sweep.arguments = ["-f", "mlx_lm server .*--port \(Self.port)"]
            if (try? sweep.run()) != nil { sweep.waitUntilExit() }

            let process = Process()
            process.executableURL = Self.python
            process.arguments = ["-m", "mlx_lm", "server", "--model", Self.base.path, "--adapter-path", Self.adapter.path,
                                 "--host", "127.0.0.1", "--port", Self.port, "--max-tokens", "1024"]
            process.environment = Self.environment
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try process.run()
            server = process
        }
        guard let check = URL(string: "http://127.0.0.1:\(Self.port)/health") else { throw FlowbarAIError.invalidProvider }
        for _ in 0..<240 {
            guard server?.isRunning == true else {
                throw Failure(errorDescription: "Boulder's model could not start. Press Set up again in Settings.")
            }
            if let (_, response) = try? await URLSession.shared.data(from: check),
               (response as? HTTPURLResponse)?.statusCode == 200 { return address }
            try await Task.sleep(nanoseconds: 500_000_000)
        }
        stopServer()
        throw Failure(errorDescription: "Boulder's model took too long to start. Try again.")
    }

    private func stopServer() {
        if server?.isRunning == true { server?.terminate() }
        server = nil
    }

    // MARK: - Ollama

    private var pull: Task<Void, Error>?

    /// Starts Ollama if it is installed and downloads a model.
    @MainActor
    func setUpOllama(model: String) async {
        let name = model.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        needsOllama = false
        await run("Looking for Ollama…") {
            if await !Self.ollamaAnswers() {
                guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.electron.ollama") else {
                    self.needsOllama = true
                    throw Failure(errorDescription: "Install Ollama first, open it once, then press this again.")
                }
                let quietly = NSWorkspace.OpenConfiguration()
                quietly.activates = false
                _ = try await NSWorkspace.shared.openApplication(at: app, configuration: quietly)
                var tries = 0
                while await !Self.ollamaAnswers() {
                    tries += 1
                    guard tries < 30 else { throw Failure(errorDescription: "Ollama did not start. Open it yourself, then try again.") }
                    try await Task.sleep(nanoseconds: 1_000_000_000)
                }
            }
            let download = Task { try await self.download(name) }
            self.pull = download
            defer { self.pull = nil }
            try await download.value
            FlowbarSettings.shared.localModel = name
            self.choose(.ollama)
        }
    }

    private static func ollamaAnswers() async -> Bool {
        guard let url = URL(string: ollamaServer + "/api/version") else { return false }
        let request = URLRequest(url: url, timeoutInterval: 3)
        guard let (_, response) = try? await URLSession.shared.data(for: request) else { return false }
        return (response as? HTTPURLResponse)?.statusCode == 200
    }

    @MainActor
    private func download(_ model: String) async throws {
        guard let url = URL(string: Self.ollamaServer + "/api/pull") else { return }
        var request = URLRequest(url: url, timeoutInterval: 600)
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: ["model": model])
        let (bytes, _) = try await URLSession.shared.bytes(for: request)
        var finished = false
        for try await line in bytes.lines {
            guard let event = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] else { continue }
            if let error = event["error"] as? String { throw Failure(errorDescription: "Ollama: \(error)") }
            if event["status"] as? String == "success" { finished = true }
            if let total = event["total"] as? Double, total > 0 {
                let done = event["completed"] as? Double ?? 0
                show("Downloading \(model)… \(Int(done / total * 100))%")
            }
        }
        guard finished else { throw Failure(errorDescription: "The download stopped early. Press it again to carry on.") }
    }

    // MARK: - Pictures

    /// The trained model reads only text, so it gets the words in a picture.
    static func words(in picture: String) async -> String {
        guard let data = Data(base64Encoded: picture) else { return "" }
        return await Task.detached {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            guard (try? VNImageRequestHandler(data: data, options: [:]).perform([request])) != nil else { return "" }
            let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
            return String(lines.joined(separator: "\n").prefix(6000))
        }.value
    }

    // MARK: - Running one job at a time

    private func choose(_ engine: FlowerLocalEngine) {
        let settings = FlowbarSettings.shared
        settings.localEngine = engine
        settings.localEnabled = true
        FlowbarAIService.shared.activeProvider = .local
    }

    private func show(_ text: String) {
        if step != text { step = text }
    }

    @MainActor
    private func run(_ first: String, _ body: @MainActor () async throws -> Void) async {
        guard step == nil else { return }
        step = first
        problem = nil
        isCancelled = false
        do {
            try await body()
        } catch is CancellationError {
            problem = "Stopped."
        } catch let error as URLError where error.code == .cancelled {
            problem = "Stopped."
        } catch {
            problem = error.localizedDescription
        }
        step = nil
    }

    private static var environment: [String: String] {
        var values = ProcessInfo.processInfo.environment
        values["PYTHONUNBUFFERED"] = "1"
        values["NO_COLOR"] = "1"
        values["COLUMNS"] = "200"
        // Nothing about this Mac is reported to the model library.
        values["HF_HUB_DISABLE_TELEMETRY"] = "1"
        return values
    }

    /// Runs a program and shows its progress. `progress` turns a line of its
    /// output into something to show, or nil.
    @MainActor
    private func work(_ program: String, _ arguments: [String], progress: @escaping (String) -> String?) async throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: program)
        process.arguments = arguments
        process.environment = Self.environment
        let output = Pipe()
        process.standardOutput = output
        process.standardError = output
        try process.run()
        job = process
        defer { job = nil }

        var last = ""
        for try await raw in output.fileHandleForReading.bytes.lines {
            // Without the codes that make text bold in a terminal.
            let line = raw.replacingOccurrences(of: "\u{1B}\\[[0-9;?]*[A-Za-z]", with: "", options: .regularExpression)
            if let text = progress(line) {
                show(text)
            } else if !line.trimmingCharacters(in: .whitespaces).isEmpty {
                last = line
            }
        }
        // The output has ended, so this is a matter of moments.
        while process.isRunning { try await Task.sleep(nanoseconds: 50_000_000) }
        if isCancelled || process.terminationReason == .uncaughtSignal { throw CancellationError() }
        guard process.terminationStatus == 0 else {
            throw Failure(errorDescription: "That did not work: \(last.prefix(240))")
        }
    }
}
