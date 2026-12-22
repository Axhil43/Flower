// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AppKit
import Combine

/// Controls the screen-level dimming veil and warm focus tint across every
/// connected display. The overlay windows are completely click-through so they
/// never intercept mouse or keyboard events.
final class FlowbarDimmingController {
    static let shared = FlowbarDimmingController()

    private var overlayWindows: [NSWindow] = []
    private var screenObserver: NSObjectProtocol?

    private init() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            self.apply(
                dim: FlowbarSettings.shared.screenDimming,
                warmTint: FlowbarSettings.shared.warmTint
            )
        }
    }

    func apply(dim: Double, warmTint: Double) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let clampedDim = min(max(dim, 0), 0.78)
            let clampedWarm = min(max(warmTint, 0), 0.45)

            if clampedDim <= 0.005 && clampedWarm <= 0.005 {
                self.tearDown()
                return
            }

            self.ensureWindows()
            for (index, screen) in NSScreen.screens.enumerated() where index < self.overlayWindows.count {
                let window = self.overlayWindows[index]
                window.setFrame(screen.frame, display: true)
                let color: NSColor
                if clampedWarm > 0.005 {
                    let amberStrength = clampedWarm * 0.6
                    color = NSColor(
                        calibratedRed: 0.22 * amberStrength,
                        green: 0.08 * amberStrength,
                        blue: 0.0,
                        alpha: min(clampedDim + clampedWarm * 0.35, 0.82)
                    )
                } else {
                    color = NSColor.black.withAlphaComponent(clampedDim)
                }
                window.backgroundColor = color
                if !window.isVisible {
                    window.orderFrontRegardless()
                }
            }
        }
    }

    func reset() {
        FlowbarSettings.shared.screenDimming = 0
        FlowbarSettings.shared.warmTint = 0
        tearDown()
    }

    private func ensureWindows() {
        let screens = NSScreen.screens
        if overlayWindows.count == screens.count { return }
        tearDown()
        for screen in screens {
            let panel = NSWindow(
                contentRect: screen.frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false,
                screen: screen
            )
            panel.isReleasedWhenClosed = false
            panel.isOpaque = false
            panel.hasShadow = false
            panel.ignoresMouseEvents = true
            panel.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue - 2)
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            panel.backgroundColor = .clear
            overlayWindows.append(panel)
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
