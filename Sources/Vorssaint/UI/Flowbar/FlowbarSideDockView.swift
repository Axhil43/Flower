// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import SwiftUI

struct FlowbarSideDockView: View {
    @ObservedObject private var dock = FlowbarSideDockController.shared
    @ObservedObject private var settings = FlowbarSettings.shared
    @ObservedObject private var ai = FlowbarAIService.shared
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 0) {
            header
            tabBar
            Divider().opacity(0.25)

            Group {
                switch dock.selectedTab {
                case .map:
                    FlowbarMapWheelView()
                case .chat:
                    FlowbarAIChatView()
                case .server:
                    FlowbarDCServerView()
                case .privateChat:
                    FlowerPrivateChatView()
                case .tutors:
                    FlowbarTutorsView()
                case .whiteboard:
                    FlowerWhiteboardView()
                case .apps:
                    FlowbarQuickAppsView()
                case .keys:
                    FlowbarSettingsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider().opacity(0.25)
            dimmingFooter
        }
        .background(
            ZStack {
                LinearGradient(colors: [Color(red: 0.075, green: 0.09, blue: 0.16),
                                        Color(red: 0.045, green: 0.055, blue: 0.10)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                Color.black.opacity(settings.panelDimming * 0.35)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(LinearGradient(colors: [Color(red: 0.35, green: 0.42, blue: 0.88).opacity(0.9),
                                                Color.white.opacity(0.13)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.42), radius: 22, x: 0, y: 8)
        .environment(\.colorScheme, .dark)
    }

    private var header: some View {
        HStack(spacing: 8) {
            FlowerAvatar(size: 30)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 5) {
                    Text("Flower")
                        .font(.system(size: 13, weight: .bold))
                    Text("SIDE HUB")
                        .font(.system(size: 8.5, weight: .heavy))
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 1.5)
                        .background(Color.accentColor.opacity(0.22), in: Capsule())
                        .foregroundStyle(Color.accentColor)
                }
                Text("⌃⌥S side hub · ⌃⌥F quick ask")
                    .font(.system(size: 9.5))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 4)

            // Screen Annotate Button
            Button {
                FlowbarScreenAnnotator.shared.beginCaptureAndAnnotate()
            } label: {
                Image(systemName: "pencil.and.outline")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 26, height: 26)
                    .background(PanelSurface.controlFill(for: colorScheme), in: RoundedRectangle(cornerRadius: 7))
            }
            .buttonStyle(.plain)
            .help("Capture & annotate screen (⌥⌘A)")

            // Flip Edge Button (Left / Right)
            Button {
                let next: FlowbarDockEdge = dock.activeEdge == .left ? .right : .left
                settings.dockEdge = next
                dock.show(edge: next)
            } label: {
                Image(systemName: dock.activeEdge == .left ? "sidebar.right" : "sidebar.left")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 26, height: 26)
                    .background(PanelSurface.controlFill(for: colorScheme), in: RoundedRectangle(cornerRadius: 7))
            }
            .buttonStyle(.plain)
            .help("Move Side Hub to the other edge")

            // Pin Button
            Button {
                settings.isPinned.toggle()
            } label: {
                Image(systemName: settings.isPinned ? "pin.fill" : "pin")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(settings.isPinned ? Color.accentColor : Color.primary)
                    .frame(width: 26, height: 26)
                    .background(
                        settings.isPinned ? Color.accentColor.opacity(0.2) : PanelSurface.controlFill(for: colorScheme),
                        in: RoundedRectangle(cornerRadius: 7)
                    )
            }
            .buttonStyle(.plain)
            .help(settings.isPinned ? "Pinned open" : "Auto-hide when cursor leaves")

            // Close Button
            Button {
                dock.hide()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .frame(width: 24, height: 24)
                    .background(PanelSurface.controlFill(for: colorScheme), in: Circle())
            }
            .buttonStyle(.plain)
            .help("Hide Side Hub (⌥⌘S)")
        }
        .padding(.horizontal, 12)
        .padding(.top, 11)
        .padding(.bottom, 8)
    }

    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(FlowbarSideTab.allCases) { tab in
                let selected = dock.selectedTab == tab
                Button {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                        dock.selectedTab = tab
                    }
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 11.5, weight: .semibold))
                        Text(tab.label)
                            .font(.system(size: 9.5, weight: selected ? .bold : .medium))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(
                        selected
                            ? Color.accentColor.opacity(0.22)
                            : Color.clear,
                        in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                    )
                    .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 8)
    }

    // Dual Dimming Control Bar (always accessible at the bottom of Side Hub)
    private var dimmingFooter: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "sun.min.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .frame(width: 16)
                Text("Screen Dim")
                    .font(.system(size: 10, weight: .semibold))
                    .frame(width: 68, alignment: .leading)
                Slider(value: $settings.screenDimming, in: 0...0.75)
                    .controlSize(.small)
                Text("\(Int(settings.screenDimming * 100))%")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .frame(width: 30, alignment: .trailing)
            }

            HStack(spacing: 8) {
                Image(systemName: "circle.lefthalf.filled")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .frame(width: 16)
                Text("Panel Dim")
                    .font(.system(size: 10, weight: .semibold))
                    .frame(width: 68, alignment: .leading)
                Slider(value: $settings.panelDimming, in: 0...0.85)
                    .controlSize(.small)
                Text("\(Int(settings.panelDimming * 100))%")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .frame(width: 30, alignment: .trailing)
            }

            HStack(spacing: 6) {
                dimPreset("Clear", screen: 0, warm: 0)
                dimPreset("Focus", screen: 0.25, warm: 0.08)
                dimPreset("Study", screen: 0.45, warm: 0.16)
                dimPreset("Night", screen: 0.65, warm: 0.28)
                Spacer()
                Toggle(isOn: Binding(
                    get: { settings.warmTint > 0.02 },
                    set: { settings.warmTint = $0 ? 0.22 : 0 }
                )) {
                    Image(systemName: "moon.stars.fill")
                        .font(.system(size: 10))
                }
                .toggleStyle(.button)
                .controlSize(.mini)
                .help("Warm night tint")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(Color.black.opacity(colorScheme == .dark ? 0.18 : 0.04))
    }

    private func dimPreset(_ label: String, screen: Double, warm: Double) -> some View {
        let active = abs(settings.screenDimming - screen) < 0.04
        return Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                settings.screenDimming = screen
                settings.warmTint = warm
            }
        } label: {
            Text(label)
                .font(.system(size: 9.5, weight: .semibold))
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(active ? Color.accentColor.opacity(0.28) : PanelSurface.controlFill(for: colorScheme), in: Capsule())
                .foregroundStyle(active ? Color.accentColor : Color.secondary)
        }
        .buttonStyle(.plain)
    }
}

/// Native macOS translucent vibrancy wrapper.
struct VisualEffectBackground: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode

    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material
        v.blendingMode = blendingMode
        v.state = .active
        return v
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}
