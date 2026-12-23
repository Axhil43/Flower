// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Flower's layered mark, shared by the dock and the compact assistant.
struct FlowerAvatar: View {
    var size: CGFloat = 42

    var body: some View {
        ZStack {
            Circle()
                .fill(LinearGradient(colors: [.init(red: 0.19, green: 0.13, blue: 0.53),
                                               .init(red: 0.44, green: 0.27, blue: 0.94),
                                               .init(red: 0.12, green: 0.55, blue: 0.96)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            ForEach(0..<6) { index in
                Ellipse()
                    .fill(LinearGradient(colors: [.white.opacity(0.94), .init(red: 0.56, green: 0.72, blue: 1)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: size * 0.23, height: size * 0.43)
                    .offset(y: -size * 0.18)
                    .rotationEffect(.degrees(Double(index) * 60))
            }
            Circle()
                .fill(Color(red: 0.34, green: 0.27, blue: 0.83))
                .frame(width: size * 0.16, height: size * 0.16)
        }
        .frame(width: size, height: size)
        .overlay(Circle().stroke(.white.opacity(0.34), lineWidth: 1))
        .accessibilityLabel("Flower")
    }
}

struct FlowerSuggestion: Identifiable {
    let title: String
    let subtitle: String
    let symbol: String
    let tutor: String
    let prompt: String
    var id: String { title }

    static let examples = [
        FlowerSuggestion(title: "Study tutor", subtitle: "Learn a topic step by step", symbol: "graduationcap.fill",
                         tutor: "Study Tutor", prompt: "Teach me this topic step by step. Start by asking what I am studying."),
        FlowerSuggestion(title: "Screen explainer", subtitle: "Annotate a screen and ask Flower", symbol: "pencil.and.outline",
                         tutor: "Screen Explainer", prompt: "Explain the annotated parts of this screenshot."),
        FlowerSuggestion(title: "Task planner", subtitle: "Turn a goal into a study plan", symbol: "calendar.badge.clock",
                         tutor: "Task Planner", prompt: "Help me make a realistic study plan for my goal.")
    ]
}
