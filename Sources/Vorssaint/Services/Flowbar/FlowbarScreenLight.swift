// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AppKit
import SwiftUI

/// A soft light around the edge of the screen, for video calls. Clicks pass
/// through it, so everything underneath still works.
final class FlowbarScreenLight: ObservableObject {
    static let shared = FlowbarScreenLight()

    @Published private(set) var isOn = false
    @Published var strength = 0.8
    @Published var warmth = 0.3

    private var window: NSWindow?

    private init() {
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            if self?.isOn == true { self?.turnOff() }
        }
    }

    func toggle() {
        if isOn { turnOff() } else { turnOn() }
    }

    private func turnOff() {
        window?.orderOut(nil)
        window?.close()
        window = nil
        isOn = false
    }

    private func turnOn() {
        let pointer = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(pointer, $0.frame, false) })
                ?? NSScreen.main else { return }
        let window = NSWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.level = FlowbarDimmingController.veilLevel
        window.sharingType = .none
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.contentView = NSHostingView(rootView: FlowbarScreenLightView(light: self))
        window.setFrame(screen.frame, display: true)
        window.orderFrontRegardless()
        self.window = window
        isOn = true
    }
}

private struct FlowbarScreenLightView: View {
    @ObservedObject var light: FlowbarScreenLight

    var body: some View {
        RoundedRectangle(cornerRadius: 40, style: .continuous)
            .strokeBorder(
                Color(red: 1, green: 1 - 0.2 * light.warmth, blue: 1 - 0.5 * light.warmth),
                lineWidth: 110
            )
            .blur(radius: 18)
            .opacity(light.strength)
            .ignoresSafeArea()
    }
}
