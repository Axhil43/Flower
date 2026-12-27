// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import SwiftUI

/// Boulder's window: a sidebar on the left, the chosen page beside it.
struct FlowbarSideDockView: View {
    @ObservedObject private var dock = FlowbarSideDockController.shared
    @ObservedObject private var settings = FlowbarSettings.shared
    @ObservedObject private var brightness = BrightnessService.shared
    @ObservedObject private var recorder = ScreenRecorderService.shared
    @ObservedObject private var wake = BoulderWake.shared
    @ObservedObject private var motion = BoulderMotion.shared
    @AppStorage("boulder.sidebar") private var showsSidebar = true
    @State private var showsDrawer = false
    @State private var showsDisplay = false
    @State private var isWide = true

    private var isTop: Bool { dock.activeEdge == .top }
    private var strip: CGFloat { isTop ? dock.notchHeight : 0 }

    /// Hanging from the notch, only the lower corners are round.
    private var outline: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: isTop ? 0 : 16, bottomLeadingRadius: isTop ? 26 : 16,
                               bottomTrailingRadius: isTop ? 26 : 16, topTrailingRadius: isTop ? 0 : 16, style: .continuous)
    }

    var body: some View {
        VStack(spacing: 0) {
            Color.black.frame(height: strip)
            HStack(spacing: 0) {
                if isWide, showsSidebar { BoulderSidebar { setSidebar(false) } }
                VStack(spacing: 0) {
                    bar
                    page
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .overlay(alignment: .leading) { if !isWide, showsDrawer { drawer } }
        }
        .background(GeometryReader { area in
            Color.clear
                .onAppear { isWide = area.size.width > 700 }
                .onChange(of: area.size.width) { _, width in isWide = width > 700 }
        })
        .background(FlowerStyle.page)
        .tint(FlowerStyle.accent)
        .environment(\.colorScheme, .dark)
        .overlay(Color.black.opacity(settings.panelDimming * 0.6).allowsHitTesting(false))
        .clipShape(outline)
        .overlay(outline.stroke(Color.white.opacity(0.12), lineWidth: 1).allowsHitTesting(false))
    }

    private func setSidebar(_ on: Bool) {
        withAnimation(.easeOut(duration: 0.18)) {
            if isWide { showsSidebar = on } else { showsDrawer = on }
        }
    }

    private var drawer: some View {
        ZStack(alignment: .leading) {
            Color.black.opacity(0.4).contentShape(Rectangle()).onTapGesture { setSidebar(false) }
            BoulderSidebar { setSidebar(false) }.transition(.move(edge: .leading))
        }
        .onChange(of: dock.selectedTab) { _, _ in setSidebar(false) }
    }

    private var bar: some View {
        HStack(spacing: 2) {
            if !(isWide && showsSidebar) { FlowerIconButton(symbol: "sidebar.left", help: "Show the sidebar") { setSidebar(true) } }
            if NotchSupport.isEnabled() {
                FlowerIconButton(symbol: "chevron.left", help: "Sound, apps, timer and the rest of the notch") {
                    dock.hide()
                    NotchService.shared.open()
                }
            }
            if dock.selectedTab != .chat { Text(dock.selectedTab.label).font(.system(size: 13, weight: .semibold)).padding(.leading, 6) }
            Spacer()
            Group { tools }
            FlowerIconButton(symbol: "xmark", help: "Close (Esc or ⌥⌘S)") { dock.hide() }
        }
        .padding(.horizontal, 10)
        .frame(height: 44)
        .background(BoulderDragArea())
    }

    @ViewBuilder
    private var tools: some View {
        FlowerIconButton(symbol: wake.isOn ? "ear.fill" : "ear", help: wake.isOn ? "Listening for “Boulder”" : "Listen for “Boulder”", active: wake.isOn) {
            wake.isOn.toggle()
        }
        FlowerIconButton(symbol: motion.isOn ? "hand.raised.fill" : "hand.raised", help: "Control your Mac with hand signs", active: motion.isOn) {
            dock.selectedTab = .motion
        }
        FlowerIconButton(symbol: "pencil.and.outline", help: "Annotate the screen (⌥⌘A)") { dock.run(.annotate) }
        FlowerIconButton(symbol: "eye", help: "Watch the window in front and tell me when it's done (⌃⌥W)") { dock.run(.watch) }
        FlowerIconButton(symbol: recorder.isRecording ? "stop.circle.fill" : "record.circle",
                         help: recorder.isRecording ? "Stop recording" : "Record the screen", active: recorder.isRecording) {
            dock.run(.record)
        }
        FlowerIconButton(symbol: "moon", help: "Dim, focus, study and night", active: showsDisplay) { showsDisplay.toggle() }
            .popover(isPresented: $showsDisplay, arrowEdge: .bottom) {
                displayControls.frame(width: 320).environment(\.colorScheme, .dark).background(FlowerStyle.side)
            }
    }

    private var page: some View {
        Group {
            switch dock.selectedTab {
            case .chat: FlowbarAIChatView()
            case .map: FlowbarMapWheelView()
            case .code: BoulderCodeView().frame(maxWidth: 900)
            case .projects: BoulderProjectsView().frame(maxWidth: 820)
            case .notes: BoulderLibraryView().frame(maxWidth: 820)
            case .plugins: BoulderPluginsView().frame(maxWidth: 720)
            case .teach: FlowbarTeachView().frame(maxWidth: 820)
            case .server: FlowbarDCServerView()
            case .tutors: FlowbarTutorsView().frame(maxWidth: 820)
            case .tools: FlowbarToolsView().frame(maxWidth: 720)
            case .apps: FlowbarQuickAppsView().frame(maxWidth: 900)
            case .motion: BoulderMotionView().frame(maxWidth: 760)
            case .keys: FlowbarSettingsView().frame(maxWidth: 720)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .bottom) { feedback }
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

            slider("Warmth", symbol: "flame", value: $settings.warmTint, range: 0...FlowbarDimmingController.maximumWarmth)
            slider("Panel", symbol: "macwindow", value: $settings.panelDimming, range: 0...0.85)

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
            }
        }
        .padding(.horizontal, FlowerStyle.pad)
        .padding(.vertical, 14)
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
