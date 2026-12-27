// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import Foundation

/// Names the user gave to pages, so "go to my grades" opens the right one at once.
final class BoulderPlaces: ObservableObject {
    static let shared = BoulderPlaces()

    struct Place: Identifiable, Codable, Equatable {
        var id: String { name }
        let name: String
        let address: String
    }

    @Published private(set) var all: [Place] = []
    private static let key = "boulder.places"

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.key), let saved = try? JSONDecoder().decode([Place].self, from: data) {
            all = saved
        }
    }

    /// Returns false when the name or the address is no good.
    @discardableResult
    func add(_ name: String, address: String) -> Bool {
        let name = BoulderPhrases.target(name)
        var typed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        if !typed.isEmpty, !typed.contains("://") { typed = "https://" + typed }
        guard !name.isEmpty, var parts = URLComponents(string: typed), ["https", "http"].contains(parts.scheme ?? ""),
              parts.host?.contains(".") == true else { return false }
        // Long or secret-looking endings belong to one visit only.
        let query = (parts.query ?? "").lowercased()
        if query.count > 120 || ["token", "session", "code=", "auth", "ticket"].contains(where: { query.contains($0) }) { parts.query = nil }
        guard let clean = parts.string else { return false }
        all.removeAll { $0.name == name }
        all.append(Place(name: name, address: clean))
        save()
        return true
    }

    func remove(_ place: Place) {
        all.removeAll { $0 == place }
        save()
    }

    func find(_ target: String) -> URL? {
        let wanted = target.replacingOccurrences(of: " ", with: "")
        return all.first { $0.name.replacingOccurrences(of: " ", with: "") == wanted }.flatMap { URL(string: $0.address) }
    }

    private func save() { UserDefaults.standard.set(try? JSONEncoder().encode(all), forKey: Self.key) }

    /// A bookmark with that name in Chrome, Brave or Edge. Read on this Mac and sent nowhere.
    static func bookmark(_ target: String) -> URL? {
        let library = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        var best: URL?
        func look(_ node: [String: Any]) {
            if best != nil { return }
            if let address = node["url"] as? String, address.hasPrefix("http"), let name = node["name"] as? String,
               BoulderPhrases.matches(target, name) {
                best = URL(string: address)
            }
            for child in node["children"] as? [[String: Any]] ?? [] { look(child) }
        }
        for browser in ["Google/Chrome", "BraveSoftware/Brave-Browser", "Microsoft Edge"] {
            for profile in ["Default", "Profile 1", "Profile 2", "Profile 3"] {
                let file = library.appendingPathComponent("\(browser)/\(profile)/Bookmarks")
                guard let data = try? Data(contentsOf: file),
                      let body = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let roots = body["roots"] as? [String: Any] else { continue }
                for root in roots.values { if let node = root as? [String: Any] { look(node) } }
                if best != nil { return best }
            }
        }
        return nil
    }
}

/// Understands the plain shape of a spoken request.
enum BoulderPhrases {
    static let verbs: Set<String> = [
        "open", "close", "go", "click", "press", "tap", "type", "scroll", "play", "pause", "switch", "quit", "launch", "reopen",
        "log", "sign", "take", "navigate", "pull", "search", "google", "visit", "refresh", "reload", "remember", "save", "write", "select", "turn", "show"
    ]
    private static let filler: Set<String> = [
        "please", "can", "could", "you", "would", "just", "now", "boulder", "bolder", "hey", "okay", "ok", "so", "um", "uh", "and",
        "then", "i", "want", "need", "to", "yeah", "yes", "like", "also", "basically"
    ]

    /// Lowercase words, keeping the dots of addresses.
    static func words(_ text: String) -> [String] {
        text.lowercased().replacingOccurrences(of: " dot ", with: ".").split(whereSeparator: \.isWhitespace).compactMap { piece in
            let kept = piece.filter { $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" || $0 == "/" }
            let trimmed = kept.trimmingCharacters(in: CharacterSet(charactersIn: ".-/"))
            return trimmed.isEmpty ? nil : trimmed
        }
    }

    /// The request without "hey, can you please" at its start.
    static func simple(_ text: String) -> [String] {
        var list = words(text)
        while let first = list.first, filler.contains(first) { list.removeFirst() }
        while let last = list.last, ["please", "now", "thanks"].contains(last) { list.removeLast() }
        return list
    }

    static func isCommand(_ text: String) -> Bool {
        let list = simple(text)
        guard list.count > 1 || ["refresh", "reload"].contains(list.first ?? ""), let first = list.first, verbs.contains(first) else { return false }
        guard list.count > 1 else { return true }
        // "Go over this" and "type of cell" are questions, and "take" alone says little.
        // Writing is for the chat, and "remember that …" is not about a page.
        if ["write", "select"].contains(first) { return false }
        if ["remember", "save"].contains(first) { return list[1] == "this" && list.contains("as") }
        if first == "take" { return list[1] == "me" }
        if first == "turn" { return ["on", "off"].contains(list[1]) }
        if first == "show" { return list.count < 6 && !["me", "how", "why", "that"].contains(list[1]) }
        if first == "pull" { return list[1] == "up" }
        return !["over", "through", "into", "deeper", "of"].contains(list[1])
    }

    /// "Open my mail and click the first one" becomes two requests. "Salt and
    /// pepper" stays whole, since no verb follows.
    static func parts(_ text: String) -> [String] {
        var parts: [[Substring]] = [[]]
        let list = text.split(whereSeparator: \.isWhitespace)
        func plain(_ word: Substring) -> String { word.lowercased().filter(\.isLetter) }
        var index = 0
        while index < list.count {
            var next = index
            while next < list.count, ["and", "then"].contains(plain(list[next])) { next += 1 }
            let hasJoint = next > index || (index > 0 && list[index - 1].hasSuffix(","))
            let isRequest = next < list.count && verbs.contains(plain(list[next]))
            if hasJoint, isRequest, parts.last?.isEmpty == false {
                parts.append([])
                index = next
            }
            parts[parts.count - 1].append(list[index])
            index += 1
        }
        return parts.map { $0.joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " ,.")) }.filter { !$0.isEmpty }
    }

    /// What is meant by "my home access center website, please".
    static func target(_ text: String) -> String {
        var list = words(text)
        while let first = list.first, ["my", "the", "a", "an", "up", "to", "me", "our"].contains(first) { list.removeFirst() }
        for ending in [["in", "a", "new", "tab"], ["in", "new", "tab"], ["for", "me"], ["website"], ["page"], ["site"], ["tab"], ["app"], ["please"]]
        where list.count > ending.count && Array(list.suffix(ending.count)) == ending {
            list.removeLast(ending.count)
        }
        return list.joined(separator: " ")
    }

    /// Whether a title fits: all words in it, or one is the initials of the other.
    static func matches(_ target: String, _ title: String) -> Bool {
        let wanted = target.split(separator: " ").map(String.init)
        let found = title.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        guard !wanted.isEmpty, !found.isEmpty else { return false }
        if wanted.allSatisfy(found.contains) { return true }
        let joined = wanted.joined()
        if joined.count > 3, found.contains(joined) { return true }
        let initials = wanted.compactMap(\.first).map(String.init).joined()
        if wanted.count > 2, found.contains(initials) { return true }
        let titleInitials = found.compactMap(\.first).map(String.init).joined()
        return wanted.count == 1 && joined.count > 2 && titleInitials.hasPrefix(joined)
    }
}
