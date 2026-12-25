// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import SwiftUI

/// The outline of a rounded rock.
private struct BoulderShape: Shape {
    private static let corners: [(CGFloat, CGFloat)] = [
        (0.13, 0.67), (0.08, 0.46), (0.20, 0.24), (0.41, 0.12), (0.65, 0.13), (0.85, 0.28),
        (0.93, 0.51), (0.89, 0.73), (0.73, 0.88), (0.47, 0.91), (0.24, 0.86)
    ]

    func path(in rect: CGRect) -> Path {
        let points = Self.corners.map { CGPoint(x: rect.minX + $0.0 * rect.width, y: rect.minY + $0.1 * rect.height) }
        func middle(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
        var path = Path()
        path.move(to: middle(points[points.count - 1], points[0]))
        for index in points.indices {
            path.addQuadCurve(to: middle(points[index], points[(index + 1) % points.count]), control: points[index])
        }
        path.closeSubpath()
        return path
    }
}

/// Snow on top, with a melting edge.
private struct SnowCapShape: Shape {
    private static let edge: [(CGFloat, CGFloat)] = [
        (0.0, 0.40), (0.16, 0.37), (0.24, 0.47), (0.33, 0.35), (0.45, 0.33), (0.55, 0.43),
        (0.65, 0.32), (0.78, 0.34), (0.86, 0.44), (1.0, 0.38)
    ]

    func path(in rect: CGRect) -> Path {
        let points = Self.edge.map { CGPoint(x: rect.minX + $0.0 * rect.width, y: rect.minY + $0.1 * rect.height) }
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: points[0])
        for index in 1..<(points.count - 1) {
            let next = points[index + 1]
            let end = index == points.count - 2 ? next
                : CGPoint(x: (points[index].x + next.x) / 2, y: (points[index].y + next.y) / 2)
            path.addQuadCurve(to: end, control: points[index])
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.closeSubpath()
        return path
    }
}

/// Boulder's character. It blinks, rocks from side to side while thinking, and
/// opens its eyes wide while listening.
struct FlowerBotFace: View {
    enum Mood { case idle, listening, thinking }

    var size: CGFloat = 64
    var mood: Mood = .idle

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var blinking = false

    private static let glow = Color(red: 0.55, green: 0.97, blue: 0.90)

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: mood != .thinking || reduceMotion)) { context in
            let seconds = context.date.timeIntervalSinceReferenceDate
            let sway = mood == .thinking && !reduceMotion ? sin(seconds * 5) * 8 : 0
            rock.rotationEffect(.degrees(sway), anchor: UnitPoint(x: 0.5, y: 0.9))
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

    private var rock: some View {
        ZStack {
            BoulderShape()
                .fill(LinearGradient(colors: [Color(red: 0.66, green: 0.74, blue: 0.80),
                                              Color(red: 0.33, green: 0.42, blue: 0.51)],
                                     startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.3), radius: size * 0.04, y: size * 0.03)
            SnowCapShape()
                .fill(LinearGradient(colors: [.white, Color(red: 0.84, green: 0.92, blue: 0.98)],
                                     startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.46)))
                .clipShape(BoulderShape())
            // So the snow also shows on a white background.
            BoulderShape()
                .stroke(Color(red: 0.45, green: 0.57, blue: 0.67).opacity(0.7), lineWidth: max(size * 0.012, 0.5))

            Capsule()
                .fill(LinearGradient(colors: [Color(red: 0.10, green: 0.17, blue: 0.22),
                                              Color(red: 0.04, green: 0.08, blue: 0.12)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(Capsule().strokeBorder(.white.opacity(0.25), lineWidth: max(size * 0.012, 0.5)))
                .frame(width: size * 0.50, height: size * 0.27)
                .offset(y: size * 0.105)

            HStack(spacing: size * 0.20 - eye.width) {
                Capsule().fill(Self.glow).frame(width: eye.width, height: eye.height)
                Capsule().fill(Self.glow).frame(width: eye.width, height: eye.height)
            }
            .offset(y: size * 0.105)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.12), value: blinking)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: mood)
        }
        .frame(width: size, height: size)
    }

    private var eye: CGSize {
        switch mood {
        case .thinking: return CGSize(width: size * 0.08, height: size * 0.045)
        case .listening: return CGSize(width: size * 0.06, height: size * 0.17)
        case .idle: return CGSize(width: size * 0.06, height: size * (blinking ? 0.02 : 0.13))
        }
    }
}
