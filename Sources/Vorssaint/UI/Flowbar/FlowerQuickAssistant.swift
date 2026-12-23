// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SwiftUI

/// Allows borderless panels to accept keyboard input.
final class FlowerKeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// A small floating prompt at the pointer, with a link to the full conversation.
final class FlowerQuickAssistantController {
    static let shared = FlowerQuickAssistantController()
    private var panel: NSPanel?

    func toggle() {
        if panel?.isVisible == true {
            close()
            return
        }
        if panel == nil {
            let window = FlowerKeyPanel(contentRect: .init(x: 0, y: 0, width: 340, height: 270),
                                 styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
                                 backing: .buffered, defer: false)
            window.isFloatingPanel = true
            window.level = .floating
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = true
            window.hidesOnDeactivate = false
            window.isReleasedWhenClosed = false
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            window.contentView = NSHostingView(rootView: FlowerQuickAssistantView())
            panel = window
        }
        guard let panel else { return }
        let pointer = NSEvent.mouseLocation
        let visible = NSScreen.screens.first { $0.frame.contains(pointer) }?.visibleFrame ?? NSScreen.main?.visibleFrame
        if let visible {
            let x = min(max(pointer.x + 12, visible.minX + 8), visible.maxX - panel.frame.width - 8)
            let y = min(max(pointer.y - panel.frame.height - 12, visible.minY + 8), visible.maxY - panel.frame.height - 8)
            panel.setFrameOrigin(.init(x: x, y: y))
        }
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        FlowerFeedback.tap()
    }

    func close() {
        panel?.orderOut(nil)
    }

    func openConversation() {
        close()
        FlowbarAIService.shared.activeProvider = .flower
        FlowbarSideDockController.shared.show(tab: .chat)
    }
}

enum FlowerFeedback {
    static func tap() {
        guard FlowbarSettings.shared.hapticsEnabled else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
    }
}

private struct FlowerQuickAssistantView: View {
    @ObservedObject private var ai = FlowbarAIService.shared
    @State private var draft = ""
    @FocusState private var focused: Bool

    private var latestReply: String? {
        ai.messages(for: .flower).last(where: { $0.role == "assistant" || $0.role == "system" })?.text
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 9) {
                FlowerAvatar(size: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Flower Chatbot").font(.system(size: 14, weight: .bold))
                    Text("Quick assistant").font(.system(size: 10)).foregroundStyle(.secondary)
                }
                Spacer()
                Button { FlowerQuickAssistantController.shared.openConversation() } label: {
                    Image(systemName: "sidebar.right")
                }.buttonStyle(.plain).help("Open conversation")
                Button { FlowerQuickAssistantController.shared.close() } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }.buttonStyle(.plain)
            }
            ScrollView {
                Text(latestReply ?? "Ask a question, plan a task, or open your conversation in the side panel.")
                    .font(.system(size: 12))
                    .foregroundStyle(latestReply == nil ? .secondary : .primary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: .infinity)
            HStack(alignment: .bottom, spacing: 8) {
                TextField("Ask Flower…", text: $draft, axis: .vertical)
                    .textFieldStyle(.plain)
                    .lineLimit(1...3)
                    .focused($focused)
                    .onSubmit(send)
                Button(action: send) {
                    Image(systemName: ai.isBusy ? "hourglass" : "arrow.up.circle.fill")
                        .font(.system(size: 21))
                        .foregroundStyle(Color(red: 0.39, green: 0.36, blue: 1))
                }
                .buttonStyle(.plain)
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || ai.isBusy)
            }
            .padding(10)
            .background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 11))
        }
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(.white.opacity(0.4), lineWidth: 1))
        .padding(5)
        .onAppear { focused = true }
        .onExitCommand { FlowerQuickAssistantController.shared.close() }
    }

    private func send() {
        let prompt = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty, !ai.isBusy else { return }
        draft = ""
        ai.activeProvider = .flower
        Task { await ai.send(prompt: prompt, to: .flower) }
    }
}
