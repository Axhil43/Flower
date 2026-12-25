// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import Foundation

/// One-tap set-ups for the screen and the tutor.
enum FlowbarMode: String, CaseIterable {
    case off, focus, study, night

    var label: String { rawValue.capitalized }

    var dim: Double {
        switch self {
        case .off: return 0
        case .focus: return 0.25
        case .study: return 0.45
        case .night: return 0.65
        }
    }

    var warm: Double {
        switch self {
        case .off: return 0
        case .focus: return 0.08
        case .study: return 0.16
        case .night: return 0.28
        }
    }

    /// The built-in tutor that suits the mode.
    var tutorName: String? {
        switch self {
        case .focus: return "Task Planner"
        case .study: return "Study Tutor"
        case .off, .night: return nil
        }
    }
}

/// Typed commands accepted by the panel's message fields, such as `/dim 40`.
enum FlowbarCommand: Equatable {
    enum Change: Equatable {
        case set(Double)
        case up
        case down

        func applied(to current: Double, limit: Double) -> Double {
            let next: Double
            switch self {
            case .set(let value): next = value
            case .up: next = current + 0.1
            case .down: next = current - 0.1
            }
            return min(max(next, 0), limit)
        }
    }

    case dim(Change)
    case warm(Change)
    case panelDim(Change)
    case brightness(Change)
    case clearDimming
    case hide
    case move(FlowbarDockEdge)
    case annotate
    case lock
    case help
    case mode(FlowbarMode)
    case explain(String)
    case light
    case snow
    case christmasLights
    case record
    case panic
    case tool(FlowbarTool)
    case control(String)
    case watch
    case unknown(String)

    static let helpText = "/dim 40 · /bright 80 · /warm 20 · /panel 30 (or up, down) · /clear · /top · /left · /right · /hide · /annotate · /lock · /focus · /study · /night · /explain your question · /do a task · /watch · /light · /calc · /convert · /clock · /snow · /lights · /record · /panic"

    /// Nil when the text is an ordinary message rather than a command.
    static func parse(_ input: String) -> FlowbarCommand? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.hasPrefix("/"), !text.contains("\n") else { return nil }
        let parts = text.dropFirst().lowercased().split(separator: " ").map(String.init)
        guard let name = parts.first else { return nil }
        // A file path such as /usr/bin is a message, not a command.
        if name.contains("/") { return nil }
        let argument = parts.count > 1 ? parts[1] : nil

        let change: Change?
        switch argument {
        case "up"?: change = .up
        case "down"?: change = .down
        case let value?:
            let digits = value.hasSuffix("%") ? String(value.dropLast()) : value
            if let number = Double(digits), number.isFinite {
                change = .set(number / 100)
            } else {
                change = nil
            }
        case nil: change = nil
        }

        switch (name, change) {
        case ("focus", _): return .mode(.focus)
        case ("study", _): return .mode(.study)
        case ("night", _): return .mode(.night)
        case ("light", _): return .light
        case ("snow", _): return .snow
        case ("lights", _), ("christmas", _): return .christmasLights
        case ("record", _): return .record
        case ("panic", _): return .panic
        case ("calc", _), ("calculator", _): return .tool(.calculator)
        case ("convert", _): return .tool(.convert)
        case ("clock", _): return .tool(.clock)
        case ("explain", _), ("teach", _):
            // Keep the question as typed; only the command word is matched in lower case.
            let question = text.dropFirst(name.count + 1).trimmingCharacters(in: .whitespaces)
            return .explain(question)
        case ("do", _):
            let goal = text.dropFirst(name.count + 1).trimmingCharacters(in: .whitespaces)
            return goal.isEmpty ? .help : .control(goal)
        case ("watch", _): return .watch
        case ("top", _), ("notch", _): return .move(.top)
        case ("dim", let change?): return .dim(change)
        case ("warm", let change?): return .warm(change)
        case ("panel", let change?): return .panelDim(change)
        case ("bright", let change?), ("brightness", let change?): return .brightness(change)
        case ("clear", _): return .clearDimming
        case ("hide", _), ("close", _): return .hide
        case ("left", _): return .move(.left)
        case ("right", _): return .move(.right)
        case ("annotate", _), ("screenshot", _): return .annotate
        case ("lock", _): return .lock
        case ("help", _): return .help
        default: return .unknown("/" + parts.joined(separator: " "))
        }
    }
}
