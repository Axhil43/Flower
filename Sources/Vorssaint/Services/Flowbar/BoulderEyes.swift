// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AppKit
import ApplicationServices
import ScreenCaptureKit

/// Something on the screen that can be pressed or typed into.
struct BoulderElement {
    let id: Int
    let role: String
    let name: String
    /// In points from the top left of the main display, as clicks are.
    let frame: CGRect
    var isSecret: Bool { role == "AXSecureTextField" }
}

/// Looks at the screen for the tutor and for working the Mac.
enum BoulderEyes {
    static func displayID(of screen: NSScreen) -> CGDirectDisplayID {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? CGMainDisplayID()
    }

    static var screenUnderPointer: NSScreen? {
        NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
    }

    /// The screen that shows an app's window, whichever one the pointer is on.
    static func screen(of process: pid_t) -> NSScreen? {
        let app = AXUIElementCreateApplication(process)
        AXUIElementSetMessagingTimeout(app, 0.25)
        guard let window = child(app, kAXFocusedWindowAttribute) ?? child(app, kAXMainWindowAttribute), let area = frame(of: window) else { return nil }
        return NSScreen.screens.first { CGDisplayBounds(displayID(of: $0)).contains(CGPoint(x: area.midX, y: area.midY)) }
    }

    /// Walks an app's windows. `visit` returns false to stop; pages are left out unless asked for.
    private static func walk(_ process: pid_t, pages: Bool, seconds: TimeInterval, visit: (AXUIElement, String) -> Bool) {
        let app = AXUIElementCreateApplication(process)
        AXUIElementSetMessagingTimeout(app, 0.25)
        var windows: CFTypeRef?
        AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &windows)
        var waiting = windows as? [AXUIElement] ?? []
        if let front = child(app, kAXFocusedWindowAttribute) { waiting.insert(front, at: 0) }
        let deadline = Date().addingTimeInterval(seconds)
        var next = 0
        while next < waiting.count, next < 3000, Date() < deadline {
            let element = waiting[next]
            next += 1
            let role = text(element, kAXRoleAttribute)
            if !visit(element, role) { return }
            if role == "AXWebArea", !pages { continue }
            var children: CFTypeRef?
            if AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &children) == .success, let list = children as? [AXUIElement] {
                waiting.append(contentsOf: list.prefix(300))
            }
        }
    }

    /// Brings the open browser tab with a fitting title to the front.
    static func showTab(_ target: String, in process: pid_t) -> Bool {
        var found: AXUIElement?
        walk(process, pages: false, seconds: 1.2) { element, role in
            guard text(element, kAXSubroleAttribute) == "AXTabButton" || role == "AXRadioButton" || role == "AXTab" else { return true }
            guard BoulderPhrases.matches(target, name(of: element)) else { return true }
            found = element
            return false
        }
        guard let found, AXUIElementPerformAction(found, kAXPressAction as CFString) == .success else { return false }
        if let window = child(found, kAXWindowAttribute) { AXUIElementPerformAction(window, kAXRaiseAction as CFString) }
        return true
    }

    /// The address of the page in front.
    static func address(in process: pid_t) -> String? {
        var found: String?
        walk(process, pages: false, seconds: 1.2) { element, role in
            guard role == "AXWebArea" else { return true }
            var value: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, kAXURLAttribute as CFString, &value) == .success, let value else { return true }
            let text = (value as? URL)?.absoluteString ?? (value as? String) ?? ""
            guard text.hasPrefix("http") else { return true }
            found = text
            return false
        }
        return found
    }

    /// A picture of one screen without any of Boulder's own windows, except
    /// for `drawing`, which holds what the user drew.
    @MainActor
    static func capture(_ screen: NSScreen, drawing: NSWindow? = nil, pointer: Bool = false, width: CGFloat = 1440) async -> Data? {
        let id = displayID(of: screen)
        let drawn = drawing.map { CGWindowID($0.windowNumber) }
        let size = screen.frame.size
        guard let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true),
              let display = content.displays.first(where: { $0.displayID == id }) else { return nil }
        let own = ProcessInfo.processInfo.processIdentifier
        let filter = SCContentFilter(
            display: display,
            excludingApplications: content.applications.filter { $0.processID == own },
            exceptingWindows: content.windows.filter { $0.windowID == drawn }
        )
        let setup = SCStreamConfiguration()
        let scale = min(width / max(size.width, 1), 2)
        setup.width = Int(size.width * scale)
        setup.height = Int(size.height * scale)
        setup.showsCursor = pointer
        guard let picture = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: setup) else { return nil }
        return NSBitmapImageRep(cgImage: picture).representation(using: .jpeg, properties: [.compressionFactor: 0.65])
    }

    // MARK: - Reading the front app

    private static let useful: Set<String> = [
        "AXButton", "AXLink", "AXTextField", "AXTextArea", "AXSecureTextField", "AXCheckBox", "AXRadioButton",
        "AXPopUpButton", "AXMenuItem", "AXComboBox", "AXMenuButton", "AXSearchField", "AXDisclosureTriangle", "AXCell"
    ]

    /// Browsers describe their pages only to assistive apps that ask.
    static func setPageReading(_ on: Bool, in process: pid_t) {
        let app = AXUIElementCreateApplication(process)
        AXUIElementSetMessagingTimeout(app, 0.4)
        for name in ["AXEnhancedUserInterface", "AXManualAccessibility"] {
            AXUIElementSetAttributeValue(app, name as CFString, NSNumber(value: on))
        }
    }

    /// What can be pressed in the front app's window. Gives up after a moment,
    /// since some apps answer slowly.
    static func elements(of process: pid_t, on area: CGRect) -> [BoulderElement] {
        let app = AXUIElementCreateApplication(process)
        AXUIElementSetMessagingTimeout(app, 0.25)
        var waiting: [AXUIElement] = []
        if let window = child(app, kAXFocusedWindowAttribute) ?? child(app, kAXMainWindowAttribute) { waiting.append(window) }
        let deadline = Date().addingTimeInterval(1.0)
        var found: [BoulderElement] = []
        var next = 0
        while next < waiting.count, next < 4000, found.count < 150, Date() < deadline {
            let element = waiting[next]
            next += 1
            let role = text(element, kAXRoleAttribute)
            if useful.contains(role), let frame = Self.frame(of: element), frame.width > 3, frame.height > 3,
               area.contains(CGPoint(x: frame.midX, y: frame.midY)) {
                let name = self.name(of: element)
                if !name.isEmpty || role.contains("Text") || role == "AXSearchField" {
                    let kind = text(element, kAXSubroleAttribute) == "AXSecureTextField" ? "AXSecureTextField" : role
                    found.append(BoulderElement(id: found.count + 1, role: kind, name: String(name.prefix(70)), frame: frame))
                }
            }
            var children: CFTypeRef?
            if AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &children) == .success,
               let list = children as? [AXUIElement] {
                waiting.append(contentsOf: list.prefix(400))
            }
        }
        return found
    }

    /// What lies under a point, to know what a click there would press.
    static func element(at point: CGPoint, in process: pid_t) -> BoulderElement? {
        var hit: AXUIElement?
        let app = AXUIElementCreateApplication(process)
        AXUIElementSetMessagingTimeout(app, 0.4)
        guard AXUIElementCopyElementAtPosition(app, Float(point.x), Float(point.y), &hit) == .success, let hit else { return nil }
        let role = text(hit, kAXSubroleAttribute) == "AXSecureTextField" ? "AXSecureTextField" : text(hit, kAXRoleAttribute)
        return BoulderElement(id: 0, role: role, name: name(of: hit), frame: frame(of: hit) ?? .zero)
    }

    /// The field that would receive typing.
    static func focusedElement() -> BoulderElement? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.4)
        guard let focused = child(system, kAXFocusedUIElementAttribute) else { return nil }
        let role = text(focused, kAXSubroleAttribute) == "AXSecureTextField" ? "AXSecureTextField" : text(focused, kAXRoleAttribute)
        return BoulderElement(id: 0, role: role, name: name(of: focused), frame: frame(of: focused) ?? .zero)
    }

    private static func name(of element: AXUIElement) -> String {
        for attribute in [kAXTitleAttribute, kAXDescriptionAttribute, "AXPlaceholderValue", kAXHelpAttribute] {
            let value = text(element, attribute).trimmingCharacters(in: .whitespacesAndNewlines)
            if !value.isEmpty { return value.replacingOccurrences(of: "\n", with: " ") }
        }
        // A link often keeps its words in the text inside it.
        var children: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &children) == .success,
           let list = children as? [AXUIElement] {
            for inner in list.prefix(3) {
                let value = text(inner, kAXValueAttribute) + text(inner, kAXTitleAttribute)
                if !value.isEmpty { return value.replacingOccurrences(of: "\n", with: " ") }
            }
        }
        return ""
    }

    private static func text(_ element: AXUIElement, _ attribute: String) -> String {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return "" }
        return value as? String ?? ""
    }

    private static func child(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private static func frame(of element: AXUIElement) -> CGRect? {
        var position: CFTypeRef?
        var size: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &position) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &size) == .success,
              let position, let size, CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID()
        else { return nil }
        var origin = CGPoint.zero
        var extent = CGSize.zero
        AXValueGetValue(position as! AXValue, .cgPoint, &origin)
        AXValueGetValue(size as! AXValue, .cgSize, &extent)
        return CGRect(origin: origin, size: extent)
    }
}
