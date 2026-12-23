// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AppKit
import SwiftUI

enum FlowbarAnnotateTool: String, CaseIterable, Identifiable {
    case pen
    case highlighter
    case arrow
    case rect

    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .pen: return "pencil.tip"
        case .highlighter: return "highlighter"
        case .arrow: return "arrow.up.right"
        case .rect: return "rectangle"
        }
    }
}

struct FlowbarStroke: Identifiable {
    let id = UUID()
    let tool: FlowbarAnnotateTool
    let color: Color
    var points: [CGPoint]
}

/// Borderless windows refuse keyboard focus by default, which would break Esc.
private final class FlowbarAnnotationWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) {
        FlowbarScreenAnnotator.shared.close()
    }
}

/// Captures the current screen and opens a full-screen interactive annotation
/// overlay so users can mark up any region and send it straight to Claude, GPT,
/// Gemini, the R&D Group Chat, or the DC Server `#screenshots` channel.
final class FlowbarScreenAnnotator {
    static let shared = FlowbarScreenAnnotator()

    private var overlayWindow: NSWindow?
    private var capturing = false
    private init() {}

    func beginCaptureAndAnnotate() {
        // One annotation at a time.
        guard overlayWindow == nil, !capturing else { return }
        guard CGPreflightScreenCaptureAccess() else {
            _ = CGRequestScreenCaptureAccess()
            FlowbarSideDockController.shared.show(tab: .keys)
            return
        }
        capturing = true
        let pointer = NSEvent.mouseLocation
        let index = NSScreen.screens.firstIndex(where: { NSMouseInRect(pointer, $0.frame, false) }) ?? 0
        let wasVisible = FlowbarSideDockController.shared.isVisible
        let panics = FlowbarSideDockController.shared.panicCount
        if wasVisible { FlowbarSideDockController.shared.hide() }
        FlowbarMiniBot.shared.setHidden(true)
        FlowbarDimmingController.shared.suspend()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            guard panics == FlowbarSideDockController.shared.panicCount else {
                self?.capturing = false
                FlowbarDimmingController.shared.resume()
                return
            }
            self?.captureAndPresent(screenIndex: index)
        }
    }

    private func captureAndPresent(screenIndex: Int) {
        let tempURL = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("flowbar2-capture-\(UUID().uuidString).png")
        defer {
            capturing = false
            try? FileManager.default.removeItem(at: tempURL)
            FlowbarDimmingController.shared.resume()
            FlowbarMiniBot.shared.setHidden(false)
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        // screencapture numbers displays from 1, main display first.
        process.arguments = ["-x", "-t", "png", "-D", "\(screenIndex + 1)", tempURL.path]

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            NSSound.beep()
            return
        }

        guard let data = try? Data(contentsOf: tempURL), let image = NSImage(data: data) else {
            NSSound.beep()
            return
        }

        let screens = NSScreen.screens
        let screen = screens.indices.contains(screenIndex) ? screens[screenIndex] : screens[0]
        let window = FlowbarAnnotationWindow(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.level = .screenSaver
        window.isOpaque = true
        window.hasShadow = false
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let root = FlowbarAnnotatorOverlayView(
            backgroundImage: image,
            screenSize: screen.frame.size,
            onCancel: { [weak self] in
                self?.close()
            },
            onSend: { [weak self] pngData, destination in
                self?.close()
                if destination == "clipboard" {
                    let pb = NSPasteboard.general
                    pb.clearContents()
                    if let img = NSImage(data: pngData) { pb.writeObjects([img]) }
                    return
                }
                if destination == "server" {
                    FlowbarDCServerStore.shared.post(
                        channelId: "screenshots",
                        author: "You",
                        roleTag: "You",
                        text: "Annotated screenshot captured from screen.",
                        attachmentBase64PNG: pngData.base64EncodedString()
                    )
                    FlowbarSideDockController.shared.show(tab: .server)
                    return
                }
                let provider = FlowbarAIProvider(rawValue: destination) ?? .group
                FlowbarAIService.shared.attachScreenshot(pngData: pngData)
                FlowbarAIService.shared.activeProvider = provider
                FlowbarSideDockController.shared.show(tab: .chat)
            }
        )
        window.contentView = NSHostingView(rootView: root)
        overlayWindow = window
        window.setFrame(screen.frame, display: true)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func close() {
        overlayWindow?.orderOut(nil)
        overlayWindow?.close()
        overlayWindow = nil
    }
}

private struct FlowbarAnnotatorOverlayView: View {
    let backgroundImage: NSImage
    let screenSize: CGSize
    let onCancel: () -> Void
    let onSend: (Data, String) -> Void

    @State private var tool: FlowbarAnnotateTool = .pen
    @State private var color: Color = Color(red: 1.0, green: 0.25, blue: 0.30)
    @State private var strokes: [FlowbarStroke] = []
    @State private var activeStroke: FlowbarStroke?

    private let palette: [Color] = [
        Color(red: 1.0, green: 0.25, blue: 0.30),
        Color(red: 1.0, green: 0.82, blue: 0.16),
        Color(red: 0.22, green: 0.78, blue: 1.0),
        Color(red: 0.28, green: 0.90, blue: 0.45),
        .white
    ]

    var body: some View {
        ZStack(alignment: .top) {
            Image(nsImage: backgroundImage)
                .resizable()
                .frame(width: screenSize.width, height: screenSize.height)
                .overlay(Color.black.opacity(0.08))

            Canvas { context, _ in
                for stroke in strokes + (activeStroke.map { [$0] } ?? []) {
                    draw(stroke: stroke, in: &context)
                }
            }
            .frame(width: screenSize.width, height: screenSize.height)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { value in
                        if activeStroke == nil {
                            activeStroke = FlowbarStroke(tool: tool, color: color, points: [value.startLocation])
                        }
                        if tool == .arrow || tool == .rect {
                            activeStroke?.points = [value.startLocation, value.location]
                        } else {
                            activeStroke?.points.append(value.location)
                        }
                    }
                    .onEnded { _ in
                        if let done = activeStroke { strokes.append(done) }
                        activeStroke = nil
                    }
            )

            // Floating HUD Toolbar
            HStack(spacing: 10) {
                ForEach(FlowbarAnnotateTool.allCases) { item in
                    Button {
                        tool = item
                    } label: {
                        Image(systemName: item.symbol)
                            .font(.system(size: 13, weight: .semibold))
                            .frame(width: 28, height: 28)
                            .background(tool == item ? Color.accentColor : Color.white.opacity(0.12))
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 7))
                    }
                    .buttonStyle(.plain)
                }

                Divider().frame(height: 20).overlay(Color.white.opacity(0.25))

                ForEach(Array(palette.enumerated()), id: \.offset) { _, swatch in
                    Circle()
                        .fill(swatch)
                        .frame(width: 18, height: 18)
                        .overlay(Circle().stroke(Color.white, lineWidth: color == swatch ? 2 : 0))
                        .onTapGesture { color = swatch }
                }

                Divider().frame(height: 20).overlay(Color.white.opacity(0.25))

                Button("Undo") { if !strokes.isEmpty { strokes.removeLast() } }
                    .buttonStyle(.bordered)
                Button("Clear") { strokes.removeAll() }
                    .buttonStyle(.bordered)

                Divider().frame(height: 20).overlay(Color.white.opacity(0.25))

                Button("Ask R&D") { export(to: "group") }
                    .buttonStyle(.borderedProminent)
                Button("Claude") { export(to: "claude") }
                    .buttonStyle(.bordered)
                Button("GPT") { export(to: "gpt") }
                    .buttonStyle(.bordered)
                Button("Gemini") { export(to: "gemini") }
                    .buttonStyle(.bordered)
                Button("#screenshots") { export(to: "server") }
                    .buttonStyle(.bordered)
                Button("Copy") { export(to: "clipboard") }
                    .buttonStyle(.bordered)
                Button {
                    onCancel()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                }
                .buttonStyle(.bordered)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().stroke(Color.white.opacity(0.22), lineWidth: 1))
            .shadow(radius: 18)
            .padding(.top, 26)
        }
        .onExitCommand { onCancel() }
    }

    private func draw(stroke: FlowbarStroke, in context: inout GraphicsContext) {
        guard stroke.points.count >= 2 else { return }
        switch stroke.tool {
        case .pen:
            var path = Path()
            path.move(to: stroke.points[0])
            for pt in stroke.points.dropFirst() { path.addLine(to: pt) }
            context.stroke(path, with: .color(stroke.color), style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
        case .highlighter:
            var path = Path()
            path.move(to: stroke.points[0])
            for pt in stroke.points.dropFirst() { path.addLine(to: pt) }
            context.stroke(path, with: .color(stroke.color.opacity(0.38)), style: StrokeStyle(lineWidth: 18, lineCap: .round, lineJoin: .round))
        case .rect:
            let a = stroke.points[0]
            let b = stroke.points[1]
            let rect = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
            context.stroke(Path(roundedRect: rect, cornerRadius: 6), with: .color(stroke.color), lineWidth: 3.5)
        case .arrow:
            let start = stroke.points[0]
            let end = stroke.points[1]
            var line = Path()
            line.move(to: start)
            line.addLine(to: end)
            context.stroke(line, with: .color(stroke.color), style: StrokeStyle(lineWidth: 4, lineCap: .round))

            let angle = atan2(end.y - start.y, end.x - start.x)
            let headLength: CGFloat = 18
            let p1 = CGPoint(x: end.x - headLength * cos(angle - .pi / 6), y: end.y - headLength * sin(angle - .pi / 6))
            let p2 = CGPoint(x: end.x - headLength * cos(angle + .pi / 6), y: end.y - headLength * sin(angle + .pi / 6))
            var head = Path()
            head.move(to: end)
            head.addLine(to: p1)
            head.move(to: end)
            head.addLine(to: p2)
            context.stroke(head, with: .color(stroke.color), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        }
    }

    private func export(to destination: String) {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(screenSize.width),
            pixelsHigh: Int(screenSize.height),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )
        guard let rep, let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        let cg = ctx.cgContext
        backgroundImage.draw(in: CGRect(origin: .zero, size: screenSize))

        for stroke in strokes {
            guard stroke.points.count >= 2 else { continue }
            cg.setStrokeColor(NSColor(stroke.color).withAlphaComponent(stroke.tool == .highlighter ? 0.38 : 1.0).cgColor)
            cg.setLineCap(.round)
            cg.setLineJoin(.round)
            switch stroke.tool {
            case .pen, .highlighter:
                cg.setLineWidth(stroke.tool == .highlighter ? 18 : 3.5)
                let first = CGPoint(x: stroke.points[0].x, y: screenSize.height - stroke.points[0].y)
                cg.move(to: first)
                for p in stroke.points.dropFirst() {
                    cg.addLine(to: CGPoint(x: p.x, y: screenSize.height - p.y))
                }
                cg.strokePath()
            case .rect:
                cg.setLineWidth(3.5)
                let a = stroke.points[0], b = stroke.points[1]
                let r = CGRect(x: min(a.x, b.x), y: screenSize.height - max(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
                cg.stroke(r)
            case .arrow:
                cg.setLineWidth(4)
                let s = CGPoint(x: stroke.points[0].x, y: screenSize.height - stroke.points[0].y)
                let e = CGPoint(x: stroke.points[1].x, y: screenSize.height - stroke.points[1].y)
                cg.move(to: s)
                cg.addLine(to: e)
                let angle = atan2(e.y - s.y, e.x - s.x)
                let hl: CGFloat = 18
                cg.move(to: e)
                cg.addLine(to: CGPoint(x: e.x - hl * cos(angle - .pi / 6), y: e.y - hl * sin(angle - .pi / 6)))
                cg.move(to: e)
                cg.addLine(to: CGPoint(x: e.x - hl * cos(angle + .pi / 6), y: e.y - hl * sin(angle + .pi / 6)))
                cg.strokePath()
            }
        }
        NSGraphicsContext.restoreGraphicsState()

        guard let png = rep.representation(using: .png, properties: [:]) else { return }
        onSend(png, destination)
    }
}
