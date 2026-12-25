// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import SwiftUI

struct FlowbarSideDockView: View {
    @ObservedObject private var dock = FlowbarSideDockController.shared
    @ObservedObject private var settings = FlowbarSettings.shared
    @ObservedObject private var brightness = BrightnessService.shared
    @ObservedObject private var recorder = ScreenRecorderService.shared
    @ObservedObject private var wake = BoulderWake.shared
    @State private var showingMoreDisplay = false

    private var isTop: Bool { dock.activeEdge == .top }
    private var strip: CGFloat { isTop ? dock.notchHeight : 0 }

    /// Hanging from the notch, only the lower corners are round.
    private var outline: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: isTop ? 0 : 18, bottomLeadingRadius: isTop ? 26 : 18,
                               bottomTrailingRadius: isTop ? 26 : 18, topTrailingRadius: isTop ? 0 : 18, style: .continuous)
    }

    var body: some View {
        VStack(spacing: 0) {
            Color.black.frame(height: strip)
            header
                .onFlowerFrame()
                .background(LinearGradient(colors: [.black.opacity(isTop ? 1 : 0), .black.opacity(0)], startPoint: .top, endPoint: .bottom))
            tabBar.onFlowerFrame()

            Group {
                switch dock.selectedTab {
                case .map: FlowbarMapWheelView()
                case .chat: FlowbarAIChatView()
                case .code: BoulderCodeView()
                case .notes: BoulderNotesView()
                case .teach: FlowbarTeachView()
                case .server: FlowbarDCServerView()
                case .tutors: FlowbarTutorsView()
                case .tools: FlowbarToolsView()
                case .apps: FlowbarQuickAppsView()
                case .keys: FlowbarSettingsView()
                }
            }
            .padding(.top, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottom) { feedback }
            // Room for the snow on the ground, so it covers nothing.
            .padding(.bottom, settings.snowEnabled ? FlowerSnow.groundHeight : 0)
            .flowerInterior()
            .background(GeometryReader { area in
                Color.clear
                    .onAppear { FlowerSnow.shared.place(in: area.frame(in: .global)) }
                    .onChange(of: area.frame(in: .global)) { _, frame in FlowerSnow.shared.place(in: frame) }
            })
            .padding(.horizontal, FlowerStyle.gap)

            displayControls.onFlowerFrame()
        }
        .background(FlowerStyle.accent)
        .overlay(alignment: .top) { if settings.lightsEnabled { FlowerGarland().padding(.top, strip) } }
        .overlay(Color.black.opacity(settings.panelDimming * 0.6).allowsHitTesting(false))
        .clipShape(outline)
        .overlay(outline.stroke(Color.white.opacity(isTop ? 0.12 : 0.25), lineWidth: 1).allowsHitTesting(false))
    }

    private var header: some View {
        HStack(spacing: 4) {
            if isTop, NotchSupport.isEnabled() {
                FlowerIconButton(symbol: "chevron.left", help: "Back to sound, apps, timer and the rest of the notch") {
                    dock.hide()
                    NotchService.shared.open()
                }
            }
            FlowerBotFace(size: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text("Boulder")
                    .font(.system(size: 15, weight: .semibold))
                Text(settings.configuredModelCount == 1 ? "1 AI connected" : "\(settings.configuredModelCount) AIs connected")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Group { tools }
            FlowerIconButton(symbol: "xmark", help: "Close (Esc or ⌥⌘S)") {
                dock.hide()
            }
        }
        .padding(.horizontal, FlowerStyle.pad)
        .padding(.top, settings.lightsEnabled ? 20 : 12)
        .padding(.bottom, 10)
    }

    @ViewBuilder
    private var tools: some View {
        FlowerIconButton(symbol: wake.isOn ? "ear.fill" : "ear", help: wake.isOn ? "“Hey Boulder” is on" : "Listen for “Hey Boulder”",
                         active: wake.isOn) {
            wake.isOn.toggle()
        }
        FlowerIconButton(symbol: "snowflake", help: settings.snowEnabled ? "Stop the snow" : "Let it snow",
                         active: settings.snowEnabled) {
            dock.run(.snow)
        }
        FlowerIconButton(symbol: "pencil.and.outline", help: "Annotate the screen (⌥⌘A)") {
            dock.run(.annotate)
        }
        FlowerIconButton(symbol: "eye", help: "Watch the window in front and tell me when it's done (⌃⌥W)") {
            dock.run(.watch)
        }
        FlowerIconButton(symbol: recorder.isRecording ? "stop.circle.fill" : "record.circle",
                         help: recorder.isRecording ? "Stop recording" : "Record the screen",
                         active: recorder.isRecording) {
            dock.run(.record)
        }
        FlowerIconButton(
            symbol: isTop ? "sidebar.right" : "rectangle.topthird.inset.filled",
            help: isTop ? "Move to the side" : "Move to the notch"
        ) {
            dock.run(.move(isTop ? .right : .top))
        }
        FlowerIconButton(symbol: "gearshape", help: "Settings", active: dock.selectedTab == .keys) {
            dock.selectedTab = .keys
        }
    }

    private var tabBar: some View {
        HStack(spacing: 1) {
            ForEach(FlowbarSideTab.allCases.filter { $0 != .keys }) { tab in
                let selected = dock.selectedTab == tab
                Button {
                    if !selected { FlowerHaptics.tap() }
                    dock.selectedTab = tab
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 13, weight: .medium))
                            .frame(height: 16)
                        Text(tab.label)
                            .font(.system(size: 9.5, weight: selected ? .semibold : .regular))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .foregroundStyle(Color.white.opacity(selected ? 1 : 0.75))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(selected ? Color.white.opacity(0.22) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 9)
    }

    @ViewBuilder
    private var feedback: some View {
        if let text = dock.commandFeedback {
            Text(text)
                .font(.system(size: 11, weight: .medium))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(.regularMaterial, in: Capsule())
                .padding(10)
                .allowsHitTesting(false)
        }
    }

    // MARK: - Display controls

    private var displays: [BrightnessDisplay] {
        brightness.displays.filter { $0.isActive && $0.method != nil }
    }

    private var displayControls: some View {
        VStack(spacing: 8) {
            slider("Dim", symbol: "moon", value: $settings.screenDimming,
                   range: 0...FlowbarDimmingController.maximumDim)

            ForEach(displays) { display in
                slider(displays.count > 1 ? display.label : "Bright", symbol: "sun.max",
                       value: Binding(
                        get: { display.brightness },
                        set: { brightness.setBrightness($0, for: display.id) }
                       ),
                       range: 0...1)
            }

            if showingMoreDisplay {
                slider("Warmth", symbol: "flame", value: $settings.warmTint,
                       range: 0...FlowbarDimmingController.maximumWarmth)
                slider("Panel", symbol: "sidebar.right", value: $settings.panelDimming, range: 0...0.85)
            }

            HStack(spacing: 6) {
                FlowerSegments(
                    options: Self.presets.indices.map { (value: $0, label: Self.presets[$0].name) },
                    selection: Self.presets.indices.first {
                        abs(settings.screenDimming - Self.presets[$0].dim) < 0.01
                            && abs(settings.warmTint - Self.presets[$0].warm) < 0.01
                    }
                ) { index in
                    dock.run(.mode(FlowbarMode.allCases[index]))
                }
                FlowerIconButton(symbol: "slider.horizontal.3", help: "Warmth and panel dim",
                                 active: showingMoreDisplay) {
                    showingMoreDisplay.toggle()
                }
            }
        }
        .padding(.horizontal, FlowerStyle.pad)
        .padding(.vertical, 10)
    }

    private static let presets = FlowbarMode.allCases.map { (name: $0.label, dim: $0.dim, warm: $0.warm) }

    private func slider(_ title: String, symbol: String, value: Binding<Double>,
                        range: ClosedRange<Double>) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .frame(width: 16)
            Text(title)
                .font(.system(size: 11))
                .lineLimit(1)
                .frame(width: 58, alignment: .leading)
            Slider(value: value, in: range)
                .controlSize(.small)
                .tint(.white)
                .accessibilityLabel(title)
                .onChange(of: Int((value.wrappedValue * 4).rounded(.down))) { _, _ in FlowerHaptics.step() }
            Text("\(Int((value.wrappedValue * 100).rounded()))%")
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 34, alignment: .trailing)
        }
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
