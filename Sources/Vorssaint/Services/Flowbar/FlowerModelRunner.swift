// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import AppKit

/// Starts the optional local MLX runtime only when the user asks Flower a question.
@MainActor
final class FlowerModelRunner {
    static let shared = FlowerModelRunner()
    private var process: Process?
    private let port = 11435
    private var terminationObserver: NSObjectProtocol?

    private init() {
        terminationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { FlowerModelRunner.shared.stop() }
        }
    }

    nonisolated static var defaultRoot: String {
        let app = Bundle.main.bundleURL
        let project = app.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let candidate = project.appendingPathComponent("FlowerModel", isDirectory: true)
        if FileManager.default.fileExists(atPath: candidate.appendingPathComponent("data").path) {
            return candidate.path
        }
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Flower/FlowerModel", isDirectory: true).path
    }

    nonisolated static func isReady(root: String) -> Bool {
        let directory = URL(fileURLWithPath: root, isDirectory: true)
        return FileManager.default.isExecutableFile(atPath: directory.appendingPathComponent("runtime/bin/python").path) &&
            FileManager.default.fileExists(atPath: directory.appendingPathComponent("models/base/config.json").path) &&
            FileManager.default.fileExists(atPath: directory.appendingPathComponent("adapters/adapters.safetensors").path)
    }

    func endpoint(root: String) async throws -> (URL, String) {
        guard Self.isReady(root: root) else {
            throw FlowbarAIError.badResponse("Flower's local model is not installed. See FlowerModel/README.md or choose Apple Intelligence in API settings.")
        }
        let directory = URL(fileURLWithPath: root, isDirectory: true)
        let model = directory.appendingPathComponent("models/base").path
        let url = URL(string: "http://127.0.0.1:\(port)/v1/chat/completions")!
        if process?.isRunning != true {
            let task = Process()
            task.executableURL = directory.appendingPathComponent("runtime/bin/python")
            task.arguments = ["-m", "mlx_lm.server", "--model", model,
                              "--adapter-path", directory.appendingPathComponent("adapters").path,
                              "--host", "127.0.0.1", "--port", String(port)]
            task.standardOutput = FileHandle.nullDevice
            task.standardError = FileHandle.nullDevice
            try task.run()
            process = task
        }
        let health = URL(string: "http://127.0.0.1:\(port)/v1/models")!
        for _ in 0..<120 {
            guard process?.isRunning == true else {
                throw FlowbarAIError.badResponse("The Flower model runtime stopped. Check the setup instructions.")
            }
            if let (_, response) = try? await URLSession.shared.data(from: health),
               let http = response as? HTTPURLResponse, http.statusCode == 200 {
                return (url, model)
            }
            try await Task.sleep(nanoseconds: 1_000_000_000)
        }
        stop()
        throw FlowbarAIError.badResponse("The Flower model took too long to start.")
    }

    func stop() {
        if let process, process.isRunning { process.terminate() }
        process = nil
    }
}
