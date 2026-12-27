// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AppKit
import ApplicationServices
import Carbon
import SwiftUI

/// The side panel's window. A borderless panel refuses keyboard focus unless it
/// says otherwise, which would leave every text field in the panel dead.
final class FlowbarDockPanel: OverlayPanel {
    var onDismiss: (() -> Void)?

    override var canBecomeKey: Bool { true }

    override func cancelOperation(_ sender: Any?) {
        onDismiss?()
    }

    /// The app is not active while this panel has focus, so the editing
    /// shortcuts are routed to the focused field here.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if super.performKeyEquivalent(with: event) { return true }
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting(.capsLock)
        guard flags == .command else { return false }
        let action: Selector
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "x": action = #selector(NSText.cut(_:))
        case "c": action = #selector(NSText.copy(_:))
        case "v": action = #selector(NSText.paste(_:))
        case "a": action = #selector(NSText.selectAll(_:))
        case "z": action = Selector(("undo:"))
        case "w":
            onDismiss?()
            return true
        default: return false
        }
        return NSApp.sendAction(action, to: nil, from: self)
    }
}

/// Global shortcuts owned by the side panel.
enum FlowbarShortcut: UInt32, CaseIterable {
    case toggle = 1
    case annotate
    case dimMore
    case dimLess
    case brighter
    case darker
    case clearDimming
    case lock
    case panic
    case toggleToo
    case watch

    var keyCode: Int {
        switch self {
        case .toggle, .toggleToo: return kVK_ANSI_S
        case .annotate: return kVK_ANSI_A
        case .dimMore: return kVK_ANSI_RightBracket
        case .dimLess: return kVK_ANSI_LeftBracket
        case .brighter: return kVK_ANSI_Equal
        case .darker: return kVK_ANSI_Minus
        case .clearDimming: return kVK_ANSI_0
        case .lock: return kVK_ANSI_L
        case .panic: return kVK_ANSI_Grave
        case .watch: return kVK_ANSI_W
        }
    }

    var modifiers: UInt32 {
        switch self {
        case .toggle, .annotate, .panic: return UInt32(optionKey | cmdKey)
        case .toggleToo, .watch: return UInt32(controlKey | optionKey)
        default: return UInt32(controlKey | optionKey | cmdKey)
        }
    }

    var keys: String {
        switch self {
        case .toggle: return "⌥⌘S"
        case .annotate: return "⌥⌘A"
        case .dimMore: return "⌃⌥⌘]"
        case .dimLess: return "⌃⌥⌘["
        case .brighter: return "⌃⌥⌘="
        case .darker: return "⌃⌥⌘-"
        case .clearDimming: return "⌃⌥⌘0"
        case .lock: return "⌃⌥⌘L"
        case .panic: return "⌥⌘`"
        case .toggleToo: return "⌃⌥S"
        case .watch: return "⌃⌥W"
        }
    }

    var title: String {
        switch self {
        case .toggle, .toggleToo: return "Show or hide Boulder"
        case .watch: return "Watch this window and tell me when it's done"
        case .annotate: return "Annotate the screen"
        case .dimMore: return "Dim the screen more"
        case .dimLess: return "Dim the screen less"
        case .brighter: return "Display brightness up"
        case .darker: return "Display brightness down"
        case .clearDimming: return "Turn off all dimming"
        case .lock: return "Lock your messages"
        case .panic: return "Panic: hide Boulder and lock messages"
        }
    }
}

/// Manages Boulder's window. It can also hang from the notch or stand at the
/// left or right edge of the screen.
/// It stays open until a command closes it: ⌥⌘S, Esc, the close button or
/// `/hide`. Hiding when the pointer leaves is opt-in.
final class FlowbarSideDockController: ObservableObject {
    static let shared = FlowbarSideDockController()

    private static let signature = OSType(0x4642_3230) // 'FB20'

    @Published private(set) var isVisible = false
    @Published var selectedTab: FlowbarSideTab = .chat
    @Published var selectedTool: FlowbarTool = .calculator
    @Published private(set) var activeEdge: FlowbarDockEdge = .window
    /// The black strip at the top of the panel while it hangs from the notch.
    @Published private(set) var notchHeight: CGFloat = 32
    private var revealCount = 0
    @Published private(set) var failedShortcuts: [FlowbarShortcut] = []
    @Published private(set) var commandFeedback: String?

    private var dockPanel: FlowbarDockPanel?
    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var hoverTimer: Timer?
    private var hideTimer: Timer?
    private var feedbackTimer: Timer?
    private var hotKeyRefs: [EventHotKeyRef] = []
    private var eventHandlerRef: EventHandlerRef?
    /// The pointer has to leave the edge before hovering can open the panel again.
    private var edgeArmed = true
    private var started = false
    /// Lets a capture that is under way notice a panic and show nothing.
    private(set) var panicCount = 0

    private init() {}

    func start() {
        guard !started else { return }
        started = true
        installHotKeyHandler()
        syncHotKeys()
        installMouseMonitors()
        applyDimming()
        FlowbarMiniBot.shared.sync()
        BoulderIsland.shared.start()
        BoulderGuide.shared.start()
        BoulderWake.shared.start()
        if FlowbarSettings.shared.hasKey(for: .gemini) { Task { await BoulderSpeech.shared.loadStudioVoices() } }
        FlowbarServerHost.shared.startIfEnabled()
        introduce()
        openNotchByPointer()
    }

    /// Once: resting the pointer on the notch goes straight in, without a click.
    private func openNotchByPointer() {
        let key = "boulder.notchByPointer"
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: key) else { return }
        defaults.set(true, forKey: key)
        for name in [DefaultsKey.notchOpenOnHover, DefaultsKey.notchHoverExpands, DefaultsKey.notchHapticFeedback] {
            defaults.set(true, forKey: name)
        }
        defaults.set(NotchSupport.hoverDelayRange.lowerBound, forKey: DefaultsKey.notchHoverDelay)
        NotchService.shared.syncWithPreferences()
    }

    /// Once: the notch gets its own tools back, with Boulder AI as one of them.
    private func introduce() {
        let key = "boulder.mergedNotch"
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: key) else { return }
        defaults.set(true, forKey: key)
        for name in [DefaultsKey.notchEnabled, DefaultsKey.notchTimerEnabled, DefaultsKey.notchHapticFeedback] {
            defaults.set(true, forKey: name)
        }
        var layout = NotchQuickAccessConfiguration.stored()
        if !layout.actions.contains(.boulder), let side = [NotchQuickAccessSide.left, .right, .bottom].first(where: { layout.hasRoom(on: $0) }) {
            layout.buttons.insert(NotchQuickButton(action: .boulder, side: side), at: 0)
            defaults.set(layout.encoded, forKey: DefaultsKey.notchQuickAccessLayout)
        }
        NotchService.shared.syncWithPreferences()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            BoulderBuddy.shared.notify("Want to call me by name?", "Click here, then just say “Boulder”. The microphone then stays on, and your Mac does the listening.",
                                       banner: true) {
                BoulderWake.shared.isOn = true
            }
            if !AXIsProcessTrusted() {
                _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
            }
        }
    }

    // MARK: - Showing and hiding

    func toggle() {
        if isVisible {
            hide()
        } else {
            show(tab: selectedTab)
        }
    }

    func show(tab: FlowbarSideTab? = nil, edge overrideEdge: FlowbarDockEdge? = nil, takeFocus: Bool = true) {
        if let tab { selectedTab = tab }
        let settings = FlowbarSettings.shared
        if let overrideEdge, overrideEdge != .both {
            activeEdge = overrideEdge
        } else if settings.dockEdge != .both {
            activeEdge = settings.dockEdge
        }
        hideTimer?.invalidate()
        hideTimer = nil

        ensurePanel()
        guard let panel = dockPanel else { return }
        let screen = screenForMouse()
        let wasVisible = isVisible
        // Left where the user put it while it is open.
        let frame = wasVisible && activeEdge == .window ? panel.frame : panelFrame(on: screen)
        isVisible = true
        panel.hasShadow = activeEdge != .top
        // The window lets other windows go in front. The other places stay on top.
        panel.level = activeEdge == .window ? .normal : FlowbarDimmingController.panelLevel

        if activeEdge == .top {
            let height = BoulderNotch.size(on: screen).height
            if notchHeight != height { notchHeight = height }
            panel.alphaValue = 1
            panel.setFrame(frame, display: true)
            if !wasVisible {
                reveal(true)
                FlowerHaptics.step()
            }
            panel.orderFrontRegardless()
        } else {
            clearReveal()
            if !wasVisible {
                panel.setFrame(frame.offsetBy(dx: slide.width, dy: slide.height), display: true)
                panel.alphaValue = 0
            }
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.2
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().setFrame(frame, display: true)
                panel.animator().alphaValue = 1
            }
        }
        if takeFocus { panel.makeKey() }
        FlowbarMiniBot.shared.setHidden(false)
        BoulderIsland.shared.setHidden(false)
        BoulderWake.shared.setSuspended(false)
        FlowbarAIService.shared.warmUp()
        FlowbarDCServerStore.shared.panelDidShow()
    }

    func hide() {
        guard isVisible, let panel = dockPanel else { return }
        isVisible = false
        edgeArmed = false
        hideTimer?.invalidate()
        hideTimer = nil
        FlowbarDCServerStore.shared.panelDidHide()
        if activeEdge == .top {
            reveal(false) { [weak self] in
                guard let self, !self.isVisible else { return }
                panel.orderOut(nil)
                self.clearReveal()
            }
            return
        }
        if activeEdge == .window { UserDefaults.standard.set(NSStringFromRect(panel.frame), forKey: Self.frameKey) }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.16
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().setFrame(panel.frame.offsetBy(dx: slide.width, dy: slide.height), display: true)
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            if self?.isVisible == false {
                panel.orderOut(nil)
            }
        })
    }

    private static let frameKey = "boulder.windowFrame"

    /// Where it comes from and goes to.
    private var slide: CGSize {
        switch activeEdge {
        case .left: return CGSize(width: -32, height: 0)
        case .right: return CGSize(width: 32, height: 0)
        default: return CGSize(width: 0, height: 14)
        }
    }

    private func panelFrame(on screen: NSScreen) -> NSRect {
        let visible = screen.visibleFrame
        if activeEdge == .window {
            let saved = NSRectFromString(UserDefaults.standard.string(forKey: Self.frameKey) ?? "")
            if saved.width >= 560, saved.height >= 420, visible.insetBy(dx: -2, dy: -2).contains(saved) { return saved }
            let size = NSSize(width: min(1140, visible.width * 0.84), height: min(760, visible.height * 0.86))
            return NSRect(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2, width: size.width, height: size.height)
        }
        let width = CGFloat(min(max(FlowbarSettings.shared.panelWidth, 360), 560))
        if activeEdge == .top {
            // Wider, since it hangs in the middle, and up to the very edge.
            let wide = min(width + 200, visible.width - 40)
            let height = min(screen.frame.maxY - visible.minY - 12, 780)
            return NSRect(x: screen.frame.midX - wide / 2, y: screen.frame.maxY - height, width: wide, height: height)
        }
        let margin: CGFloat = 10
        let height = min(max(visible.height - margin * 2, 560), 940)
        let x = activeEdge == .left ? visible.minX + margin : visible.maxX - width - margin
        return NSRect(x: x, y: visible.midY - height / 2, width: width, height: height)
    }

    // MARK: - Growing out of the notch

    /// Opens a hole from the size of the notch to the whole panel, or back.
    private func reveal(_ opening: Bool, then: (() -> Void)? = nil) {
        guard let view = dockPanel?.contentView else { return }
        revealCount += 1
        let current = revealCount
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            clearReveal()
            then?()
            return
        }
        view.wantsLayer = true
        view.layoutSubtreeIfNeeded()
        guard let layer = view.layer else {
            then?()
            return
        }
        let bounds = view.bounds
        let notch = BoulderNotch.size(on: dockPanel?.screen ?? screenForMouse())
        let small = CGRect(x: bounds.midX - notch.width / 2 - 40, y: bounds.maxY - notch.height, width: notch.width + 80, height: notch.height)
        let closed = Self.hole(small, radius: 12)
        let open = Self.hole(bounds, radius: 26)

        let old = layer.mask as? CAShapeLayer
        let start = old?.presentation()?.path ?? (opening ? closed : open)
        let end = opening ? open : closed
        let mask = CAShapeLayer()
        mask.frame = bounds
        mask.path = end
        let growth: CABasicAnimation
        if opening {
            let spring = CASpringAnimation(keyPath: "path")
            spring.stiffness = 230
            spring.damping = 24
            spring.duration = spring.settlingDuration
            growth = spring
        } else {
            growth = CABasicAnimation(keyPath: "path")
            growth.duration = 0.22
            growth.timingFunction = CAMediaTimingFunction(name: .easeIn)
        }
        growth.fromValue = start
        growth.toValue = end
        mask.add(growth, forKey: "reveal")
        layer.mask = mask
        DispatchQueue.main.asyncAfter(deadline: .now() + growth.duration) { [weak self] in
            guard let self, self.revealCount == current else { return }
            if opening { self.clearReveal() }
            then?()
        }
    }

    private func clearReveal() {
        revealCount += 1
        dockPanel?.contentView?.layer?.mask = nil
    }

    /// Rounded at the bottom only: the top corners lie above the edge.
    private static func hole(_ area: CGRect, radius: CGFloat) -> CGPath {
        let taller = CGRect(x: area.minX, y: area.minY, width: area.width, height: area.height + radius * 2)
        return CGPath(roundedRect: taller, cornerWidth: radius, cornerHeight: radius, transform: nil)
    }

    /// Takes everything of Boulder's off the screen at once, without animation.
    /// The bot comes back the next time the panel is opened.
    func panic() {
        panicCount += 1
        hoverTimer?.invalidate()
        hoverTimer = nil
        isVisible = false
        edgeArmed = false
        hideTimer?.invalidate()
        hideTimer = nil
        dockPanel?.orderOut(nil)
        clearReveal()
        BoulderHands.shared.stop()
        BoulderMotion.shared.stop()
        BoulderGuide.shared.cancel()
        BoulderBoard.shared.close()
        BoulderSpeech.shared.stop()
        BoulderIsland.shared.setHidden(true)
        BoulderWake.shared.setSuspended(true)
        FlowbarMiniBot.shared.closePopup()
        FlowbarMiniBot.shared.setHidden(true)
        BoulderBuddy.shared.closeAll()
        BoulderWatch.shared.stopAll()
        FlowbarVoice.shared.stop()
        FlowbarTutorEngine.shared.clear()
        FlowbarScreenAnnotator.shared.close()
        if FlowbarScreenLight.shared.isOn { FlowbarScreenLight.shared.toggle() }
        FlowbarDCServerStore.shared.lock()
    }

    private func ensurePanel() {
        if dockPanel != nil { return }
        let panel = FlowbarDockPanel(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 740),
            styleMask: [.nonactivatingPanel, .borderless, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        // Above the dimming veil, so the controls stay bright, and below menus.
        panel.level = FlowbarDimmingController.panelLevel
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.onDismiss = { [weak self] in self?.hide() }
        panel.minSize = NSSize(width: 380, height: 420)
        panel.appearance = NSAppearance(named: .darkAqua)
        // A plain view around the hosting one, for the mask that opens it out of the notch.
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 420, height: 740))
        let host = NSHostingView(rootView: FlowbarSideDockView())
        // The window decides the size, not its content.
        host.sizingOptions = []
        host.frame = container.bounds
        host.autoresizingMask = [.width, .height]
        container.addSubview(host)
        panel.contentView = container
        dockPanel = panel
    }

    private func screenForMouse() -> NSScreen {
        let location = NSEvent.mouseLocation
        return NSScreen.screens.first(where: { NSMouseInRect(location, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens[0]
    }

    // MARK: - Commands

    func run(_ command: FlowbarCommand) {
        let settings = FlowbarSettings.shared
        switch command {
        case .dim(let change):
            settings.screenDimming = change.applied(to: settings.screenDimming, limit: FlowbarDimmingController.maximumDim)
            report("Screen dim \(percent(settings.screenDimming))")
        case .warm(let change):
            settings.warmTint = change.applied(to: settings.warmTint, limit: FlowbarDimmingController.maximumWarmth)
            report("Warm tint \(percent(settings.warmTint))")
        case .panelDim(let change):
            settings.panelDimming = change.applied(to: settings.panelDimming, limit: 0.85)
            report("Panel dim \(percent(settings.panelDimming))")
        case .brightness(let change):
            adjustBrightness(change)
        case .clearDimming:
            FlowbarDimmingController.shared.reset()
            report("Dimming off")
        case .hide:
            hide()
        case .move(let edge):
            settings.dockEdge = edge
            if isVisible {
                // It takes another shape there, so it starts afresh.
                dockPanel?.orderOut(nil)
                isVisible = false
            }
            show(edge: edge)
        case .annotate:
            FlowbarScreenAnnotator.shared.beginCaptureAndAnnotate()
        case .lock:
            FlowbarDCServerStore.shared.lock()
            report("Messages locked")
        case .mode(let mode):
            settings.screenDimming = mode.dim
            settings.warmTint = mode.warm
            if let tutor = FlowbarTutorAgent.builtIn.first(where: { $0.name == mode.tutorName }) {
                FlowbarAIService.shared.activeTutor = tutor
            }
            report("\(mode.label) mode")
        case .record:
            hide()
            FlowbarMiniBot.shared.closePopup()
            ScreenRecorderService.shared.toggle()
        case .panic:
            panic()
        case .light:
            FlowbarScreenLight.shared.toggle()
            report(FlowbarScreenLight.shared.isOn ? "Screen light on" : "Screen light off")
        case .tool(let tool):
            selectedTool = tool
            show(tab: .tools)
        case .explain(let question):
            hide()
            BoulderGuide.shared.ask(question)
        case .control(let goal):
            BoulderHands.shared.start(goal)
        case .watch:
            Task { await BoulderWatch.shared.watchFront() }
        case .help:
            report(FlowbarCommand.helpText, seconds: 9)
        case .unknown(let text):
            report("Unknown command \(text). Type /help for the list.")
        }
    }

    private func adjustBrightness(_ change: FlowbarCommand.Change) {
        let service = BrightnessService.shared
        let number = screenForMouse().deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        let usable = service.displays.filter { $0.isActive && $0.method != nil }
        guard let display = usable.first(where: { $0.id == number?.uint32Value }) ?? usable.first else {
            report("Turn on Display brightness in Settings to use this.")
            return
        }
        let value = change.applied(to: display.brightness, limit: 1)
        service.setBrightness(value, for: display.id, showOSD: true)
        report("\(display.label) brightness \(percent(value))")
    }

    private func percent(_ value: Double) -> String {
        "\(Int((value * 100).rounded()))%"
    }

    private func report(_ text: String, seconds: TimeInterval = 2.5) {
        commandFeedback = text
        feedbackTimer?.invalidate()
        feedbackTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            self?.commandFeedback = nil
        }
    }

    func applyDimming() {
        FlowbarDimmingController.shared.apply(
            dim: FlowbarSettings.shared.screenDimming,
            warmTint: FlowbarSettings.shared.warmTint
        )
    }

    // MARK: - Edge hover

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
        let mouse = NSEvent.mouseLocation
        let frame = screenForMouse().frame
        let nearLeft = [.left, .both].contains(settings.dockEdge) && mouse.x <= frame.minX + 3
        let nearRight = [.right, .both].contains(settings.dockEdge) && mouse.x >= frame.maxX - 3

        if !isVisible {
            guard nearLeft || nearRight else {
                edgeArmed = true
                hoverTimer?.invalidate()
                hoverTimer = nil
                return
            }
            guard settings.edgeHoverEnabled, edgeArmed, hoverTimer == nil else { return }
            let edge: FlowbarDockEdge = nearLeft ? .left : .right
            hoverTimer = Timer.scheduledTimer(withTimeInterval: 0.16, repeats: false) { [weak self] _ in
                self?.hoverTimer = nil
                // Hovering must not pull the keyboard away from the current app.
                self?.show(edge: edge, takeFocus: false)
            }
        } else if settings.autoHide, activeEdge != .window, let panel = dockPanel {
            if panel.frame.insetBy(dx: -36, dy: -24).contains(mouse) {
                hideTimer?.invalidate()
                hideTimer = nil
            } else if hideTimer == nil {
                hideTimer = Timer.scheduledTimer(withTimeInterval: 0.65, repeats: false) { [weak self] _ in
                    self?.hideTimer = nil
                    if FlowbarSettings.shared.autoHide { self?.hide() }
                }
            }
        }
    }

    // MARK: - Global shortcuts

    private func installHotKeyHandler() {
        var spec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        InstallEventHandler(GetEventDispatcherTarget(), { _, event, userData -> OSStatus in
            guard let userData, let event else { return OSStatus(eventNotHandledErr) }
            var hotKeyID = EventHotKeyID()
            GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hotKeyID
            )
            // Other features install handlers on the same target. Anything
            // that is not ours has to be handed on.
            guard hotKeyID.signature == 0x4642_3230,
                  let shortcut = FlowbarShortcut(rawValue: hotKeyID.id)
            else { return OSStatus(eventNotHandledErr) }
            let controller = Unmanaged<FlowbarSideDockController>.fromOpaque(userData).takeUnretainedValue()
            DispatchQueue.main.async { controller.perform(shortcut) }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &eventHandlerRef)
    }

    /// Registers or releases the shortcuts to match the setting.
    func syncHotKeys() {
        for ref in hotKeyRefs { UnregisterEventHotKey(ref) }
        hotKeyRefs.removeAll()
        guard started, FlowbarSettings.shared.hotkeyEnabled else {
            failedShortcuts = []
            return
        }
        var failed: [FlowbarShortcut] = []
        for shortcut in FlowbarShortcut.allCases {
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(
                UInt32(shortcut.keyCode),
                shortcut.modifiers,
                EventHotKeyID(signature: Self.signature, id: shortcut.rawValue),
                GetEventDispatcherTarget(),
                0,
                &ref
            )
            if status == noErr, let ref {
                hotKeyRefs.append(ref)
            } else {
                failed.append(shortcut)
            }
        }
        failedShortcuts = failed
    }

    private func perform(_ shortcut: FlowbarShortcut) {
        switch shortcut {
        case .toggle, .toggleToo: toggle()
        case .annotate: run(.annotate)
        case .dimMore: run(.dim(.up))
        case .dimLess: run(.dim(.down))
        case .brighter: run(.brightness(.up))
        case .darker: run(.brightness(.down))
        case .clearDimming: run(.clearDimming)
        case .lock: run(.lock)
        case .panic: panic()
        case .watch: run(.watch)
        }
    }
}
