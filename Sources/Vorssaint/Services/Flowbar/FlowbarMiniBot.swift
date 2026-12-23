// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AppKit
import SwiftUI

/// The floating Flower character. A click opens a small chat beside it; it can
/// be dragged anywhere and stays where it was put.
final class FlowbarMiniBot {
    static let shared = FlowbarMiniBot()

    static let size: CGFloat = 68
    private static let popupSize = NSSize(width: 348, height: 430)
    private static let positionKey = "flowbar2.miniBot.origin"

    private var bot: NSPanel?
    private var popup: FlowbarDockPanel?
    private var popupWasOpen = false
    private var isHidden = false

    private init() {
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            guard let self, let bot = self.bot else { return }
            bot.setFrameOrigin(self.onScreen(bot.frame.origin))
            self.placePopup()
        }
    }

    func sync() {
        guard FlowbarSettings.shared.miniBotEnabled else {
            closePopup()
            bot?.orderOut(nil)
            bot?.close()
            bot = nil
            return
        }
        if bot == nil { bot = makeBot() }
        if !isHidden { bot?.orderFrontRegardless() }
    }

    /// Used while a screenshot is taken.
    func setHidden(_ hidden: Bool) {
        guard hidden != isHidden else { return }
        isHidden = hidden
        if hidden {
            popupWasOpen = popup?.isVisible == true
            popup?.orderOut(nil)
            bot?.orderOut(nil)
        } else {
            bot?.orderFrontRegardless()
            if popupWasOpen { popup?.orderFrontRegardless() }
        }
    }

    // MARK: - Pop-up

    func togglePopup() {
        if popup?.isVisible == true { closePopup() } else { openPopup() }
    }

    func openPopup() {
        guard bot != nil else { return }
        if popup == nil { popup = makePopup() }
        placePopup()
        popup?.orderFrontRegardless()
        popup?.makeKey()
        FlowbarAIService.shared.warmUp()
    }

    func closePopup() {
        popupWasOpen = false
        guard popup?.isVisible == true else { return }
        FlowbarVoice.shared.stop()
        popup?.orderOut(nil)
    }

    fileprivate func moved(to origin: NSPoint) {
        bot?.setFrameOrigin(origin)
        placePopup()
    }

    fileprivate func finishedMoving() {
        guard let bot else { return }
        bot.setFrameOrigin(onScreen(bot.frame.origin))
        placePopup()
        UserDefaults.standard.set(NSStringFromPoint(bot.frame.origin), forKey: Self.positionKey)
    }

    /// Above the bot where there is room, otherwise below it.
    private func placePopup() {
        guard let bot, let popup else { return }
        let area = (bot.screen ?? NSScreen.main)?.visibleFrame ?? .zero
        let size = Self.popupSize
        let above = bot.frame.maxY + 8
        let y = above + size.height <= area.maxY ? above : bot.frame.minY - 8 - size.height
        popup.setFrameOrigin(NSPoint(
            x: min(max(bot.frame.maxX - size.width, area.minX + 8), area.maxX - size.width - 8),
            y: max(y, area.minY + 8)
        ))
    }

    private func onScreen(_ origin: NSPoint) -> NSPoint {
        let center = NSPoint(x: origin.x + Self.size / 2, y: origin.y + Self.size / 2)
        let screen = NSScreen.screens.first(where: { $0.frame.contains(center) }) ?? NSScreen.main
        let area = screen?.visibleFrame ?? .zero
        return NSPoint(x: min(max(origin.x, area.minX), area.maxX - Self.size),
                       y: min(max(origin.y, area.minY), area.maxY - Self.size))
    }

    // MARK: - Windows

    private func makeBot() -> NSPanel {
        let area = NSScreen.main?.visibleFrame ?? .zero
        let saved = UserDefaults.standard.string(forKey: Self.positionKey).map(NSPointFromString)
        let origin = onScreen(saved ?? NSPoint(x: area.maxX - Self.size - 20, y: area.minY + 20))
        let panel = OverlayPanel(
            contentRect: NSRect(origin: origin, size: NSSize(width: Self.size, height: Self.size)),
            styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false
        )
        configure(panel)
        // The character draws its own shadow, which follows the moving petals.
        panel.hasShadow = false
        panel.contentView = FlowbarMiniBotView(frame: NSRect(x: 0, y: 0, width: Self.size, height: Self.size))
        return panel
    }

    private func makePopup() -> FlowbarDockPanel {
        let panel = FlowbarDockPanel(
            contentRect: NSRect(origin: .zero, size: Self.popupSize),
            styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView], backing: .buffered, defer: false
        )
        configure(panel)
        panel.hasShadow = true
        panel.appearance = NSAppearance(named: .aqua)
        panel.onDismiss = { [weak self] in self?.closePopup() }
        panel.contentView = NSHostingView(
            rootView: FlowbarMiniChatView().frame(width: Self.popupSize.width, height: Self.popupSize.height)
        )
        return panel
    }

    private func configure(_ panel: NSPanel) {
        panel.isReleasedWhenClosed = false
        panel.isFloatingPanel = true
        panel.level = FlowbarDimmingController.panelLevel
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    }
}

private struct FlowbarMiniBotFaceView: View {
    @ObservedObject private var ai = FlowbarAIService.shared
    @ObservedObject private var tutor = FlowbarTutorEngine.shared
    @ObservedObject private var voice = FlowbarVoice.shared

    var body: some View {
        FlowerBotFace(
            size: FlowbarMiniBot.size - 8,
            mood: voice.isListening ? .listening : (ai.isBusy || tutor.isWorking ? .thinking : .idle)
        )
        .frame(width: FlowbarMiniBot.size, height: FlowbarMiniBot.size)
    }
}

/// Tells a click from a drag, which SwiftUI gestures do poorly in a window
/// that moves under the pointer.
private final class FlowbarMiniBotView: NSView {
    private var startMouse = NSPoint.zero
    private var startOrigin = NSPoint.zero
    private var dragged = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        let face = NSHostingView(rootView: FlowbarMiniBotFaceView())
        face.frame = bounds
        face.autoresizingMask = [.width, .height]
        addSubview(face)
        toolTip = "Ask Flower. Drag to move."
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("Ask Flower")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used from a nib") }

    override func hitTest(_ point: NSPoint) -> NSView? {
        super.hitTest(point) == nil ? nil : self
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func accessibilityPerformPress() -> Bool {
        FlowbarMiniBot.shared.togglePopup()
        return true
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
        if dragged {
            FlowbarMiniBot.shared.moved(to: NSPoint(x: startOrigin.x + dx, y: startOrigin.y + dy))
        }
    }

    override func mouseUp(with event: NSEvent) {
        FlowerHaptics.tap()
        if dragged {
            FlowbarMiniBot.shared.finishedMoving()
        } else {
            FlowbarMiniBot.shared.togglePopup()
        }
    }
}
