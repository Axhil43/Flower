// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import Foundation

/// Talks to the private Boulder server in `Server/flower_server.py`.
struct FlowbarServerClient {
    struct Failure: LocalizedError {
        let status: Int
        let errorDescription: String?
    }

    struct Member: Decodable {
        let name: String
        let status: String
        // Missing on a server that has not been updated.
        let admin: Bool?
        let member_id: String?
        /// This member's public key, as the server has it.
        let key: String?
    }

    struct Person: Decodable, Identifiable, Equatable {
        let id: String
        let name: String
        let status: String
        let admin: Bool
        /// Their public key, once they have opened a Boulder that encrypts.
        let key: String?
        /// The channel keys they already have.
        let has: [String]?
    }

    /// The server that whoever built this copy of Boulder runs, if any.
    struct Home {
        let address: String
        let key: String

        static let current: Home? = {
            guard let address = Bundle.main.object(forInfoDictionaryKey: "FlowerHomeAddress") as? String,
                  let key = Bundle.main.object(forInfoDictionaryKey: "FlowerHomeKey") as? String,
                  !address.isEmpty, !key.isEmpty else { return nil }
            return Home(address: address, key: key)
        }()
    }

    /// The address and one-time code inside an invite, whatever text is around it.
    struct Invite: Equatable {
        let address: String
        let code: String

        init?(_ text: String) {
            guard let range = text.range(of: "https?://[^\\s#]+/join#[A-Za-z0-9_-]+", options: .regularExpression) else { return nil }
            let parts = text[range].components(separatedBy: "/join#")
            guard parts.count == 2 else { return nil }
            address = parts[0]
            code = parts[1]
        }
    }

    struct Joined: Decodable {
        let token: String
        let status: String
    }

    struct Channel: Decodable {
        let name: String
        let topic: String
        /// A person's public key.
        let key: String?
        // Missing on a server that has not been updated.
        let last_author: String?
        let last_text: String?
        let last_ts: Double?
    }

    struct WrappedKey: Decodable {
        let id: String
        let wrapped: String
    }

    struct Owner: Decodable {
        let id: String
        let key: String?
    }

    struct Rooms: Decodable {
        let channels: [Channel]
        let owner: Owner?
        /// Channel keys, locked for this member.
        let keys: [WrappedKey]?
    }

    struct Message: Decodable {
        let id: UUID
        let channel: String
        let author: String
        let role: String
        let text: String
        let has_attachment: Bool
        let ts: Double
    }

    private struct Code: Decodable { let code: String }
    struct People: Decodable {
        let members: [Person]
        /// Usernames the owner added that nobody has signed up with yet.
        let expected: [String]?
        /// How many messages are left from before encryption.
        let readable: Int?
    }
    private struct Messages: Decodable { let messages: [Message] }
    private struct Created: Decodable {}
    private struct Attachment: Decodable { let attachment: String }

    let base: URL
    var token = ""

    /// Plain HTTP is only allowed to this computer; anything else needs HTTPS.
    static func url(from text: String) -> URL? {
        var cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        while cleaned.hasSuffix("/") { cleaned.removeLast() }
        guard let url = URL(string: cleaned),
              let scheme = url.scheme?.lowercased(),
              let host = url.host?.lowercased(), !host.isEmpty else { return nil }
        if scheme == "https" { return url }
        return scheme == "http" && ["localhost", "127.0.0.1"].contains(host) ? url : nil
    }

    func join(code: String, name: String) async throws -> Joined {
        try await send("v1/join", body: ["code": code, "name": name])
    }

    func me() async throws -> Member {
        try await send("v1/me")
    }

    /// Owner only: a code for one person.
    func invite() async throws -> String {
        let reply: Code = try await send("v1/invites", body: [:])
        return reply.code
    }

    func people() async throws -> People {
        try await send("v1/members")
    }

    func signUp(key: String, name: String) async throws -> Joined {
        try await send("v1/signup", body: ["key": key, "name": name])
    }

    /// Owner only: lets in whoever has, or will pick, this username.
    func add(_ name: String) async throws {
        let _: Created = try await send("v1/expected", body: ["name": name])
    }

    func cancelAdding(_ name: String) async throws {
        let _: Created = try await send("v1/expected", body: ["name": name, "remove": "yes"])
    }

    func setStatus(_ status: String, of person: String) async throws {
        let _: Created = try await send("v1/members", body: ["id": person, "status": status])
    }

    func rooms() async throws -> Rooms {
        try await send("v1/channels")
    }

    /// Publishes this member's public key.
    func setKey(_ key: String) async throws {
        do {
            let _: Created = try await send("v1/key", body: ["key": key])
        } catch let failure as Failure where failure.status == 404 {
            throw Failure(status: 426, errorDescription: "The owner of this server has to update Boulder first. Messages are encrypted now.")
        }
    }

    /// Owner only: a channel key, locked for one member.
    func giveKey(id: String, wrapped: String, to member: String) async throws {
        let _: Created = try await send("v1/channelkeys", body: ["member": member, "key_id": id, "wrapped": wrapped])
    }

    /// Owner only: erases every message from before encryption.
    func eraseReadable() async throws {
        let _: Created = try await send("v1/purge", body: [:])
    }

    func addChannel(name: String, topic: String) async throws {
        let _: Created = try await send("v1/channels", body: ["name": name, "topic": topic])
    }

    func messages(in channel: String) async throws -> [Message] {
        let reply: Messages = try await send("v1/messages", query: [URLQueryItem(name: "channel", value: channel)])
        return reply.messages
    }

    func attachment(of id: UUID) async throws -> String {
        let reply: Attachment = try await send(
            "v1/attachment", query: [URLQueryItem(name: "id", value: id.uuidString.lowercased())]
        )
        return reply.attachment
    }

    /// Both have to be encrypted; the server refuses anything readable.
    func post(channel: String, text: String, attachment: String?) async throws {
        var body = ["channel": channel, "text": text]
        if let attachment { body["attachment"] = attachment }
        let _: Created = try await send("v1/messages", body: body)
    }

    private func send<Reply: Decodable>(
        _ path: String,
        query: [URLQueryItem] = [],
        body: [String: String]? = nil
    ) async throws -> Reply {
        var components = URLComponents(url: base.appendingPathComponent(path), resolvingAgainstBaseURL: false)
        if !query.isEmpty { components?.queryItems = query }
        guard let url = components?.url else { throw Failure(status: 0, errorDescription: "Invalid server address.") }
        var request = URLRequest(url: url, timeoutInterval: 20)
        if !token.isEmpty { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let body {
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, response) = try await Self.session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(status) else {
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            let reason = object?["error"] as? String ?? "The server answered \(status)."
            throw Failure(status: status, errorDescription: reason)
        }
        return try JSONDecoder().decode(Reply.self, from: data)
    }

    private static let session = URLSession(
        configuration: .ephemeral, delegate: NoRedirects(), delegateQueue: nil
    )

    /// A redirect could carry the token somewhere else, so none are followed.
    private final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(
            _ session: URLSession,
            task: URLSessionTask,
            willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest,
            completionHandler: @escaping (URLRequest?) -> Void
        ) {
            completionHandler(nil)
        }
    }
}
