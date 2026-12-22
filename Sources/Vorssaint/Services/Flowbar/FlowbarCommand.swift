// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import Foundation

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
    case unknown(String)

    static let helpText = "/dim 40 · /bright 80 · /warm 20 · /panel 30 (or up, down) · /clear · /left · /right · /hide · /annotate · /lock"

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
