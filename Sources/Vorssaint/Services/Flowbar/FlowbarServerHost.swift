// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AppKit

/// Runs the message server on this Mac for the person who owns it, so nothing
/// has to be typed in Terminal. The server stops when Boulder quits.
final class FlowbarServerHost: ObservableObject {
    static let shared = FlowbarServerHost()

    static let localAddress = "http://127.0.0.1:8787"
    private static let port = "8787"
    private static let version = 4
    private static let enabledKey = "flowbar2.hostServer"
    private static let publicKey = "flowbar2.hostPublicAddress"

    enum State { case off, starting, running }

    @Published private(set) var state = State.off
    /// The https:// address friends use, once Tailscale provides one.
    @Published private(set) var publicAddress = UserDefaults.standard.string(forKey: FlowbarServerHost.publicKey)
    @Published private(set) var problem: String?
    /// A page the owner has to visit once, to allow the public address.
    @Published private(set) var setupLink: URL?

    private var process: Process?
    /// Changes when hosting stops, so work still under way knows it is stale.
    private var generation = 0

    struct Failure: LocalizedError {
        let errorDescription: String?
    }

    private init() {
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.shutDown()
        }
    }

    /// Quitting closes the public address too, so nothing else that uses this
    /// port later can be reached through it.
    private func shutDown() {
        guard let process else { return }
        process.terminate()
        guard publicAddress != nil, let tailscale = Self.tailscale() else { return }
        let done = DispatchSemaphore(value: 0)
        let off = Process()
        off.executableURL = tailscale
        off.arguments = ["funnel", "--https=443", "off"]
        off.environment = Self.environment
        off.standardOutput = FileHandle.nullDevice
        off.standardError = FileHandle.nullDevice
        off.terminationHandler = { _ in done.signal() }
        guard (try? off.run()) != nil else { return }
        _ = done.wait(timeout: .now() + 2)
    }

    /// Tailscale's app is also its command line tool, and opens a window
    /// unless it is told which one is wanted.
    private static var environment: [String: String] {
        var values = ProcessInfo.processInfo.environment
        values["TAILSCALE_BE_CLI"] = "1"
        return values
    }

    var isEnabled: Bool { UserDefaults.standard.bool(forKey: Self.enabledKey) }

    func startIfEnabled() {
        guard isEnabled else { return }
        Task { @MainActor in
            do { try await start() } catch { problem = error.localizedDescription }
        }
    }

    /// Starts the server and returns the owner's access token.
    @MainActor
    func becomeOwner(named name: String) async throws -> String {
        try await start()
        let output = try await Self.run(try Self.python(), [try Self.script().path, "owner", name], seconds: 20)
        guard output.status == 0,
              let line = output.text.split(separator: "\n").last(where: { $0.hasPrefix("{") }),
              let reply = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
              let token = reply["token"] as? String else {
            throw Failure(errorDescription: output.text.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        UserDefaults.standard.set(true, forKey: Self.enabledKey)
        return token
    }

    @MainActor
    func start() async throws {
        guard state != .starting else { return }
        problem = nil
        state = .starting
        do {
            var answered = try await Self.answers()
            if answered, process == nil {
                // It may be left over from a crash and about to end by itself.
                try await Task.sleep(nanoseconds: 2_500_000_000)
                answered = try await Self.answers()
            }
            if !answered { try await launch() }
            state = .running
        } catch {
            state = .off
            throw error
        }
        await connectToInternet()
    }

    /// Stops the server and takes the public address down.
    func stop() {
        UserDefaults.standard.set(false, forKey: Self.enabledKey)
        generation += 1
        let running = process
        process = nil
        running?.terminate()
        state = .off
        problem = nil
        setupLink = nil
        setPublic(nil)
        guard let tailscale = Self.tailscale() else { return }
        Task { _ = try? await Self.run(tailscale, ["funnel", "--https=443", "off"], seconds: 15) }
    }

    @MainActor
    private func launch() async throws {
        let child = Process()
        child.executableURL = try Self.python()
        child.arguments = [try Self.script().path, "serve", "--port", Self.port, "--with-parent"]
        child.standardOutput = FileHandle.nullDevice
        child.standardError = FileHandle.nullDevice
        child.terminationHandler = { [weak self] ended in
            DispatchQueue.main.async {
                guard let self, self.process === ended else { return }
                self.process = nil
                self.state = .off
                self.problem = "The message server stopped. Press Try again to restart it."
            }
        }
        try child.run()
        process = child
        for _ in 0..<25 {
            try await Task.sleep(nanoseconds: 200_000_000)
            if try await Self.answers() { return }
        }
        child.terminate()
        throw Failure(errorDescription: "The message server did not start.")
    }

    /// True when a current Boulder server answers here, false when nothing does.
    private static func answers() async throws -> Bool {
        guard let url = URL(string: localAddress + "/v1/hello") else { return false }
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 3)
        guard let (data, _) = try? await URLSession.shared.data(for: request) else { return false }
        let reply = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        if let found = reply?["flower"] as? Int, found >= version { return true }
        throw Failure(errorDescription: "An older message server is still running. Close the Terminal window it runs in, then try again.")
    }

    /// Zips this copy of Boulder into Downloads, to hand to a friend.
    @MainActor
    func packForFriend() async {
        guard FlowbarServerClient.Home.current != nil else {
            problem = "Build Boulder once more first, so friends' copies can find your server."
            return
        }
        let folder = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory())
        let file = folder.appendingPathComponent("Boulder for friends.zip")
        let result = try? await Self.run(URL(fileURLWithPath: "/usr/bin/ditto"),
                                         ["-c", "-k", "--keepParent", Bundle.main.bundlePath, file.path], seconds: 120)
        if result?.status == 0 {
            NSWorkspace.shared.activateFileViewerSelecting([file])
        } else {
            problem = "Boulder could not be copied to Downloads."
        }
    }

    // MARK: - Reaching friends

    /// Tailscale Funnel gives this Mac an https:// address. Without it the
    /// server works on this Mac only.
    @MainActor
    func connectToInternet() async {
        setupLink = nil
        let current = generation
        guard let tailscale = Self.tailscale() else {
            setPublic(nil)
            problem = "Friends cannot reach you yet. Install Tailscale from tailscale.com and sign in."
            return
        }
        let status = try? await Self.run(tailscale, ["status", "--json"], seconds: 10)
        guard current == generation else { return }
        guard let status,
              let reply = try? JSONSerialization.jsonObject(with: Data(status.text.utf8)) as? [String: Any],
              let me = reply["Self"] as? [String: Any],
              let name = me["DNSName"] as? String, !name.isEmpty,
              reply["BackendState"] as? String == "Running" else {
            problem = "Friends cannot reach you yet. Open Tailscale and connect."
            return
        }
        guard let funnel = try? await Self.run(tailscale, ["funnel", "--bg", Self.port], seconds: 15) else {
            problem = "Tailscale could not be started."
            return
        }
        guard current == generation else {
            _ = try? await Self.run(tailscale, ["funnel", "--https=443", "off"], seconds: 15)
            return
        }
        guard funnel.status == 0 else {
            let words = funnel.text.split(whereSeparator: \.isWhitespace).map(String.init)
            setupLink = words.first(where: { $0.hasPrefix("https://login.tailscale.com/") }).flatMap(URL.init(string:))
            problem = setupLink == nil
                ? "Tailscale could not share the server: \(funnel.text.prefix(200))"
                : "Allow Funnel once in Tailscale, then press Try again."
            return
        }
        problem = nil
        setPublic("https://" + name.trimmingCharacters(in: CharacterSet(charactersIn: ".")))
    }

    private func setPublic(_ address: String?) {
        publicAddress = address
        UserDefaults.standard.set(address, forKey: Self.publicKey)
    }

    // MARK: - Programs

    private static func script() throws -> URL {
        guard let url = Bundle.main.url(forResource: "flower_server", withExtension: "py") else {
            throw Failure(errorDescription: "This copy of Boulder has no message server in it.")
        }
        return url
    }

    /// The system's own /usr/bin/python3 only opens an installer when the
    /// developer tools are missing, so the real ones are looked for.
    private static func python() throws -> URL {
        let places = ["/Library/Developer/CommandLineTools/usr/bin/python3", "/opt/homebrew/bin/python3",
                      "/usr/local/bin/python3", "/Applications/Xcode.app/Contents/Developer/usr/bin/python3"]
        guard let path = places.first(where: FileManager.default.isExecutableFile(atPath:)) else {
            throw Failure(errorDescription: "Running a server needs Python. Enter xcode-select --install in Terminal, then try again.")
        }
        return URL(fileURLWithPath: path)
    }

    private static func tailscale() -> URL? {
        ["/usr/local/bin/tailscale", "/opt/homebrew/bin/tailscale",
         "/Applications/Tailscale.app/Contents/MacOS/Tailscale"]
            .first(where: FileManager.default.isExecutableFile(atPath:))
            .map { URL(fileURLWithPath: $0) }
    }

    /// Runs a short command and collects what it prints, giving up in time.
    private static func run(_ program: URL, _ arguments: [String], seconds: Double) async throws -> (status: Int32, text: String) {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                let pipe = Pipe()
                process.executableURL = program
                process.arguments = arguments
                process.standardOutput = pipe
                process.standardError = pipe
                process.standardInput = FileHandle.nullDevice
                process.environment = environment
                do {
                    try process.run()
                } catch {
                    continuation.resume(throwing: error)
                    return
                }
                let limit = DispatchWorkItem { if process.isRunning { process.terminate() } }
                DispatchQueue.global().asyncAfter(deadline: .now() + seconds, execute: limit)
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                limit.cancel()
                continuation.resume(returning: (process.terminationStatus, String(decoding: data, as: UTF8.self)))
            }
        }
    }
}
