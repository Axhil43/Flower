// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AppKit

/// Draws a click-through dimming veil and warm tint over every display. It is
/// capped so the screen can never be dimmed to black.
final class FlowbarDimmingController {
    static let shared = FlowbarDimmingController()

    static let maximumDim = 0.75
    static let maximumWarmth = 0.45
    static let veilLevel = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
    static let panelLevel = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 2)

    private var overlayWindows: [NSWindow] = []
    private var screenObserver: NSObjectProtocol?
    private var suspended = false

    private init() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.apply(
                dim: FlowbarSettings.shared.screenDimming,
                warmTint: FlowbarSettings.shared.warmTint
            )
        }
    }

    func apply(dim: Double, warmTint: Double) {
        DispatchQueue.main.async { [weak self] in
            self?.render(dim: dim, warmTint: warmTint)
        }
    }

    /// Takes the veil down for a moment, so screenshots are not darkened.
    func suspend() {
        suspended = true
        tearDown()
    }

    func resume() {
        suspended = false
        apply(dim: FlowbarSettings.shared.screenDimming, warmTint: FlowbarSettings.shared.warmTint)
    }

    func reset() {
        FlowbarSettings.shared.screenDimming = 0
        FlowbarSettings.shared.warmTint = 0
    }

    private func render(dim: Double, warmTint: Double) {
        guard !suspended else { return }
        let black = min(max(dim, 0), Self.maximumDim)
        let warm = min(max(warmTint, 0), Self.maximumWarmth)
        guard black > 0.005 || warm > 0.005 else {
            tearDown()
            return
        }
        // Amber laid over black, expressed as one colour.
        let amber = warm * 0.5 * (1 - black)
        let alpha = black + amber
        let color = NSColor(
            srgbRed: CGFloat(amber / alpha),
            green: CGFloat(0.45 * amber / alpha),
            blue: 0,
            alpha: CGFloat(min(alpha, 0.8))
        )

        ensureWindows()
        for (window, screen) in zip(overlayWindows, NSScreen.screens) {
            window.setFrame(screen.frame, display: true)
            window.backgroundColor = color
            if !window.isVisible { window.orderFrontRegardless() }
        }
    }

    private func ensureWindows() {
        let screens = NSScreen.screens
        if overlayWindows.count == screens.count { return }
        tearDown()
        for screen in screens {
            let window = NSWindow(
                contentRect: screen.frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            window.isReleasedWhenClosed = false
            window.isOpaque = false
            window.hasShadow = false
            window.ignoresMouseEvents = true
            window.level = Self.veilLevel
            window.sharingType = .none
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            window.backgroundColor = .clear
            overlayWindows.append(window)
        }
    }

    private func tearDown() {
        for window in overlayWindows {
            window.orderOut(nil)
            window.close()
        }
        overlayWindows.removeAll()
    }
}
