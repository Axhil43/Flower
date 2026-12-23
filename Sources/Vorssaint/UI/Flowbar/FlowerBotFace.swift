// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import SwiftUI

/// Six round petals and a filled middle, as one outline.
private struct BlossomShape: Shape {
    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        let center = CGPoint(x: rect.midX, y: rect.midY)
        func disc(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> CGRect {
            CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
        }
        var path = Path()
        path.addEllipse(in: disc(center.x, center.y, side * 0.3))
        for petal in 0..<6 {
            let angle = CGFloat(petal) * .pi / 3 - .pi / 2
            path.addEllipse(in: disc(center.x + cos(angle) * side * 0.235,
                                     center.y + sin(angle) * side * 0.235, side * 0.215))
        }
        return path
    }
}

/// Flower's character. It blinks, narrows its eyes and turns its petals while
/// thinking, and opens its eyes wide while listening.
struct FlowerBotFace: View {
    enum Mood { case idle, listening, thinking }

    var size: CGFloat = 64
    var mood: Mood = .idle

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var blinking = false

    var body: some View {
        ZStack {
            TimelineView(.animation(minimumInterval: 1 / 30, paused: mood != .thinking || reduceMotion)) { context in
                let seconds = context.date.timeIntervalSinceReferenceDate
                BlossomShape()
                    .rotation(.degrees(mood == .thinking && !reduceMotion
                                       ? (seconds * 70).truncatingRemainder(dividingBy: 360) : 0))
                    .fill(LinearGradient(
                        colors: [Color(red: 1, green: 0.70, blue: 0.78), Color(red: 0.95, green: 0.47, blue: 0.62),
                                 Color(red: 0.79, green: 0.31, blue: 0.54)],
                        startPoint: .top, endPoint: .bottom
                    ))
            }
            .shadow(color: .black.opacity(0.35), radius: size * 0.05, y: size * 0.03)

            Circle()
                .fill(LinearGradient(colors: [Color(red: 0.23, green: 0.16, blue: 0.25),
                                              Color(red: 0.09, green: 0.07, blue: 0.11)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(Circle().strokeBorder(.white.opacity(0.22), lineWidth: max(size * 0.015, 0.5)))
                .frame(width: size * 0.51, height: size * 0.51)

            HStack(spacing: size * 0.17 - eye.width) {
                Capsule().fill(.white).frame(width: eye.width, height: eye.height)
                Capsule().fill(.white).frame(width: eye.width, height: eye.height)
            }
            .offset(y: mood == .thinking ? 0 : -size * 0.02)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.12), value: blinking)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: mood)
        }
        .frame(width: size, height: size)
        .task(id: reduceMotion) {
            guard !reduceMotion else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64.random(in: 3_000_000_000...6_500_000_000))
                blinking = true
                try? await Task.sleep(nanoseconds: 130_000_000)
                blinking = false
            }
        }
        .accessibilityHidden(true)
    }

    private var eye: CGSize {
        switch mood {
        case .thinking: return CGSize(width: size * 0.075, height: size * 0.045)
        case .listening: return CGSize(width: size * 0.055, height: size * 0.17)
        case .idle: return CGSize(width: size * 0.055, height: size * (blinking ? 0.02 : 0.125))
        }
    }
}
