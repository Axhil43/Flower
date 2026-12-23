// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AppKit
import Carbon
import SwiftUI

/// Manages the slide-out Flowbar 2 Side Dock anchored to the left or right edge
/// of the Mac screen. Supports Stage Manager-style edge hover triggering and
/// global keyboard shortcuts (`⌥⌘S` to toggle dock, `⌥⌘A` to annotate screen).
final class FlowbarSideDockController: ObservableObject {
    static let shared = FlowbarSideDockController()

    @Published var isVisible = false
    @Published var selectedTab: FlowbarSideTab = .map
    @Published private(set) var activeEdge: FlowbarDockEdge = .right

    private var dockPanel: NSPanel?
    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var hoverTimer: Timer?
    private var hideTimer: Timer?
    private var hotKeyToggleRef: EventHotKeyRef?
    private var hotKeyAnnotateRef: EventHotKeyRef?
    private var hotKeyControlRef: EventHotKeyRef?
    private var hotKeyQuickRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private var started = false

    private init() {}

    func start() {
        guard !started else { return }
        started = true
        registerHotKeys()
        installMouseMonitors()
        FlowbarDimmingController.shared.apply(
            dim: FlowbarSettings.shared.screenDimming,
            warmTint: FlowbarSettings.shared.warmTint
        )
    }

    func toggle() {
        if isVisible {
            hide()
        } else {
            show(tab: selectedTab)
        }
    }

    func show(tab: FlowbarSideTab? = nil, edge overrideEdge: FlowbarDockEdge? = nil) {
        if let tab { selectedTab = tab }
        let settings = FlowbarSettings.shared
        let resolvedEdge: FlowbarDockEdge
        if let overrideEdge, overrideEdge != .both {
            resolvedEdge = overrideEdge
        } else if settings.dockEdge == .both {
            resolvedEdge = activeEdge == .left ? .left : .right
        } else {
            resolvedEdge = settings.dockEdge
        }
        activeEdge = resolvedEdge
        hideTimer?.invalidate()

        ensurePanel()
        guard let panel = dockPanel else { return }
        let screen = screenForMouse()
        let visible = screen.visibleFrame
        let width = CGFloat(min(max(settings.panelWidth, 340), 560))
        let margin: CGFloat = 10
        let targetHeight = min(max(visible.height - margin * 2, 540), 920)
        let targetY = visible.midY - targetHeight / 2
        let finalX = resolvedEdge == .left
            ? visible.minX + margin
            : visible.maxX - width - margin
        let startX = resolvedEdge == .left
            ? visible.minX - width - 16
            : visible.maxX + 16

        let finalFrame = NSRect(x: finalX, y: targetY, width: width, height: targetHeight)
        if !isVisible {
            FlowerFeedback.tap()
            panel.setFrame(NSRect(x: startX, y: targetY, width: width, height: targetHeight), display: true)
            panel.alphaValue = 0.0
            panel.orderFrontRegardless()
            isVisible = true
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.24
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().setFrame(finalFrame, display: true)
                panel.animator().alphaValue = 1.0
            }
        } else {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.2
                panel.animator().setFrame(finalFrame, display: true)
            }
        }
        panel.makeKey()
    }

    func hide() {
        guard isVisible, let panel = dockPanel else { return }
        FlowerFeedback.tap()
        let screen = panel.screen ?? NSScreen.main ?? NSScreen.screens[0]
        let visible = screen.visibleFrame
        let offX = activeEdge == .left
            ? visible.minX - panel.frame.width - 20
            : visible.maxX + 20
        let target = NSRect(x: offX, y: panel.frame.minY, width: panel.frame.width, height: panel.frame.height)
        isVisible = false
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.2
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().setFrame(target, display: true)
            panel.animator().alphaValue = 0.0
        }, completionHandler: { [weak self] in
            if self?.isVisible == false {
                panel.orderOut(nil)
            }
        })
    }

    private func ensurePanel() {
        if dockPanel != nil { return }
        let panel = FlowerKeyPanel(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 740),
            styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]

        let rootView = FlowbarSideDockView()
        let hosting = NSHostingView(rootView: rootView)
        panel.contentView = hosting
        dockPanel = panel
    }

    private func screenForMouse() -> NSScreen {
        let loc = NSEvent.mouseLocation
        return NSScreen.screens.first(where: { NSMouseInRect(loc, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens[0]
    }

    // MARK: - Stage Manager-Style Edge Hover Trigger

    private func installMouseMonitors() {
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved]) { [weak self] _ in
            self?.handleMouseMoved()
        }
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved]) { [weak self] event in
            self?.handleMouseMoved()
            return event
        }
    }

    private func handleMouseMoved() {
        let settings = FlowbarSettings.shared
        guard settings.edgeHoverEnabled else { return }

        let mouse = NSEvent.mouseLocation
        let screen = screenForMouse()
        let frame = screen.frame

        let nearLeft = (settings.dockEdge == .left || settings.dockEdge == .both) && mouse.x <= frame.minX + 3
        let nearRight = (settings.dockEdge == .right || settings.dockEdge == .both) && mouse.x >= frame.maxX - 3

        if !isVisible {
            if nearLeft || nearRight {
                let targetEdge: FlowbarDockEdge = nearLeft ? .left : .right
                if hoverTimer == nil {
                    hoverTimer = Timer.scheduledTimer(withTimeInterval: 0.16, repeats: false) { [weak self] _ in
                        self?.hoverTimer = nil
                        self?.show(edge: targetEdge)
                    }
                }
            } else {
                hoverTimer?.invalidate()
                hoverTimer = nil
            }
        } else if !settings.isPinned, let panel = dockPanel {
            let expanded = panel.frame.insetBy(dx: -36, dy: -24)
            if expanded.contains(mouse) {
                hideTimer?.invalidate()
                hideTimer = nil
            } else if hideTimer == nil {
                hideTimer = Timer.scheduledTimer(withTimeInterval: 0.65, repeats: false) { [weak self] _ in
                    self?.hideTimer = nil
                    if !FlowbarSettings.shared.isPinned {
                        self?.hide()
                    }
                }
            }
        }
    }

    // MARK: - Global Keyboard Shortcuts (⌥⌘S & ⌥⌘A)

    private func registerHotKeys() {
        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData -> OSStatus in
            guard let userData, let event else { return noErr }
            var hkID = EventHotKeyID()
            GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hkID
            )
            let controller = Unmanaged<FlowbarSideDockController>.fromOpaque(userData).takeUnretainedValue()
            DispatchQueue.main.async {
                guard FlowbarSettings.shared.hotkeyEnabled else { return }
                if hkID.id == 1 {
                    controller.toggle()
                } else if hkID.id == 2 {
                    FlowbarScreenAnnotator.shared.beginCaptureAndAnnotate()
                } else if hkID.id == 3 {
                    controller.toggle()
                } else if hkID.id == 4 {
                    FlowerQuickAssistantController.shared.toggle()
                }
            }
            return noErr
        }, 1, &eventSpec, selfPtr, &eventHandlerRef)

        let modifiers = UInt32(optionKey | cmdKey)
        let sig = OSType(0x46423230) // 'FB20'

        // ⌥⌘S (kVK_ANSI_S = 1) -> Toggle Side Dock
        RegisterEventHotKey(UInt32(kVK_ANSI_S), modifiers, EventHotKeyID(signature: sig, id: 1), GetApplicationEventTarget(), 0, &hotKeyToggleRef)
        // ⌥⌘A (kVK_ANSI_A = 0) -> Annotate Screen & Ask AI
        RegisterEventHotKey(UInt32(kVK_ANSI_S), UInt32(controlKey | optionKey), EventHotKeyID(signature: sig, id: 3), GetApplicationEventTarget(), 0, &hotKeyControlRef)
        RegisterEventHotKey(UInt32(kVK_ANSI_F), UInt32(controlKey | optionKey), EventHotKeyID(signature: sig, id: 4), GetApplicationEventTarget(), 0, &hotKeyQuickRef)
        RegisterEventHotKey(UInt32(kVK_ANSI_A), modifiers, EventHotKeyID(signature: sig, id: 2), GetApplicationEventTarget(), 0, &hotKeyAnnotateRef)
    }

    deinit {
        if let g = globalMouseMonitor { NSEvent.removeMonitor(g) }
        if let l = localMouseMonitor { NSEvent.removeMonitor(l) }
        if let h1 = hotKeyToggleRef { UnregisterEventHotKey(h1) }
        if let h2 = hotKeyAnnotateRef { UnregisterEventHotKey(h2) }
        if let h3 = hotKeyControlRef { UnregisterEventHotKey(h3) }
        if let h4 = hotKeyQuickRef { UnregisterEventHotKey(h4) }
        if let eh = eventHandlerRef { RemoveEventHandler(eh) }
    }
}
