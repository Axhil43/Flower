// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import SwiftUI

/// Interactive radial "Map Wheel" inspired by Fortnite's quick-select map:
/// hovering any node previews its live status, model badge, and breakdown;
/// clicking jumps directly into the separate chat, R&D group room, DC Server,
/// Tutors, Screen Annotator, or Quick Apps.
struct FlowbarMapWheelView: View {
    @ObservedObject private var dock = FlowbarSideDockController.shared
    @ObservedObject private var ai = FlowbarAIService.shared
    @ObservedObject private var settings = FlowbarSettings.shared
    @ObservedObject private var server = FlowbarDCServerStore.shared
    @State private var hoveredID: String?

    private struct MapNode: Identifiable {
        let id: String
        let title: String
        let subtitle: String
        let angleDeg: Double
        let color: Color
        let iconName: String?
        let sfSymbol: String
        let badge: String
        let action: () -> Void
    }

    private var nodes: [MapNode] {
        [
            MapNode(
                id: "claude",
                title: "Claude",
                subtitle: settings.hasKey(for: .claude) ? "API Ready · \(settings.claudeModel)" : "Add Anthropic API key in Settings",
                angleDeg: -90,
                color: FlowbarAIProvider.claude.accentColor,
                iconName: "FlowbarClaude",
                sfSymbol: "sparkles",
                badge: "\(ai.messages(for: .claude).count)",
                action: { ai.activeProvider = .claude; dock.selectedTab = .chat }
            ),
            MapNode(
                id: "gpt",
                title: "GPT",
                subtitle: settings.hasKey(for: .gpt) ? "API Ready · \(settings.openAIModel)" : "Add OpenAI API key in Settings",
                angleDeg: -38,
                color: FlowbarAIProvider.gpt.accentColor,
                iconName: "FlowbarChatGPT",
                sfSymbol: "brain.head.profile",
                badge: "\(ai.messages(for: .gpt).count)",
                action: { ai.activeProvider = .gpt; dock.selectedTab = .chat }
            ),
            MapNode(
                id: "gemini",
                title: "Gemini",
                subtitle: settings.hasKey(for: .gemini) ? "API Ready · \(settings.geminiModel)" : "Add Google Gemini key in Settings",
                angleDeg: 14,
                color: FlowbarAIProvider.gemini.accentColor,
                iconName: "FlowbarGemini",
                sfSymbol: "atom",
                badge: "\(ai.messages(for: .gemini).count)",
                action: { ai.activeProvider = .gemini; dock.selectedTab = .chat }
            ),
            MapNode(
                id: "server",
                title: "Server",
                subtitle: server.isUnlocked ? "\(server.channels.count) channels · \(server.messages.count) posts" : "Locked. Opens with Touch ID or your password.",
                angleDeg: 66,
                color: Color(red: 0.35, green: 0.40, blue: 0.95),
                iconName: nil,
                sfSymbol: "number.square.fill",
                badge: server.isUnlocked ? "#\(server.channels.count)" : "🔒",
                action: { dock.selectedTab = .server }
            ),
            MapNode(
                id: "apps",
                title: "Apps",
                subtitle: "Brave, ChatGPT, Khan, IXL, Duolingo, Spotify...",
                angleDeg: 118,
                color: Color(red: 0.98, green: 0.56, blue: 0.22),
                iconName: nil,
                sfSymbol: "square.grid.2x2.fill",
                badge: "\(FlowbarQuickApp.catalog.count)",
                action: { dock.selectedTab = .apps }
            ),
            MapNode(
                id: "annotate",
                title: "Annotate",
                subtitle: "Mark up screen in real time & ask AI (⌥⌘A)",
                angleDeg: 170,
                color: Color(red: 0.95, green: 0.28, blue: 0.44),
                iconName: nil,
                sfSymbol: "pencil.and.outline",
                badge: "LIVE",
                action: { FlowbarScreenAnnotator.shared.beginCaptureAndAnnotate() }
            ),
            MapNode(
                id: "tutors",
                title: "Agents",
                subtitle: "\(settings.allTutors.count) specialized AI agents & coaches",
                angleDeg: 222,
                color: Color(red: 0.68, green: 0.42, blue: 0.98),
                iconName: nil,
                sfSymbol: "graduationcap.fill",
                badge: "\(settings.allTutors.count)",
                action: { dock.selectedTab = .tutors }
            )
        ]
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                // Radial Map Canvas
                ZStack {
                    // Subtle tactical rings
                    Circle()
                        .stroke(FlowerStyle.fill, lineWidth: 1)
                        .frame(width: 268, height: 268)
                    Circle()
                        .stroke(FlowerStyle.fill, style: StrokeStyle(lineWidth: 1, dash: [4, 6]))
                        .frame(width: 228, height: 228)
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [Color.accentColor.opacity(0.18), Color.clear],
                                center: .center,
                                startRadius: 10,
                                endRadius: 140
                            )
                        )
                        .frame(width: 280, height: 280)

                    // Connector lines from center to hovered/all nodes
                    Canvas { context, size in
                        let center = CGPoint(x: size.width / 2, y: size.height / 2)
                        let radius: CGFloat = 112
                        for node in nodes {
                            let rad = node.angleDeg * .pi / 180
                            let pt = CGPoint(
                                x: center.x + cos(rad) * radius,
                                y: center.y + sin(rad) * radius
                            )
                            var path = Path()
                            path.move(to: center)
                            path.addLine(to: pt)
                            let isHot = hoveredID == node.id
                            context.stroke(
                                path,
                                with: .color(isHot ? node.color.opacity(0.85) : Color.primary.opacity(0.14)),
                                lineWidth: isHot ? 2.5 : 1
                            )
                        }
                    }
                    .frame(width: 300, height: 300)

                    // Center Hub: R&D Group Chat
                    Button {
                        ai.activeProvider = .group
                        dock.selectedTab = .chat
                    } label: {
                        let isHot = hoveredID == "group"
                        VStack(spacing: 4) {
                            Image(systemName: "point.3.connected.trianglepath.dotted")
                                .font(.system(size: 22, weight: .bold))
                                .foregroundStyle(.white)
                            Text("R&D HUB")
                                .font(.system(size: 10.5, weight: .heavy))
                                .foregroundStyle(.white)
                            Text("All Models")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(.white.opacity(0.82))
                        }
                        .frame(width: 90, height: 90)
                        .background(
                            LinearGradient(
                                colors: [Color(red: 0.25, green: 0.50, blue: 1.0), Color(red: 0.58, green: 0.32, blue: 0.96)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            in: Circle()
                        )
                        .overlay(Circle().stroke(Color.white.opacity(isHot ? 0.9 : 0.35), lineWidth: isHot ? 2.5 : 1.5))
                        .shadow(color: Color.accentColor.opacity(isHot ? 0.7 : 0.35), radius: isHot ? 18 : 10)
                        .scaleEffect(isHot ? 1.08 : 1.0)
                    }
                    .buttonStyle(.plain)
                    .onHover { over in
                        withAnimation(.spring(response: 0.22, dampingFraction: 0.72)) {
                            hoveredID = over ? "group" : nil
                        }
                    }

                    // Outer Map Nodes
                    ForEach(nodes) { node in
                        let rad = node.angleDeg * .pi / 180
                        let radius: CGFloat = 112
                        let isHot = hoveredID == node.id
                        Button {
                            node.action()
                        } label: {
                            VStack(spacing: 3) {
                                ZStack(alignment: .topTrailing) {
                                    ZStack {
                                        Circle()
                                            .fill(node.color.opacity(isHot ? 0.36 : 0.18))
                                            .frame(width: 48, height: 48)
                                        Circle()
                                            .stroke(node.color.opacity(isHot ? 1.0 : 0.55), lineWidth: isHot ? 2.2 : 1.2)
                                            .frame(width: 48, height: 48)
                                        if let iconName = node.iconName, let img = FlowbarIconLoader.image(named: iconName) {
                                            Image(nsImage: img)
                                                .resizable()
                                                .scaledToFit()
                                                .frame(width: 24, height: 24)
                                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                        } else {
                                            Image(systemName: node.sfSymbol)
                                                .font(.system(size: 18, weight: .semibold))
                                                .foregroundStyle(node.color)
                                        }
                                    }
                                    Text(node.badge)
                                        .font(.system(size: 10, weight: .heavy))
                                        .padding(.horizontal, 4)
                                        .padding(.vertical, 1)
                                        .background(node.color, in: Capsule())
                                        .foregroundStyle(.white)
                                        .offset(x: 6, y: -4)
                                }
                                Text(node.title)
                                    .font(.system(size: 10.5, weight: .bold))
                                    .foregroundStyle(.primary)
                            }
                            .scaleEffect(isHot ? 1.14 : 1.0)
                        }
                        .buttonStyle(.plain)
                        .offset(x: cos(rad) * radius, y: sin(rad) * radius)
                        .onHover { over in
                            withAnimation(.spring(response: 0.22, dampingFraction: 0.72)) {
                                hoveredID = over ? node.id : nil
                            }
                        }
                    }
                }
                .frame(height: 310)

                // Live Hover Preview Card
                previewCard

                // Quick Separate Chats Strip
                VStack(alignment: .leading, spacing: 6) {
                    Text("SEPARATE CHATS")
                        .font(.system(size: 10.5, weight: .heavy))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 2)

                    HStack(spacing: 6) {
                        ForEach(FlowbarAIProvider.allCases) { provider in
                            Button {
                                ai.activeProvider = provider
                                dock.selectedTab = .chat
                            } label: {
                                VStack(spacing: 4) {
                                    Circle()
                                        .fill(provider.accentColor.opacity(0.22))
                                        .frame(width: 30, height: 30)
                                        .overlay(
                                            Image(systemName: provider.sfSymbol)
                                                .font(.system(size: 13, weight: .semibold))
                                                .foregroundStyle(provider.accentColor)
                                        )
                                    Text(provider.shortName)
                                        .font(.system(size: 10.5, weight: .bold))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.6)
                                    Circle()
                                        .fill(settings.hasKey(for: provider) ? Color.green : Color.orange.opacity(0.75))
                                        .frame(width: 5, height: 5)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(FlowerStyle.fill, in: RoundedRectangle(cornerRadius: 11))
                                .overlay(RoundedRectangle(cornerRadius: 11).stroke(provider.accentColor.opacity(0.25), lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(14)
        }
    }

    private var previewCard: some View {
        let info: (title: String, detail: String, color: Color) = {
            if hoveredID == "group" {
                return ("R&D Group Chat", "Send one prompt to Claude, GPT, and Gemini in parallel — plus optional synthesis round.", FlowbarAIProvider.group.accentColor)
            }
            if let node = nodes.first(where: { $0.id == hoveredID }) {
                return (node.title, node.subtitle, node.color)
            }
            return ("Hover any node on the map", "Jump straight into Claude, GPT, Gemini, the R&D Group Chat, DC Server, Tutors, or real-time Screen Annotate.", .accentColor)
        }()

        return HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 3)
                .fill(info.color)
                .frame(width: 4, height: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(info.title)
                    .font(.system(size: 12, weight: .bold))
                Text(info.detail)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer()
        }
        .padding(10)
        .background(FlowerStyle.fill, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(info.color.opacity(0.25), lineWidth: 1))
    }
}
