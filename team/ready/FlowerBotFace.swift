// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import SwiftUI

/// Boulder's face for buttons, chats and lists: the block bot seen from the front.
/// It blinks, looks around while thinking, and opens its eyes wide while listening.
struct FlowerBotFace: View {
    enum Mood { case idle, listening, thinking }

    var size: CGFloat = 64
    var mood: Mood = .idle

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var blinking = false
    @State private var looksRight = false

    private static let gold = Color(red: 1.0, green: 0.76, blue: 0.22)
    private static let stoneTop = Color(red: 0.40, green: 0.41, blue: 0.45)
    private static let stoneBottom = Color(red: 0.20, green: 0.21, blue: 0.24)
    private static let plate = Color(red: 0.05, green: 0.055, blue: 0.065)

    var body: some View {
        Canvas { context, area in draw(in: &context, area: area) }
            .frame(width: size, height: size)
            .task(id: reduceMotion) { await blinkNowAndThen() }
            .task(id: mood) { await lookAround() }
            .accessibilityHidden(true)
    }

    private func blinkNowAndThen() async {
        guard !reduceMotion else { return }
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: UInt64.random(in: 3_000_000_000...6_500_000_000))
            blinking = true
            try? await Task.sleep(nanoseconds: 130_000_000)
            blinking = false
        }
    }

    private func lookAround() async {
        looksRight = false
        guard mood == .thinking, !reduceMotion else { return }
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 450_000_000)
            looksRight.toggle()
        }
    }

    /// Everything sits on a grid of 16 by 16 blocks.
    private func draw(in context: inout GraphicsContext, area: CGSize) {
        let cell = min(area.width, area.height) / 16
        func block(_ x: CGFloat, _ y: CGFloat, _ wide: CGFloat, _ high: CGFloat) -> CGRect {
            CGRect(x: x * cell, y: y * cell, width: wide * cell, height: high * cell)
        }
        let light = GraphicsContext.Shading.linearGradient(
            Gradient(colors: [Self.stoneTop, Self.stoneBottom]),
            startPoint: CGPoint(x: 0, y: 2 * cell), endPoint: CGPoint(x: 0, y: 15 * cell)
        )
        // Feet, arms, then the stepped body.
        for part in [block(4, 13, 3, 2), block(9, 13, 3, 2), block(0, 7, 1, 4), block(15, 7, 1, 4)] {
            context.fill(Path(part), with: .color(Self.stoneBottom))
        }
        var stone = Path()
        stone.addRect(block(3, 2, 10, 11))
        stone.addRect(block(2, 3, 12, 10))
        stone.addRect(block(1, 4, 14, 8))
        context.fill(stone, with: light)

        var plate = Path()
        plate.addRect(block(3, 6, 10, 5))
        plate.addRect(block(2.5, 6.5, 11, 4))
        context.fill(plate, with: .color(Self.plate))

        for part in [block(10, 2, 1, 1), block(11, 3, 1, 1), block(10, 4, 1, 1)] {
            context.fill(Path(part), with: .color(Self.gold))
        }
        for x in [CGFloat(5), 9] {
            context.fill(Path(eye(x, cell: cell)), with: .color(Self.gold))
        }
    }

    private func eye(_ x: CGFloat, cell: CGFloat) -> CGRect {
        var high: CGFloat = 3
        var shift: CGFloat = 0
        switch mood {
        case .idle: high = 3
        case .listening: high = 3.6
        case .thinking:
            high = 2
            shift = looksRight ? 0.9 : -0.9
        }
        if blinking { high = 0.6 }
        let top: CGFloat = 8.5 - high / 2
        return CGRect(x: (x + shift) * cell, y: top * cell, width: 2 * cell, height: high * cell)
    }
}
