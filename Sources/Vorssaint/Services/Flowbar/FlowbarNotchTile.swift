// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AppKit

enum FlowbarTool: String, CaseIterable, Identifiable {
    case calculator, convert, clock, light

    var id: String { rawValue }

    var label: String {
        switch self {
        case .calculator: return "Calculator"
        case .convert: return "Convert"
        case .clock: return "World Clock"
        case .light: return "Screen Light"
        }
    }

    var symbol: String {
        switch self {
        case .calculator: return "plus.forwardslash.minus"
        case .convert: return "arrow.left.arrow.right"
        case .clock: return "globe"
        case .light: return "flashlight.on.fill"
        }
    }
}

/// Boulder's own tiles at the end of the notch gallery: AI, tools and apps.
struct FlowbarNotchTile: Identifiable, Equatable {
    enum Target: Equatable {
        case tab(FlowbarSideTab)
        case tool(FlowbarTool)
        case app(FlowbarQuickApp)
        case record
    }

    let id: String
    let title: String
    let symbol: String
    let iconName: String?
    let target: Target

    static let all: [FlowbarNotchTile] = {
        var tiles = [
            FlowbarNotchTile(id: "chat", title: "Boulder AI", symbol: "mountain.2.fill", iconName: nil, target: .tab(.chat)),
            FlowbarNotchTile(id: "code", title: "Boulder Code", symbol: "chevron.left.forwardslash.chevron.right", iconName: nil, target: .tab(.code)),
            FlowbarNotchTile(id: "notes", title: "Notes", symbol: "note.text", iconName: nil, target: .tab(.notes)),
            FlowbarNotchTile(id: "teach", title: "Screen Tutor", symbol: "lightbulb", iconName: nil, target: .tab(.teach)),
            FlowbarNotchTile(id: "team", title: "Messages", symbol: "message", iconName: nil, target: .tab(.server)),
            FlowbarNotchTile(id: "record", title: "Record Screen", symbol: "record.circle", iconName: nil, target: .record)
        ]
        for tool in FlowbarTool.allCases {
            tiles.append(FlowbarNotchTile(id: tool.rawValue, title: tool.label, symbol: tool.symbol,
                                          iconName: nil, target: .tool(tool)))
        }
        for app in FlowbarQuickApp.catalog {
            tiles.append(FlowbarNotchTile(id: "app.\(app.id)", title: app.name, symbol: app.sfSymbol,
                                          iconName: app.iconName, target: .app(app)))
        }
        return tiles
    }()

    static func matching(_ query: String) -> [FlowbarNotchTile] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return all }
        return all.filter { $0.title.localizedCaseInsensitiveContains(query) }
    }

    /// Boulder AI, ahead of the notch's own sections. The rest follow them.
    static func leading(_ query: String) -> [FlowbarNotchTile] { matching(query).filter { $0.id == "chat" } }
    static func trailing(_ query: String) -> [FlowbarNotchTile] { matching(query).filter { $0.id != "chat" } }

    func open() {
        FlowerHaptics.tap()
        let dock = FlowbarSideDockController.shared
        switch target {
        case .tab(let tab):
            dock.show(tab: tab)
        case .tool(let tool):
            dock.selectedTool = tool
            dock.show(tab: .tools)
        case .app(let app):
            app.open()
        case .record:
            dock.run(.record)
        }
    }
}

extension FlowbarQuickApp {
    /// The installed app if there is one, otherwise the website.
    func open() {
        if let bundleIdentifier,
           let application = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) {
            NSWorkspace.shared.openApplication(at: application, configuration: NSWorkspace.OpenConfiguration())
        } else if let page = URL(string: url) {
            NSWorkspace.shared.open(page)
        }
    }
}
