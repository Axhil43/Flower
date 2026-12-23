// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AppKit

/// A small floating button that opens the tutor. Drag it anywhere.
final class FlowbarMiniBot {
    static let shared = FlowbarMiniBot()

    private static let size: CGFloat = 48
    private var panel: NSPanel?

    private init() {}

    func sync() {
        guard FlowbarSettings.shared.miniBotEnabled else {
            panel?.orderOut(nil)
            panel?.close()
            panel = nil
            return
        }
        if panel == nil { panel = makePanel() }
        panel?.orderFrontRegardless()
    }

    /// Used while a screenshot is taken.
    func setHidden(_ hidden: Bool) {
        if hidden {
            panel?.orderOut(nil)
        } else {
            panel?.orderFrontRegardless()
        }
    }

    private func makePanel() -> NSPanel {
        let area = NSScreen.main?.visibleFrame ?? .zero
        let frame = NSRect(x: area.maxX - Self.size - 24, y: area.minY + 24, width: Self.size, height: Self.size)
        let panel = NSPanel(contentRect: frame, styleMask: [.nonactivatingPanel, .borderless],
                            backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.isFloatingPanel = true
        panel.level = FlowbarDimmingController.panelLevel
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        let view = FlowbarMiniBotView(frame: NSRect(x: 0, y: 0, width: Self.size, height: Self.size))
        view.toolTip = "Flower tutor: click to open, drag to move"
        panel.contentView = view
        return panel
    }
}

private final class FlowbarMiniBotView: NSView {
    private var startMouse = NSPoint.zero
    private var startOrigin = NSPoint.zero
    private var dragged = false

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        NSColor(srgbRed: 0.42, green: 0.55, blue: 1.0, alpha: 1).setFill()
        NSBezierPath(ovalIn: bounds).fill()
        let glyph = "✿" as NSString
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 24, weight: .semibold),
            .foregroundColor: NSColor.white
        ]
        let size = glyph.size(withAttributes: attributes)
        glyph.draw(at: NSPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2),
                   withAttributes: attributes)
    }

    override func mouseDown(with event: NSEvent) {
        startMouse = NSEvent.mouseLocation
        startOrigin = window?.frame.origin ?? .zero
        dragged = false
    }

    override func mouseDragged(with event: NSEvent) {
        let now = NSEvent.mouseLocation
        let dx = now.x - startMouse.x
        let dy = now.y - startMouse.y
        if abs(dx) + abs(dy) > 4 { dragged = true }
        if dragged { window?.setFrameOrigin(NSPoint(x: startOrigin.x + dx, y: startOrigin.y + dy)) }
    }

    override func mouseUp(with event: NSEvent) {
        if !dragged { FlowbarSideDockController.shared.show(tab: .teach) }
    }
}
