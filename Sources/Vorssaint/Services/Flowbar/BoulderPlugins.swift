// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AppKit
import EventKit

/// What Boulder AI may offer to do on this Mac. Each can be switched off.
enum BoulderPlugin: String, CaseIterable, Identifiable {
    case apps, web, notes, reminders, screen, shortcuts, control

    var id: String { rawValue }

    var title: String {
        switch self {
        case .apps: return "Open apps"
        case .web: return "Search websites"
        case .notes: return "Save notes"
        case .reminders: return "Set reminders"
        case .screen: return "Screen modes"
        case .shortcuts: return "Run Shortcuts"
        case .control: return "Use my Mac"
        }
    }

    var detail: String {
        switch self {
        case .apps: return "Any app on this Mac"
        case .web: return "YouTube, Google, Khan Academy and more"
        case .notes: return "Into the Notes tab here"
        case .reminders: return "In Apple's Reminders"
        case .screen: return "Focus, study and night"
        case .shortcuts: return "Reaches any app the Shortcuts app can control"
        case .control: return "Clicks and types for you. Esc stops it."
        }
    }

    var symbol: String {
        switch self {
        case .apps: return "square.grid.2x2"
        case .web: return "globe"
        case .notes: return "note.text"
        case .reminders: return "bell"
        case .screen: return "moon"
        case .shortcuts: return "square.stack.3d.up"
        case .control: return "cursorarrow.rays"
        }
    }

    /// How the model asks for it.
    fileprivate var format: String {
        switch self {
        case .apps: return #"{"do":"apps","text":"Spotify"}"#
        case .web: return #"{"do":"web","text":"what to search","where":"youtube"}  (where: google, youtube, khan, wikipedia, or a full https address with empty text)"#
        case .notes: return #"{"do":"notes","title":"Title","text":"The note"}"#
        case .reminders: return #"{"do":"reminders","text":"What to do","when":"2026-01-31T17:00"}  (when may be left out)"#
        case .screen: return #"{"do":"screen","text":"study"}  (off, focus, study or night)"#
        case .shortcuts: return #"{"do":"shortcuts","text":"Exact name"}"#
        case .control: return #"{"do":"control","text":"The whole task in the user's words"}  (clicks and types in any app or website; for tasks the others cannot do)"#
        }
    }
}

/// One thing an answer offers to do. It runs only when the user presses it,
/// so text on a web page or in a picture can never act by itself.
struct BoulderAction: Identifiable, Codable, Equatable {
    var id = UUID()
    let plugin: String
    let text: String
    var title: String?
    var place: String?
    var when: String?

    var label: String {
        guard let kind = BoulderPlugin(rawValue: plugin) else { return text }
        switch kind {
        case .apps:
            return "Open \(text)"
        case .web:
            let site = place ?? "google"
            if text.isEmpty { return "Open \(URL(string: site)?.host ?? "the page")" }
            return "Search \(site.capitalized): \(text)"
        case .notes:
            return "Save note: \(title ?? "Note")"
        case .reminders:
            guard let date = BoulderPlugins.date(when) else { return "Remind me: \(text)" }
            return "Remind me: \(text), \(date.formatted(date: .abbreviated, time: .shortened))"
        case .screen:
            return "\(text.capitalized) mode"
        case .shortcuts:
            return "Run shortcut: \(text)"
        case .control:
            return "Do it for me: \(text)"
        }
    }

    var symbol: String { BoulderPlugin(rawValue: plugin)?.symbol ?? "bolt" }
}

final class BoulderPlugins: ObservableObject {
    static let shared = BoulderPlugins()

    private static let key = "boulder.pluginsOff"
    private static let fence = "```boulder"

    @Published private(set) var off: Set<String> {
        didSet { UserDefaults.standard.set(Array(off), forKey: Self.key) }
    }
    /// What became of the actions pressed so far.
    @Published private(set) var results: [UUID: String] = [:]
    @Published private(set) var shortcutNames: [String] = []

    private var lookedForShortcuts = false
    private lazy var events = EKEventStore()

    private init() {
        off = Set(UserDefaults.standard.stringArray(forKey: Self.key) ?? [])
    }

    func isOn(_ plugin: BoulderPlugin) -> Bool { !off.contains(plugin.rawValue) }

    func set(_ plugin: BoulderPlugin, on: Bool) {
        if on { off.remove(plugin.rawValue) } else { off.insert(plugin.rawValue) }
    }

    /// Reads the names of the user's Shortcuts once, so Boulder can offer them.
    @MainActor
    func loadShortcuts() async {
        guard !lookedForShortcuts, isOn(.shortcuts) else { return }
        lookedForShortcuts = true
        let output = await Self.run("/usr/bin/shortcuts", ["list"])
        shortcutNames = Array(output.text.split(separator: "\n").map(String.init).prefix(60))
    }

    // MARK: - Talking to the model

    var instructions: String {
        let on = BoulderPlugin.allCases.filter { isOn($0) && ($0 != .shortcuts || !shortcutNames.isEmpty) }
        guard !on.isEmpty else { return "" }
        var text = """


        You can offer to do things on this Mac. Only when the user asks for one, end your answer with a block like this, one JSON object per line and at most three:
        \(Self.fence)
        {"do":"apps","text":"Spotify"}
        ```
        The user gets a button for each line and presses it, so say what the button does and never claim it is already done. These exist:
        """
        for plugin in on { text += "\n" + plugin.format }
        if on.contains(.shortcuts) { text += "\nShortcuts: " + shortcutNames.joined(separator: "; ") }
        let now = DateFormatter()
        now.locale = Locale(identifier: "en_US_POSIX")
        now.dateFormat = "EEEE yyyy-MM-dd HH:mm"
        return text + "\nIt is now \(now.string(from: Date()))."
    }

    /// The answer without its action block, and the actions in it.
    func split(_ answer: String) -> (text: String, actions: [BoulderAction]) {
        guard let start = answer.range(of: Self.fence) else { return (answer, []) }
        let rest = answer[start.upperBound...]
        let end = rest.range(of: "```")
        let block = rest[..<(end?.lowerBound ?? rest.endIndex)]
        let after = end.map { String(rest[$0.upperBound...]) } ?? ""
        let actions: [BoulderAction] = block.split(separator: "\n").compactMap { line in
            guard let row = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  let name = row["do"] as? String, let plugin = BoulderPlugin(rawValue: name), isOn(plugin) else { return nil }
            return BoulderAction(plugin: name, text: row["text"] as? String ?? "", title: row["title"] as? String,
                                 place: row["where"] as? String, when: row["when"] as? String)
        }
        let text = (String(answer[..<start.lowerBound]) + after).trimmingCharacters(in: .whitespacesAndNewlines)
        return (text, Array(actions.prefix(3)))
    }

    // MARK: - Doing it

    @MainActor
    func perform(_ action: BoulderAction) async {
        guard let plugin = BoulderPlugin(rawValue: action.plugin) else { return }
        FlowerHaptics.step()
        results[action.id] = "Working…"
        results[action.id] = await outcome(of: action, plugin)
    }

    @MainActor
    private func outcome(of action: BoulderAction, _ plugin: BoulderPlugin) async -> String {
        switch plugin {
        case .apps:
            if let known = FlowbarQuickApp.catalog.first(where: { $0.name.lowercased() == action.text.lowercased() }) {
                known.open()
                return "Opened"
            }
            let result = await Self.run("/usr/bin/open", ["-a", action.text])
            return result.ok ? "Opened" : "No app called \(action.text)"
        case .web:
            guard let url = Self.address(action) else { return "That address does not work" }
            NSWorkspace.shared.open(url)
            return "Opened"
        case .notes:
            BoulderNotes.shared.add(title: action.title ?? "Note", text: action.text)
            return "Saved in Notes"
        case .reminders:
            guard (try? await events.requestFullAccessToReminders()) == true else {
                return "Allow Reminders in System Settings, Privacy"
            }
            guard let list = events.defaultCalendarForNewReminders() else { return "Open the Reminders app once first" }
            let reminder = EKReminder(eventStore: events)
            reminder.title = action.text
            reminder.calendar = list
            if let date = Self.date(action.when) {
                reminder.dueDateComponents = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
                reminder.addAlarm(EKAlarm(absoluteDate: date))
            }
            do {
                try events.save(reminder, commit: true)
                return "Reminder set"
            } catch {
                return error.localizedDescription
            }
        case .screen:
            guard let mode = FlowbarMode(rawValue: action.text.lowercased()) else { return "No such mode" }
            FlowbarSideDockController.shared.run(.mode(mode))
            return "Done"
        case .shortcuts:
            guard shortcutNames.contains(action.text) else { return "No shortcut with that name" }
            let result = await Self.run("/usr/bin/shortcuts", ["run", action.text])
            return result.ok ? "Done" : "The shortcut failed"
        case .control:
            BoulderHands.shared.start(action.text)
            return BoulderHands.shared.isWorking ? "Started" : "Not started"
        }
    }

    static func date(_ text: String?) -> Date? {
        guard let text else { return nil }
        let reader = DateFormatter()
        reader.locale = Locale(identifier: "en_US_POSIX")
        for format in ["yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd HH:mm"] {
            reader.dateFormat = format
            if let date = reader.date(from: text) { return date }
        }
        return nil
    }

    private static func address(_ action: BoulderAction) -> URL? {
        let place = action.place ?? "google"
        if place.lowercased().hasPrefix("https://"), action.text.isEmpty { return URL(string: place) }
        let pages = ["google": "https://www.google.com/search?q=", "youtube": "https://www.youtube.com/results?search_query=",
                     "khan": "https://www.khanacademy.org/search?page_search_query=",
                     "wikipedia": "https://en.wikipedia.org/w/index.php?search="]
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        guard let words = action.text.addingPercentEncoding(withAllowedCharacters: allowed), !words.isEmpty else { return nil }
        return URL(string: (pages[place.lowercased()] ?? "https://www.google.com/search?q=") + words)
    }

    static func run(_ program: String, _ arguments: [String]) async -> (ok: Bool, text: String) {
        await Task.detached { () -> (ok: Bool, text: String) in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: program)
            process.arguments = arguments
            let output = Pipe()
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            guard (try? process.run()) != nil else { return (false, "") }
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return (process.terminationStatus == 0, String(decoding: data, as: UTF8.self))
        }.value
    }
}
