// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AppKit
import CryptoKit
import LocalAuthentication

enum FlowbarServerMode: String, CaseIterable {
    /// Notes kept on this Mac, encrypted.
    case local
    /// A shared Boulder server that the developer controls.
    case team
}

/// The chat server behind the Team tab. It opens only after Touch ID or the
/// Mac password, and locks itself on sleep, on screen lock, and after the panel
/// has been closed for a while. Every member of this class is used on the main
/// thread.
final class FlowbarDCServerStore: ObservableObject {
    static let shared = FlowbarDCServerStore()

    private static let modeKey = "flowbar2.serverMode"
    private static let membershipKey = "flowbar2.serverMembership"
    private static let urlKey = "flowbar2.serverURL"
    private static let tokenKey = "flowbar2.serverToken"
    private static let cipherKey = "flowbar2.serverCipherKey"
    private static let idleLockDelay: TimeInterval = 300

    @Published private(set) var isUnlocked = false
    @Published private(set) var channels: [FlowbarDCChannel] = []
    @Published private(set) var messages: [FlowbarDCMessage] = []
    @Published var selectedChannelId = "research-and-dev"
    /// False while the list of conversations is showing.
    @Published var isConversationOpen = false
    /// This member's username on the team server.
    @Published private(set) var myName = ""
    /// When each conversation was last looked at, for the unread dot.
    @Published private var seen = (UserDefaults.standard.dictionary(forKey: "flowbar2.messagesSeen") as? [String: Double]) ?? [:]
    @Published private(set) var notice: String?
    /// Kept apart from `notice`, so the background refresh cannot clear it.
    @Published private(set) var sendError: String?
    /// What is typed but not sent, by conversation. A failed message returns here.
    @Published var drafts: [String: String] = [:]
    @Published private(set) var mode: FlowbarServerMode
    /// Team mode only: "none", "pending", "approved" or "revoked".
    @Published private(set) var membership = "none" {
        didSet { if isUnlocked { UserDefaults.standard.set(membership, forKey: Self.membershipKey) } }
    }
    /// This person runs the server, and lets others in.
    @Published private(set) var isOwner = false
    @Published private(set) var people: [FlowbarServerClient.Person] = []
    /// Usernames the owner added that have not signed up yet.
    @Published private(set) var expected: [String] = []
    @Published private(set) var isJoining = false
    /// Conversations with someone whose security key is not the one seen before.
    @Published private(set) var changedRooms: Set<String> = []
    /// Owner only: messages the server still holds from before encryption.
    @Published private(set) var readableCount = 0
    @Published private(set) var serverAddress: String

    private var key: SymmetricKey?
    private var attachmentCache: [UUID: String] = [:]
    private var token = ""
    private var idleTimer: Timer?
    private var authContext: LAContext?
    private var afterUnlock: [() -> Void] = []
    /// Bumped on every lock or mode change, so late network replies are dropped.
    private var session = 0 {
        didSet {
            isRefreshing = false
            refreshAgain = false
        }
    }
    /// Holds the keys that lock and open messages while unlocked.
    private var vault: FlowerVault?
    private var isRefreshing = false
    private var refreshAgain = false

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
        mode = FlowbarServerMode(rawValue: defaults.string(forKey: Self.modeKey) ?? "")
            ?? (FlowbarServerClient.Home.current == nil ? .local : .team)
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

    func isMine(_ message: FlowbarDCMessage) -> Bool {
        message.roleTag == "You" && message.author == (mode == .local ? "You" : myName)
    }

    /// Conversations, the most recent first, then the quiet ones.
    var conversations: [FlowbarDCChannel] {
        var list = channels
        if mode == .local {
            for index in list.indices {
                let last = messages.last(where: { $0.channelId == list[index].id })
                list[index].lastText = last?.text
                list[index].lastAuthor = last?.author
                list[index].lastDate = last?.timestamp
            }
        }
        return list.enumerated().sorted {
            let left = $0.element.lastDate ?? .distantPast
            let right = $1.element.lastDate ?? .distantPast
            return left == right ? $0.offset < $1.offset : left > right
        }.map(\.element)
    }

    func isUnread(_ channel: FlowbarDCChannel) -> Bool {
        guard mode == .team, let date = channel.lastDate, channel.lastAuthor != myName else { return false }
        return date.timeIntervalSince1970 > seen[channel.id] ?? 0
    }

    func openConversation(_ id: String) {
        selectedChannelId = id
        isConversationOpen = true
        markSeen()
        refreshTeam()
    }

    /// Opens direct messages with an approved member. False if there is none
    /// by that name.
    func startChat(with name: String) -> Bool {
        let wanted = name.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "@")).lowercased()
        guard let person = channels.first(where: { $0.isPerson && $0.name.lowercased() == wanted }) else { return false }
        openConversation(person.id)
        return true
    }

    private func markSeen() {
        guard isConversationOpen, mode == .team,
              let date = channels.first(where: { $0.id == selectedChannelId })?.lastDate else { return }
        let time = date.timeIntervalSince1970
        guard time > seen[selectedChannelId] ?? 0 else { return }
        seen[selectedChannelId] = time
        UserDefaults.standard.set(seen, forKey: "flowbar2.messagesSeen")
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
                               localizedReason: "open your Boulder messages") { [weak self] success, _ in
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
        drafts = [:]
        isConversationOpen = false
        myName = ""
        isOwner = false
        people = []
        expected = []
        attachmentCache = [:]
        changedRooms = []
        readableCount = 0
        vault = nil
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
            guard let opened = FlowerVault.load() else {
                notice = "The keychain did not hand over your message key. Unlock again and choose Always Allow."
                return false
            }
            vault = opened
            token = FlowbarKeychain.string(Self.tokenKey)
            membership = token.isEmpty ? "none" : (UserDefaults.standard.string(forKey: Self.membershipKey) ?? "pending")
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
        let target = channelId ?? selectedChannel.id
        let body = trimmed.isEmpty ? "(Annotated screenshot)" : trimmed

        unlock { [weak self] in
            guard let self else { return }
            self.selectedChannelId = target
            self.isConversationOpen = true
            switch self.mode {
            case .local:
                self.messages.append(FlowbarDCMessage(
                    channelId: target, author: author, roleTag: roleTag,
                    text: body, attachmentBase64PNG: attachmentBase64PNG
                ))
                self.save()
                self.pushToWebhookIfConfigured(channel: target, author: author, text: body)
            case .team:
                let role = FlowbarAIProvider.allCases.contains(where: { $0.shortName == roleTag }) ? roleTag : "You"
                self.sendTeam(channel: target, text: body, role: role, attachment: attachmentBase64PNG)
            }
        }
    }

    private func restore(_ text: String, to channel: String) {
        let typed = drafts[channel] ?? ""
        drafts[channel] = typed.isEmpty ? text : text + "\n" + typed
    }

    private func sendTeam(channel: String, text: String, role: String, attachment: String?) {
        guard let vault, let url = FlowbarServerClient.url(from: serverAddress), !token.isEmpty else {
            sendError = "Not sent. Join a server first."
            restore(text, to: channel)
            return
        }
        let client = FlowbarServerClient(base: url, token: token)
        let started = session
        sendError = nil
        // Shown at once; the next refresh swaps in the server's copy.
        let draft = FlowbarDCMessage(channelId: channel, author: myName, roleTag: role, text: text,
                                     attachmentBase64PNG: attachment)
        messages.append(draft)
        Task { @MainActor in
            do {
                let image = attachment.map(Self.fitForUpload).flatMap { Data(base64Encoded: $0) }
                let sealed = try vault.seal(text: text, role: role, image: image, for: channel)
                try await client.post(channel: channel, text: sealed.text, attachment: sealed.image)
                guard started == session else { return }
                refreshTeam()
            } catch {
                guard started == session else { return }
                messages.removeAll { $0.id == draft.id }
                sendError = "Not sent: \(error.localizedDescription)"
                restore(text, to: channel)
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

    /// False when the name has no usable letters or numbers.
    func addChannel(name: String, topic: String) -> Bool {
        let slug = String(name
            .lowercased()
            .replacingOccurrences(of: " ", with: "-")
            .filter { ($0.isASCII && ($0.isLetter || $0.isNumber)) || $0 == "-" }
            .prefix(40))
        guard isUnlocked, !slug.isEmpty else { return false }
        let about = topic.isEmpty ? "Custom discussion channel" : topic
        selectedChannelId = slug
        guard !channels.contains(where: { $0.id == slug }) else { return true }
        channels.append(FlowbarDCChannel(id: slug, name: slug, topic: about, symbol: "number"))
        switch mode {
        case .local:
            save()
        case .team:
            withTeam { client in
                try await client.addChannel(name: slug, topic: about)
                return { $0.refreshTeam() }
            }
        }
        return true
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

    /// Makes a username on the server this copy of Boulder was built for.
    func signUp(name: String) {
        guard let home = FlowbarServerClient.Home.current else { return }
        enter(address: home.address) { try await $0.signUp(key: home.key, name: name) }
    }

    func join(address: String, code: String, name: String) {
        let invite = code.trimmingCharacters(in: .whitespacesAndNewlines)
        enter(address: address) { try await $0.join(code: invite, name: name) }
    }

    private func enter(
        address: String,
        _ request: @escaping (FlowbarServerClient) async throws -> FlowbarServerClient.Joined
    ) {
        guard let url = FlowbarServerClient.url(from: address) else {
            notice = "Use an https:// address (http only works for this Mac)."
            return
        }
        let started = session
        isJoining = true
        notice = nil
        Task { @MainActor in
            defer { isJoining = false }
            do {
                let joined = try await request(FlowbarServerClient(base: url))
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
                refreshTeam()
            } catch {
                if started == session { notice = error.localizedDescription }
            }
        }
    }

    /// Joins with a pasted invite, which holds the address and the code.
    func join(invite text: String, name: String) {
        guard let invite = FlowbarServerClient.Invite(text) else {
            notice = "That does not look like an invite. Copy the whole link and paste it again."
            return
        }
        join(address: invite.address, code: invite.code, name: name)
    }

    /// Makes this Mac the server, with this person as its owner.
    func startOwnServer(name: String) {
        let started = session
        isJoining = true
        notice = nil
        Task { @MainActor in
            defer { isJoining = false }
            do {
                let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
                let access = try await FlowbarServerHost.shared.becomeOwner(named: clean)
                guard FlowbarKeychain.setString(access, for: Self.tokenKey) else {
                    notice = "The keychain refused to store your access."
                    return
                }
                serverAddress = FlowbarServerHost.localAddress
                UserDefaults.standard.set(serverAddress, forKey: Self.urlKey)
                guard started == session else { return }
                token = access
                membership = "approved"
                isOwner = true
                refreshTeam()
            } catch {
                if started == session { notice = error.localizedDescription }
            }
        }
    }

    /// Hands over a message with an invite for one person.
    func makeInvite(_ done: @escaping (String) -> Void) {
        guard let address = FlowbarServerHost.shared.publicAddress else {
            notice = FlowbarServerHost.shared.problem ?? "Friends cannot reach your server yet."
            return
        }
        withTeam { client in
            let code = try await client.invite()
            return { _ in
                done("Join me on Boulder. In the app, open Messages, then People, and paste this link: \(address)/join#\(code)")
            }
        }
    }

    /// Owner only. Opens the chat at once when that person is already here.
    func addPerson(_ name: String) {
        withTeam { client in
            try await client.add(name)
            return { $0.refreshTeam() }
        }
    }

    func cancelAdding(_ name: String) {
        withTeam { client in
            try await client.cancelAdding(name)
            return { $0.refreshTeam() }
        }
    }

    /// "approved", "declined" or "revoked".
    func setStatus(_ status: String, of person: FlowbarServerClient.Person) {
        withTeam { client in
            try await client.setStatus(status, of: person.id)
            return { $0.refreshTeam() }
        }
    }

    /// Digits both people can compare to be sure nobody reads along.
    func safetyCode(for channel: FlowbarDCChannel) -> String? {
        vault?.safetyCode(for: channel.id)
    }

    /// The conversation whose key has to be checked before writing here. In a
    /// channel that is the owner's, who hands out the channel keys.
    func untrustedRoom(for channel: FlowbarDCChannel) -> String? {
        let room = channel.isPerson ? channel.id : "@" + (vault?.ownerID ?? "")
        return changedRooms.contains(room) ? room : nil
    }

    func trustNewKey(of room: String) {
        vault?.trustNewKey(of: room)
        changedRooms.remove(room)
        refreshTeam()
    }

    /// Owner only: erases what was sent before messages were encrypted.
    func eraseReadableMessages() {
        withTeam { client in
            try await client.eraseReadable()
            return { $0.refreshTeam() }
        }
    }

    func leaveServer() {
        if isOwner || FlowbarServerHost.shared.isEnabled { FlowbarServerHost.shared.stop() }
        session += 1
        FlowbarKeychain.setString("", for: Self.tokenKey)
        token = ""
        membership = "none"
        messages = []
        isConversationOpen = false
        myName = ""
        isOwner = false
        people = []
        expected = []
        changedRooms = []
        readableCount = 0
        // Without what belonged to that server. The private key itself is kept.
        vault = isUnlocked && mode == .team ? FlowerVault.load() : nil
        notice = nil
    }

    func refreshTeam() {
        guard isUnlocked, mode == .team, !token.isEmpty, let current = vault else { return }
        // One at a time: two at once could each make a new channel key.
        guard !isRefreshing else {
            refreshAgain = true
            return
        }
        isRefreshing = true
        let started = session
        let channel = selectedChannelId
        let cached = attachmentCache
        withTeam(finally: { [weak self] in
            guard let self, started == self.session else { return }
            self.isRefreshing = false
            if self.refreshAgain {
                self.refreshAgain = false
                self.refreshTeam()
            }
        }) { client in
            var keys = current
            let me = try await client.me()
            // Before approval too, so the owner can let this member straight into the channels.
            if me.key != keys.publicKey { try await client.setKey(keys.publicKey) }
            guard me.status == "approved" else {
                return { $0.membership = me.status }
            }
            let rooms = try await client.rooms()
            keys.identify(as: me.member_id ?? "", owner: rooms.owner?.id)
            if let owner = rooms.owner { keys.meet(owner.id, key: owner.key) }
            for room in rooms.channels where room.name.hasPrefix("@") {
                keys.meet(String(room.name.dropFirst()), key: room.key)
            }
            keys.collect(rooms.keys ?? [])
            var members: FlowbarServerClient.People?
            if me.admin == true {
                members = try? await client.people()
                if let members { try await keys.handOut(to: members.members, through: client) }
            }
            let everyone = members
            // The chosen conversation may belong to another server or a removed member.
            var posts: [FlowbarServerClient.Message] = []
            if rooms.channels.contains(where: { $0.name == channel }) {
                posts = try await client.messages(in: channel)
            }

            let lock = keys.room(channel)
            let peer = rooms.channels.first { $0.name == channel }?.topic ?? ""
            var images = cached
            var loaded: [FlowbarDCMessage] = []
            for post in posts {
                let isSealed = FlowerVault.isSealed(post.text)
                let opened = isSealed ? lock.open(post.text) : nil
                if post.has_attachment, images[post.id] == nil,
                   let picture = try? await client.attachment(of: post.id) {
                    if let opened {
                        images[post.id] = lock.openImage(picture, of: opened)?.base64EncodedString()
                    } else if !isSealed {
                        images[post.id] = picture
                    }
                }
                // Between two people the key itself proves who wrote it.
                var author = post.author
                if let opened, channel.hasPrefix("@") { author = opened.isMine ? me.name : peer }
                loaded.append(FlowbarDCMessage(
                    id: post.id, channelId: post.channel, author: author,
                    roleTag: opened?.role ?? (isSealed ? "You" : post.role),
                    text: opened?.text ?? (isSealed ? "This message was locked for a key this Mac does not have." : post.text),
                    timestamp: Date(timeIntervalSince1970: post.ts),
                    attachmentBase64PNG: images[post.id], isUnsealed: isSealed ? nil : true
                ))
            }

            let listed: [FlowbarDCChannel] = rooms.channels.map { room in
                // A person is listed by ID, with their name as the topic.
                let person = room.name.hasPrefix("@")
                var channel = FlowbarDCChannel(
                    id: room.name,
                    name: person ? room.topic : room.name,
                    topic: person ? "Direct messages with \(room.topic)" : room.topic,
                    symbol: person ? "at" : "number"
                )
                if let text = room.last_text {
                    let readable = FlowerVault.isSealed(text) ? keys.room(room.name).open(text)?.text : text
                    channel.lastText = String((readable ?? "Encrypted message").prefix(120))
                }
                channel.lastAuthor = room.last_author
                channel.lastDate = room.last_ts.map { Date(timeIntervalSince1970: $0) }
                return channel
            }

            let fetched = images
            let shown = loaded
            let opened = keys
            return { store in
                store.vault = opened
                if store.changedRooms != opened.changedRooms { store.changedRooms = opened.changedRooms }
                store.attachmentCache = fetched
                store.membership = me.status
                store.myName = me.name
                store.isOwner = me.admin == true
                if let everyone {
                    if store.people != everyone.members { store.people = everyone.members }
                    if store.expected != everyone.expected ?? [] { store.expected = everyone.expected ?? [] }
                    if store.readableCount != everyone.readable ?? 0 { store.readableCount = everyone.readable ?? 0 }
                }
                store.channels = listed
                store.markSeen()
                // Another conversation may have been opened while this was loading.
                guard store.selectedChannelId == channel else { return }
                store.messages = shown
            }
        }
    }

    /// Runs a request, then applies its result only if nothing has locked or
    /// switched the store in the meantime.
    private func withTeam(
        finally: (() -> Void)? = nil,
        _ work: @escaping (FlowbarServerClient) async throws -> (FlowbarDCServerStore) -> Void
    ) {
        guard let url = FlowbarServerClient.url(from: serverAddress), !token.isEmpty else {
            notice = "Join a server first."
            finally?()
            return
        }
        let client = FlowbarServerClient(base: url, token: token)
        let started = session
        Task { @MainActor in
            defer { finally?() }
            do {
                let apply = try await work(client)
                guard started == session else { return }
                notice = nil
                apply(self)
            } catch {
                guard started == session else { return }
                if (error as? FlowbarServerClient.Failure)?.status == 401 {
                    // Declined, or signed in elsewhere: asking again is pointless.
                    FlowbarKeychain.setString("", for: Self.tokenKey)
                    token = ""
                    membership = "none"
                    messages = []
                    isConversationOpen = false
                    notice = "You are no longer signed in here. If your request was declined, ask for a new invite."
                    return
                }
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
            "username": "Boulder · #\(channel) · \(author)",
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
