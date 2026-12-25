// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import CryptoKit
import Foundation

/// End-to-end encryption for messages. Every member has a private key that
/// stays in their keychain. Direct messages are locked with a key only the two
/// people can work out. Channels share a key that the owner's Boulder makes and
/// hands to each member, locked for that member. The server only ever holds
/// locked text.
struct FlowerVault {
    struct Failure: LocalizedError {
        let errorDescription: String?
    }

    /// What was inside a message.
    struct Opened {
        let text: String
        let role: String
        let isMine: Bool
        fileprivate let image: String?
    }

    /// The keys that open one conversation.
    struct Room {
        fileprivate let name: String
        fileprivate let keys: [(id: String, key: SymmetricKey)]
        fileprivate let me: String
        /// Whose messages are accepted here. Nil in channels, which all members share.
        fileprivate let senders: Set<String>?

        func open(_ sealed: String) -> Opened? {
            guard let id = FlowerVault.keyID(of: sealed) else { return nil }
            for candidate in keys where candidate.id == id {
                guard let plain = FlowerVault.open(sealed, with: candidate.key, for: name),
                      let payload = try? JSONDecoder().decode(Payload.self, from: plain) else { continue }
                if let senders, !senders.contains(payload.from) { continue }
                return Opened(text: payload.text, role: payload.role, isMine: payload.from == me, image: payload.image)
            }
            return nil
        }

        /// The picture that belongs to a message, as PNG data.
        func openImage(_ sealed: String, of message: Opened) -> Data? {
            guard message.image == FlowerVault.digest(sealed), let id = FlowerVault.keyID(of: sealed) else { return nil }
            for candidate in keys where candidate.id == id {
                if let data = FlowerVault.open(sealed, with: candidate.key, for: name + "|image") { return data }
            }
            return nil
        }
    }

    private struct Payload: Codable {
        let text: String
        let role: String
        /// The sender's public key.
        let from: String
        /// Ties the picture to its message.
        let image: String?
    }

    private struct ChannelKey: Codable {
        let id: String
        let key: Data
        let made: Double
    }

    /// Public keys seen before, and who was given each channel key. Not secret.
    private struct Ledger: Codable {
        var pins: [String: [String]] = [:]
        var holders: [String: [String]] = [:]

        private static let name = "flower.messageLedger"

        static func load() -> Ledger {
            UserDefaults.standard.data(forKey: name)
                .flatMap { try? JSONDecoder().decode(Ledger.self, from: $0) } ?? Ledger()
        }

        /// Reads and saves in one go, so two copies of a vault cannot undo each other.
        static func update(_ change: (inout Ledger) -> Void) {
            var ledger = load()
            change(&ledger)
            if let data = try? JSONEncoder().encode(ledger) { UserDefaults.standard.set(data, forKey: name) }
        }
    }

    private static let account = "flower.messageKey"
    private static let version = "e1"

    private let identity: Curve25519.KeyAgreement.PrivateKey
    private(set) var myID = ""
    private(set) var ownerID: String?
    /// Oldest first; the last one locks new messages.
    private var channelKeys: [ChannelKey] = []
    /// Keys that differ from the one seen before, until the user trusts them.
    private var offered: [String: String] = [:]

    var publicKey: String { identity.publicKey.rawRepresentation.base64EncodedString() }

    /// Members whose key changed, as conversation IDs.
    var changedRooms: Set<String> { Set(offered.keys.map { "@" + $0 }) }

    /// Nil when the keychain does not hand over the key. A new one is made only
    /// if there never was one, because a new key cannot open older messages.
    static func load() -> FlowerVault? {
        if let saved = FlowbarKeychain.data(account) {
            guard let key = try? Curve25519.KeyAgreement.PrivateKey(rawRepresentation: saved) else { return nil }
            return FlowerVault(identity: key)
        }
        guard FlowbarKeychain.isMissing(account) else { return nil }
        let fresh = Curve25519.KeyAgreement.PrivateKey()
        guard FlowbarKeychain.set(fresh.rawRepresentation, for: account) else { return nil }
        return FlowerVault(identity: fresh)
    }

    private init(identity: Curve25519.KeyAgreement.PrivateKey) {
        self.identity = identity
    }

    // MARK: - Who is who

    mutating func identify(as id: String, owner: String?) {
        myID = id
        ownerID = owner
    }

    /// Remembers a member's key the first time, and notices when it changes.
    mutating func meet(_ id: String, key: String?) {
        guard let key, id != myID, Data(base64Encoded: key)?.count == 32 else { return }
        guard let known = Ledger.load().pins[id] else {
            Ledger.update { $0.pins[id] = [key] }
            return
        }
        offered[id] = known.last == key ? nil : key
    }

    mutating func trustNewKey(of room: String) {
        let id = String(room.dropFirst())
        guard let key = offered.removeValue(forKey: id) else { return }
        Ledger.update { ledger in
            ledger.pins[id] = (ledger.pins[id] ?? []).filter { $0 != key } + [key]
        }
    }

    /// The same digits on both sides mean nobody sits in between.
    func safetyCode(for room: String) -> String? {
        guard room.hasPrefix("@"), let peer = Ledger.load().pins[String(room.dropFirst())]?.last else { return nil }
        let hash = Array(SHA256.hash(data: Data([publicKey, peer].sorted().joined(separator: "|").utf8)))
        return stride(from: 0, to: 20, by: 4).map { start in
            let number = hash[start..<(start + 4)].reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
            return String(format: "%05d", number % 100_000)
        }.joined(separator: " ")
    }

    // MARK: - Messages

    static func isSealed(_ text: String) -> Bool { text.hasPrefix(version + ".") }

    func room(_ name: String) -> Room {
        guard name.hasPrefix("@") else {
            let keys = channelKeys.map { (id: $0.id, key: SymmetricKey(data: $0.key)) }
            return Room(name: "channel|" + name, keys: keys, me: publicKey, senders: nil)
        }
        let pins = Ledger.load().pins[String(name.dropFirst())] ?? []
        // Older keys still open what was sent before the person's key changed.
        let keys = pins.reversed().compactMap { pin in
            (try? pairKey(with: pin, for: "direct")).map { (id: "dm", key: $0) }
        }
        return Room(name: "direct", keys: keys, me: publicKey, senders: Set(pins + [publicKey]))
    }

    /// Locks a message, and its picture, for one conversation.
    func seal(text: String, role: String, image: Data?, for name: String) throws -> (text: String, image: String?) {
        if offered[name.hasPrefix("@") ? String(name.dropFirst()) : (ownerID ?? "")] != nil {
            throw Failure(errorDescription: "The security key changed. Check with them, then press Trust above.")
        }
        let room = self.room(name)
        guard let current = name.hasPrefix("@") ? room.keys.first : room.keys.last else {
            throw Failure(errorDescription: name.hasPrefix("@")
                ? "They need to open the newest Boulder once before you can write to them."
                : "This channel opens once the owner's Boulder has been online. Try again in a moment.")
        }
        let sealedImage = try image.map { try Self.seal($0, with: current.key, id: current.id, for: room.name + "|image") }
        let payload = Payload(text: text, role: role, from: publicKey, image: sealedImage.map(Self.digest))
        let sealed = try Self.seal(try JSONEncoder().encode(payload), with: current.key, id: current.id, for: room.name)
        guard sealed.utf8.count <= 60_000 else { throw Failure(errorDescription: "That message is too long.") }
        return (sealed, sealedImage)
    }

    // MARK: - Channel keys

    /// Opens the channel keys the owner's Boulder locked for this member.
    mutating func collect(_ wraps: [FlowbarServerClient.WrappedKey]) {
        guard let ownerID else { return }
        let owners = ownerID == myID ? [publicKey] : Ledger.load().pins[ownerID] ?? []
        let locks = owners.compactMap { try? pairKey(with: $0, for: "channel-key") }
        var found: [ChannelKey] = []
        for wrap in wraps {
            for lock in locks {
                guard let plain = Self.open(wrap.wrapped, with: lock, for: "channel-key|" + wrap.id),
                      let key = try? JSONDecoder().decode(ChannelKey.self, from: plain),
                      key.id == wrap.id, key.key.count == 32 else { continue }
                found.append(key)
                break
            }
        }
        channelKeys = found.sorted { $0.made < $1.made }
    }

    /// Owner only: gives every approved member the channel keys they lack, and
    /// starts a new key after someone is removed.
    mutating func handOut(to people: [FlowbarServerClient.Person], through client: FlowbarServerClient) async throws {
        let approved = people.filter { $0.status == "approved" }
        let present = Set(approved.map(\.id))
        let holders = channelKeys.last.flatMap { Ledger.load().holders[$0.id] } ?? []
        if channelKeys.isEmpty || holders.contains(where: { !present.contains($0) }) {
            let bytes = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
            let id = String(UUID().uuidString.lowercased().filter { $0 != "-" }.prefix(12))
            let made = max(Date().timeIntervalSince1970, (channelKeys.last?.made ?? 0) + 1)
            let fresh = ChannelKey(id: id, key: bytes, made: made)
            // The owner's own copy comes first, so no key in use can get lost.
            try await give(fresh, to: myID, key: publicKey, through: client)
            channelKeys.append(fresh)
        }
        let pins = Ledger.load().pins
        for person in approved where person.id != myID && offered[person.id] == nil {
            guard let pin = pins[person.id]?.last, pin == person.key else { continue }
            for key in channelKeys where person.has?.contains(key.id) != true {
                // One member's trouble must not hold up the others.
                try? await give(key, to: person.id, key: pin, through: client)
            }
        }
    }

    private func give(_ key: ChannelKey, to member: String, key pin: String,
                      through client: FlowbarServerClient) async throws {
        let lock = try pairKey(with: pin, for: "channel-key")
        let wrapped = try Self.seal(try JSONEncoder().encode(key), with: lock, id: "key", for: "channel-key|" + key.id)
        Ledger.update { ledger in
            var holders = ledger.holders[key.id] ?? []
            if !holders.contains(member) { holders.append(member) }
            ledger.holders[key.id] = holders
        }
        try await client.giveKey(id: key.id, wrapped: wrapped, to: member)
    }

    // MARK: - Locks

    /// The key two members can each work out from their own private key and the
    /// other's public one.
    private func pairKey(with peer: String, for purpose: String) throws -> SymmetricKey {
        let other = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: Data(base64Encoded: peer) ?? Data())
        let secret = try identity.sharedSecretFromKeyAgreement(with: other)
        let both = [publicKey, peer].sorted().joined(separator: "|")
        return secret.hkdfDerivedSymmetricKey(
            using: SHA256.self, salt: Data("flower-messages-1".utf8),
            sharedInfo: Data((purpose + "|" + both).utf8), outputByteCount: 32
        )
    }

    private static func seal(_ plain: Data, with key: SymmetricKey, id: String, for context: String) throws -> String {
        guard let box = try AES.GCM.seal(plain, using: key, authenticating: Data(context.utf8)).combined else {
            throw Failure(errorDescription: "The message could not be encrypted.")
        }
        return [version, id, box.base64EncodedString()].joined(separator: ".")
    }

    fileprivate static func open(_ sealed: String, with key: SymmetricKey, for context: String) -> Data? {
        let parts = sealed.split(separator: ".", maxSplits: 2).map(String.init)
        guard parts.count == 3, parts[0] == version, let combined = Data(base64Encoded: parts[2]),
              let box = try? AES.GCM.SealedBox(combined: combined) else { return nil }
        return try? AES.GCM.open(box, using: key, authenticating: Data(context.utf8))
    }

    fileprivate static func keyID(of sealed: String) -> String? {
        let parts = sealed.split(separator: ".", maxSplits: 2)
        return parts.count == 3 && parts[0] == version ? String(parts[1]) : nil
    }

    fileprivate static func digest(_ text: String) -> String {
        Data(SHA256.hash(data: Data(text.utf8))).base64EncodedString()
    }
}
