// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Combine

struct FlowerRoom: Identifiable {
    let id: String
    let name: String
    let invited: Bool
    let encrypted: Bool
}

struct FlowerRoomMessage: Identifiable {
    let id: String
    let sender: String
    let text: String
}

/// A Matrix client for invite-only rooms and direct conversations.
/// Sessions stay in memory and are discarded when the user locks the panel.
@MainActor
final class FlowerPrivateChat: ObservableObject {
    static let shared = FlowerPrivateChat()
    @Published private(set) var userID: String?
    @Published private(set) var rooms: [FlowerRoom] = []
    @Published private(set) var messages: [FlowerRoomMessage] = []
    @Published private(set) var busy = false
    @Published var error: String?
    @Published var selectedRoom: String?
    private var base: URL?
    private var token: String?

    private init() {}

    private func endpoint(_ path: [String], query: [URLQueryItem] = []) throws -> URL {
        guard let base, var components = URLComponents(url: base, resolvingAgainstBaseURL: false) else {
            throw FlowbarAIError.badResponse("Enter your Matrix homeserver address.")
        }
        let allowed = CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "/?#%"))
        let segments = path.map { $0.addingPercentEncoding(withAllowedCharacters: allowed) ?? "" }
        components.percentEncodedPath = components.percentEncodedPath.trimmingCharacters(in: CharacterSet(charactersIn: "/")) == ""
            ? "/" + segments.joined(separator: "/")
            : components.percentEncodedPath + "/" + segments.joined(separator: "/")
        if !query.isEmpty { components.queryItems = query }
        guard let url = components.url else { throw FlowbarAIError.badResponse("Invalid homeserver address.") }
        return url
    }

    private func request(_ method: String, _ path: [String], body: [String: Any]? = nil,
                         query: [URLQueryItem] = []) async throws -> [String: Any] {
        var req = URLRequest(url: try endpoint(["_matrix", "client", "v3"] + path, query: query))
        req.httpMethod = method
        req.timeoutInterval = 35
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token { req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
        if let body { req.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let (data, response) = try await URLSession.shared.data(for: req)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw FlowbarAIError.badResponse(json["error"] as? String ?? "The homeserver could not complete the request.")
        }
        return json
    }

    func login(server: String, username: String, password: String) async {
        guard !busy else { return }
        error = nil
        guard let url = URL(string: server.trimmingCharacters(in: .whitespacesAndNewlines)),
              let host = url.host?.lowercased(),
              url.scheme == "https" || (url.scheme == "http" && ["localhost", "127.0.0.1", "::1", "[::1]"].contains(host)) else {
            error = "Use an HTTPS homeserver address or a local address."
            return
        }
        base = url
        busy = true
        defer { busy = false }
        do {
            let json = try await request("POST", ["login"], body: [
                "type": "m.login.password",
                "identifier": ["type": "m.id.user", "user": username],
                "password": password, "initial_device_display_name": "Flower"
            ])
            guard let access = json["access_token"] as? String, let id = json["user_id"] as? String else {
                throw FlowbarAIError.badResponse("The homeserver returned an incomplete login.")
            }
            token = access
            userID = id
            await refresh()
        } catch {
            self.error = error.localizedDescription
            base = nil
        }
    }

    func lock() {
        let logoutURL = try? endpoint(["logout"])
        let oldToken = token
        base = nil
        token = nil
        userID = nil
        selectedRoom = nil
        rooms = []
        messages = []
        error = nil
        // Tell the server to end this device session without reopening the panel.
        if let url = logoutURL, let oldToken {
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("Bearer " + oldToken, forHTTPHeaderField: "Authorization")
            Task { _ = try? await URLSession.shared.data(for: req) }
        }
    }

    func refresh() async {
        guard userID != nil else { return }
        do {
            let json = try await request("GET", ["sync"], query: [URLQueryItem(name: "timeout", value: "0")])
            guard userID != nil else { return }
            let all = json["rooms"] as? [String: Any] ?? [:]
            let joined = all["join"] as? [String: [String: Any]] ?? [:]
            let invites = all["invite"] as? [String: [String: Any]] ?? [:]
            var result: [FlowerRoom] = []
            var timelines: [String: [FlowerRoomMessage]] = [:]
            for (id, room) in joined {
                let state = (room["state"] as? [String: Any])?["events"] as? [[String: Any]] ?? []
                let timeline = (room["timeline"] as? [String: Any])?["events"] as? [[String: Any]] ?? []
                let events = state + timeline
                let name = events.last(where: { $0["type"] as? String == "m.room.name" })
                let title = (name?["content"] as? [String: Any])?["name"] as? String ?? id
                let encrypted = events.contains { $0["type"] as? String == "m.room.encryption" || $0["type"] as? String == "m.room.encrypted" }
                result.append(FlowerRoom(id: id, name: title, invited: false, encrypted: encrypted))
                timelines[id] = timeline.compactMap { event in
                    guard event["type"] as? String == "m.room.message",
                          let content = event["content"] as? [String: Any],
                          let body = content["body"] as? String,
                          let eventID = event["event_id"] as? String else { return nil }
                    return FlowerRoomMessage(id: eventID, sender: event["sender"] as? String ?? "", text: body)
                }
            }
            for (id, room) in invites {
                let state = (room["invite_state"] as? [String: Any])?["events"] as? [[String: Any]] ?? []
                let name = state.last(where: { $0["type"] as? String == "m.room.name" })
                let title = (name?["content"] as? [String: Any])?["name"] as? String ?? id
                result.append(FlowerRoom(id: id, name: title, invited: true, encrypted: false))
            }
            rooms = result.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            if selectedRoom == nil { selectedRoom = rooms.first(where: { !$0.invited })?.id ?? rooms.first?.id }
            messages = selectedRoom.flatMap { timelines[$0] } ?? []
            error = nil
        } catch { self.error = error.localizedDescription }
    }

    func select(_ room: String) async {
        selectedRoom = room
        messages = []
        await refresh()
    }

    func join(_ room: String) async {
        do {
            _ = try await request("POST", ["join", room], body: [:])
            selectedRoom = room
            await refresh()
        } catch { self.error = error.localizedDescription }
    }

    func create(name: String, invite: String, direct: Bool) async {
        let recipient = invite.trimmingCharacters(in: .whitespacesAndNewlines)
        guard direct ? !recipient.isEmpty : !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        var body: [String: Any] = ["visibility": "private", "preset": "private_chat", "is_direct": direct]
        if !name.isEmpty { body["name"] = name }
        if !recipient.isEmpty { body["invite"] = [recipient] }
        do {
            let json = try await request("POST", ["createRoom"], body: body)
            selectedRoom = json["room_id"] as? String
            await refresh()
        } catch { self.error = error.localizedDescription }
    }

    func send(_ text: String) async {
        guard let room = selectedRoom, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let info = rooms.first(where: { $0.id == room }), !info.invited, !info.encrypted else { return }
        do {
            _ = try await request("PUT", ["rooms", room, "send", "m.room.message", UUID().uuidString],
                                  body: ["msgtype": "m.text", "body": text])
            await refresh()
        } catch { self.error = error.localizedDescription }
    }
}
