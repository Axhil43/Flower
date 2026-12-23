// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AppKit
import CryptoKit
import LocalAuthentication

enum FlowbarServerMode: String, CaseIterable {
    /// Notes kept on this Mac, encrypted.
    case local
    /// A shared Flower server that the developer controls.
    case team
}

/// The chat server behind the Team tab. It opens only after Touch ID or the
/// Mac password, and locks itself on sleep, on screen lock, and after the panel
/// has been closed for a while. Every member of this class is used on the main
/// thread.
final class FlowbarDCServerStore: ObservableObject {
    static let shared = FlowbarDCServerStore()

    private static let modeKey = "flowbar2.serverMode"
    private static let urlKey = "flowbar2.serverURL"
    private static let tokenKey = "flowbar2.serverToken"
    private static let cipherKey = "flowbar2.serverCipherKey"
    private static let idleLockDelay: TimeInterval = 300

    @Published private(set) var isUnlocked = false
    @Published private(set) var channels: [FlowbarDCChannel] = []
    @Published private(set) var messages: [FlowbarDCMessage] = []
    @Published var selectedChannelId = "research-and-dev"
    @Published private(set) var notice: String?
    /// Kept apart from `notice`, so the background refresh cannot clear it.
    @Published private(set) var sendError: String?
    /// Text of a message that did not reach the server.
    @Published var unsentText: String?
    @Published private(set) var mode: FlowbarServerMode
    /// Team mode only: "none", "pending", "approved" or "revoked".
    @Published private(set) var membership = "none"
    @Published private(set) var serverAddress: String

    private var key: SymmetricKey?
    private var attachmentCache: [UUID: String] = [:]
    private var token = ""
    private var idleTimer: Timer?
    private var authContext: LAContext?
    private var afterUnlock: [() -> Void] = []
    /// Bumped on every lock or mode change, so late network replies are dropped.
    private var session = 0

    private struct Snapshot: Codable {
        var channels: [FlowbarDCChannel]
        var messages: [FlowbarDCMessage]
    }

    private var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        let directory = base.appendingPathComponent("Flowbar2", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private var sealedURL: URL { directory.appendingPathComponent("dc-server.enc") }
    private var plainURL: URL { directory.appendingPathComponent("dc-server.json") }

    private init() {
        let defaults = UserDefaults.standard
        mode = FlowbarServerMode(rawValue: defaults.string(forKey: Self.modeKey) ?? "") ?? .local
        serverAddress = defaults.string(forKey: Self.urlKey) ?? ""

        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification,
                     NSWorkspace.screensDidSleepNotification,
                     NSWorkspace.sessionDidResignActiveNotification] {
            workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.lock()
            }
        }
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main
        ) { [weak self] _ in
            self?.lock()
        }
    }

    var selectedChannel: FlowbarDCChannel {
        channels.first(where: { $0.id == selectedChannelId })
            ?? channels.first
            ?? FlowbarDCChannel.defaults[0]
    }

    func messages(in channelId: String, search: String = "") -> [FlowbarDCMessage] {
        let base = messages.filter { $0.channelId == channelId }
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return base }
        return base.filter {
            $0.text.lowercased().contains(query) || $0.author.lowercased().contains(query)
        }
    }

    // MARK: - Lock

    func unlock(then action: (() -> Void)? = nil) {
        if isUnlocked {
            action?()
            return
        }
        if let action { afterUnlock.append(action) }
        guard authContext == nil else { return }

        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            afterUnlock.removeAll()
            notice = "Set a password on this Mac to use the chat server."
            return
        }
        authContext = context
        let requested = session
        context.evaluatePolicy(.deviceOwnerAuthentication,
                               localizedReason: "open the Flower chat server") { [weak self] success, _ in
            DispatchQueue.main.async {
                // A lock while the prompt was up has already cancelled this request.
                guard let self, self.authContext === context, requested == self.session else { return }
                self.authContext = nil
                let waiting = self.afterUnlock
                self.afterUnlock = []
                guard success, self.open() else { return }
                waiting.forEach { $0() }
            }
        }
    }

    func lock() {
        session += 1
        idleTimer?.invalidate()
        idleTimer = nil
        afterUnlock.removeAll()
        authContext?.invalidate()
        authContext = nil
        isUnlocked = false
        channels = []
        messages = []
        sendError = nil
        unsentText = nil
        attachmentCache = [:]
        key = nil
        token = ""
        notice = nil
    }

    func panelDidShow() {
        idleTimer?.invalidate()
        idleTimer = nil
    }

    func panelDidHide() {
        idleTimer?.invalidate()
        idleTimer = Timer.scheduledTimer(withTimeInterval: Self.idleLockDelay, repeats: false) { [weak self] _ in
            self?.lock()
        }
    }

    private func open() -> Bool {
        notice = nil
        session += 1
        if mode == .team { sealOldPlainFile() }
        switch mode {
        case .local:
            guard openLocal() else { return false }
        case .team:
            token = FlowbarKeychain.string(Self.tokenKey)
            membership = token.isEmpty ? "none" : "pending"
            channels = FlowbarDCChannel.defaults
            messages = []
        }
        isUnlocked = true
        if mode == .team { refreshTeam() }
        return true
    }

    func switchMode(to next: FlowbarServerMode) {
        guard next != mode else { return }
        let wasUnlocked = isUnlocked
        lock()
        mode = next
        membership = "none"
        UserDefaults.standard.set(next.rawValue, forKey: Self.modeKey)
        // Already authenticated a moment ago, so no second prompt.
        if wasUnlocked { _ = open() }
    }

    // MARK: - Encrypted notes on this Mac

    private func sealOldPlainFile() {
        guard FileManager.default.fileExists(atPath: plainURL.path),
              !FileManager.default.fileExists(atPath: sealedURL.path),
              let data = try? Data(contentsOf: plainURL),
              let old = try? JSONDecoder().decode(Snapshot.self, from: data) else { return }
        let stored = FlowbarKeychain.data(Self.cipherKey)
        let fresh = stored.map { SymmetricKey(data: $0) } ?? SymmetricKey(size: .bits256)
        if stored == nil,
           !FlowbarKeychain.set(fresh.withUnsafeBytes { Data($0) }, for: Self.cipherKey) { return }
        guard let plain = try? JSONEncoder().encode(old),
              let sealed = try? AES.GCM.seal(plain, using: fresh).combined,
              (try? sealed.write(to: sealedURL, options: .atomic)) != nil else { return }
        try? FileManager.default.removeItem(at: plainURL)
    }

    private func openLocal() -> Bool {
        let manager = FileManager.default
        if manager.fileExists(atPath: sealedURL.path) {
            // Never make a new key or overwrite a file that cannot be read.
            guard let stored = FlowbarKeychain.data(Self.cipherKey),
                  let sealed = try? Data(contentsOf: sealedURL),
                  let box = try? AES.GCM.SealedBox(combined: sealed),
                  let plain = try? AES.GCM.open(box, using: SymmetricKey(data: stored)),
                  let snapshot = try? JSONDecoder().decode(Snapshot.self, from: plain) else {
                notice = "The saved chat could not be decrypted. The file was left untouched."
                return false
            }
            key = SymmetricKey(data: stored)
            channels = snapshot.channels.isEmpty ? FlowbarDCChannel.defaults : snapshot.channels
            messages = snapshot.messages
            return true
        }

        if let stored = FlowbarKeychain.data(Self.cipherKey) {
            key = SymmetricKey(data: stored)
        } else {
            let fresh = SymmetricKey(size: .bits256)
            guard FlowbarKeychain.set(fresh.withUnsafeBytes { Data($0) }, for: Self.cipherKey) else {
                notice = "The keychain refused to store the encryption key."
                return false
            }
            key = fresh
        }

        var snapshot = Snapshot(channels: FlowbarDCChannel.defaults, messages: [])
        let hasPlain = manager.fileExists(atPath: plainURL.path)
        if hasPlain {
            guard let data = try? Data(contentsOf: plainURL),
                  let old = try? JSONDecoder().decode(Snapshot.self, from: data) else {
                notice = "The old chat file could not be read. It was left untouched."
                return false
            }
            snapshot = old
        }
        channels = snapshot.channels.isEmpty ? FlowbarDCChannel.defaults : snapshot.channels
        messages = snapshot.messages
        if hasPlain {
            guard save() else { return false }
            try? manager.removeItem(at: plainURL)
        }
        return true
    }

    @discardableResult
    private func save() -> Bool {
        guard mode == .local, let key else { return false }
        do {
            let plain = try JSONEncoder().encode(Snapshot(channels: channels, messages: messages))
            guard let sealed = try AES.GCM.seal(plain, using: key).combined else { return false }
            try sealed.write(to: sealedURL, options: .atomic)
            return true
        } catch {
            notice = "Could not save the chat: \(error.localizedDescription)"
            return false
        }
    }

    // MARK: - Posting

    /// Posting while locked asks to unlock first.
    func post(
        channelId: String? = nil,
        author: String = "You",
        roleTag: String = "You",
        text: String,
        attachmentBase64PNG: String? = nil
    ) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty || attachmentBase64PNG != nil else { return }
        let target = channelId ?? selectedChannelId
        let body = trimmed.isEmpty ? "(Annotated screenshot)" : trimmed

        unlock { [weak self] in
            guard let self else { return }
            self.selectedChannelId = target
            switch self.mode {
            case .local:
                self.messages.append(FlowbarDCMessage(
                    channelId: target, author: author, roleTag: roleTag,
                    text: body, attachmentBase64PNG: attachmentBase64PNG
                ))
                self.save()
                self.pushToWebhookIfConfigured(channel: target, author: author, text: body)
            case .team:
                let role = ["Claude", "GPT", "Gemini", "R&D", "Flower AI", "My AI"].contains(roleTag) ? roleTag : "You"
                self.sendTeam(channel: target, text: body, role: role, attachment: attachmentBase64PNG)
            }
        }
    }

    private func sendTeam(channel: String, text: String, role: String, attachment: String?) {
        guard let url = FlowbarServerClient.url(from: serverAddress), !token.isEmpty else {
            sendError = "Not sent. Join a server first."
            unsentText = text
            return
        }
        let client = FlowbarServerClient(base: url, token: token)
        let started = session
        sendError = nil
        Task { @MainActor in
            do {
                try await client.post(channel: channel, text: text, role: role,
                                      attachment: attachment.map(Self.fitForUpload))
                guard started == session else { return }
                refreshTeam()
            } catch {
                guard started == session else { return }
                sendError = "Not sent: \(error.localizedDescription)"
                unsentText = text
            }
        }
    }

    /// Shrinks a large screenshot until the server will take it.
    private static func fitForUpload(_ encoded: String) -> String {
        let limit = 4_000_000
        var result = encoded
        var scale: CGFloat = 0.75
        while result.utf8.count > limit, scale > 0.2 {
            guard let data = Data(base64Encoded: encoded),
                  let source = NSBitmapImageRep(data: data),
                  let image = source.cgImage,
                  let context = CGContext(
                    data: nil,
                    width: Int(CGFloat(image.width) * scale),
                    height: Int(CGFloat(image.height) * scale),
                    bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                  ) else { break }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: context.width, height: context.height))
            guard let smaller = context.makeImage(),
                  let png = NSBitmapImageRep(cgImage: smaller).representation(using: .png, properties: [:])
            else { break }
            result = png.base64EncodedString()
            scale -= 0.15
        }
        return result
    }

    func addChannel(name: String, topic: String) {
        let slug = String(name
            .lowercased()
            .replacingOccurrences(of: " ", with: "-")
            .filter { ($0.isASCII && ($0.isLetter || $0.isNumber)) || $0 == "-" }
            .prefix(40))
        guard isUnlocked, !slug.isEmpty, !channels.contains(where: { $0.id == slug }) else { return }
        let about = topic.isEmpty ? "Custom discussion channel" : topic
        selectedChannelId = slug
        switch mode {
        case .local:
            channels.append(FlowbarDCChannel(id: slug, name: slug, topic: about, symbol: "number"))
            save()
        case .team:
            withTeam { client in
                try await client.addChannel(name: slug, topic: about)
                return { $0.refreshTeam() }
            }
        }
    }

    func togglePin(messageId: UUID) {
        guard mode == .local, let index = messages.firstIndex(where: { $0.id == messageId }) else { return }
        messages[index].isPinned.toggle()
        save()
    }

    func delete(messageId: UUID) {
        guard mode == .local else { return }
        messages.removeAll { $0.id == messageId }
        save()
    }

    // MARK: - Shared server

    func join(address: String, code: String, name: String) {
        guard let url = FlowbarServerClient.url(from: address) else {
            notice = "Use an https:// address (http only works for this Mac)."
            return
        }
        let invite = code.trimmingCharacters(in: .whitespacesAndNewlines)
        let started = session
        Task { @MainActor in
            do {
                let joined = try await FlowbarServerClient(base: url).join(code: invite, name: name)
                // The code is spent, so the token is kept even if the panel locked meanwhile.
                guard FlowbarKeychain.setString(joined.token, for: Self.tokenKey) else {
                    notice = "The keychain refused to store your access token."
                    return
                }
                serverAddress = url.absoluteString
                UserDefaults.standard.set(serverAddress, forKey: Self.urlKey)
                guard started == session else { return }
                token = joined.token
                membership = joined.status
                notice = nil
            } catch {
                if started == session { notice = error.localizedDescription }
            }
        }
    }

    func leaveServer() {
        session += 1
        FlowbarKeychain.setString("", for: Self.tokenKey)
        token = ""
        membership = "none"
        messages = []
        notice = nil
    }

    func refreshTeam() {
        guard isUnlocked, mode == .team, !token.isEmpty else { return }
        let channel = selectedChannelId
        let cached = attachmentCache
        withTeam { client in
            let me = try await client.me()
            guard me.status == "approved" else {
                return { $0.membership = me.status }
            }
            let rooms = try await client.channels()
            let posts = try await client.messages(in: channel)
            var images = cached
            for post in posts where post.has_attachment && images[post.id] == nil {
                images[post.id] = try await client.attachment(of: post.id)
            }
            let fetched = images
            return { store in
                store.attachmentCache = fetched
                store.membership = me.status
                store.channels = rooms.map { room in
                    // A person is listed by ID, with their name as the topic.
                    room.name.hasPrefix("@")
                        ? FlowbarDCChannel(id: room.name, name: room.topic, topic: "Direct messages with \(room.topic)", symbol: "at")
                        : FlowbarDCChannel(id: room.name, name: room.name, topic: room.topic, symbol: "number")
                }
                store.messages = posts.map {
                    FlowbarDCMessage(
                        id: $0.id, channelId: $0.channel, author: $0.author, roleTag: $0.role,
                        text: $0.text, timestamp: Date(timeIntervalSince1970: $0.ts),
                        attachmentBase64PNG: fetched[$0.id]
                    )
                }
            }
        }
    }

    /// Runs a request, then applies its result only if nothing has locked or
    /// switched the store in the meantime.
    private func withTeam(
        _ work: @escaping (FlowbarServerClient) async throws -> (FlowbarDCServerStore) -> Void
    ) {
        guard let url = FlowbarServerClient.url(from: serverAddress), !token.isEmpty else {
            notice = "Join a server first."
            return
        }
        let client = FlowbarServerClient(base: url, token: token)
        let started = session
        Task { @MainActor in
            do {
                let apply = try await work(client)
                guard started == session else { return }
                notice = nil
                apply(self)
            } catch {
                guard started == session else { return }
                if (error as? FlowbarServerClient.Failure)?.status == 403 {
                    messages = []
                    membership = "revoked"
                }
                notice = error.localizedDescription
            }
        }
    }

    private func pushToWebhookIfConfigured(channel: String, author: String, text: String) {
        let raw = FlowbarSettings.shared.discordWebhookURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: raw), url.scheme?.lowercased() == "https" else { return }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        let payload: [String: Any] = [
            "username": "Flower · #\(channel) · \(author)",
            "content": String(text.prefix(1900))
        ]
        request.httpBody = try? JSONSerialization.data(withJSONObject: payload)

        URLSession.shared.dataTask(with: request) { [weak self] _, response, error in
            DispatchQueue.main.async {
                guard let self, self.isUnlocked else { return }
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                if error != nil || !(200...299).contains(code) {
                    self.notice = "The Discord webhook did not accept the message."
                }
            }
        }.resume()
    }
}
