// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import SwiftUI

/// The rounded message box used by the chat and by the mini bot: text on top,
/// then screenshot, model, microphone and send.
struct FlowerComposer: View {
    @Binding var draft: String
    let send: () -> Void

    @ObservedObject private var ai = FlowbarAIService.shared
    @ObservedObject private var voice = FlowbarVoice.shared
    @ObservedObject private var talk = BoulderTalk.shared
    @ObservedObject private var settings = FlowbarSettings.shared
    @FocusState private var focused: Bool

    private var isEmpty: Bool { draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var canSearch: Bool {
        guard ai.activeProvider == .local, case .online = settings.boulderRoute else { return ai.activeProvider.canSearchWeb }
        return BoulderChain.links().contains { $0.provider.canSearchWeb }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let image = ai.pendingAttachmentPreview {
                HStack(spacing: 8) {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 52, height: 36)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    Text("Screenshot attached")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Spacer()
                    FlowerIconButton(symbol: "xmark", help: "Remove screenshot") { ai.clearAttachment() }
                }
            }

            TextField(voice.isListening ? "Listening…" : "Ask \(ai.activeProvider.displayName)",
                      text: $draft, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: 14))
                .lineLimit(1...8)
                .focused($focused)
                .onSubmit(submit)
                .padding(.horizontal, 4)

            HStack(spacing: 2) {
                FlowerIconButton(symbol: "camera.viewfinder", help: "Mark up the screen and attach it (⌥⌘A)") {
                    FlowbarSideDockController.shared.run(.annotate)
                }
                if canSearch {
                    FlowerIconButton(symbol: "globe",
                                     help: settings.webSearch ? "Web search is on" : "Search the web for answers",
                                     active: settings.webSearch) { settings.webSearch.toggle() }
                }
                FlowerModelMenu()
                Spacer(minLength: 4)
                if talk.phase != .off { BoulderVoiceMenu() }
                FlowerIconButton(symbol: talk.phase == .off ? "waveform.circle" : "waveform.circle.fill",
                                 help: talk.phase == .off ? "Voice mode: talk back and forth" : "End voice mode, or say “stop”",
                                 active: talk.phase != .off) {
                    if talk.phase == .off { talk.start() } else { BoulderStop.everything() }
                }
                FlowerIconButton(symbol: voice.isListening ? "waveform" : "mic",
                                 help: voice.isListening ? "Stop listening" : "Speak your message",
                                 active: voice.isListening) {
                    // Speech is added after whatever is already typed.
                    let typed = isEmpty ? "" : draft + " "
                    voice.toggle { draft = typed + $0 }
                }
                Button { ai.isBusy ? ai.stop() : submit() } label: {
                    Image(systemName: ai.isBusy ? "stop.fill" : "arrow.up")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(isEmpty && !ai.isBusy ? Color.secondary : Color.white)
                        .frame(width: 28, height: 28)
                        .background(isEmpty && !ai.isBusy ? FlowerStyle.fill : FlowerStyle.accent, in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(isEmpty && !ai.isBusy)
                .help(ai.isBusy ? "Stop" : "Send")
                .accessibilityLabel(ai.isBusy ? "Stop" : "Send")
            }

            if let problem = voice.problem {
                Text(problem)
                    .font(.system(size: 10))
                    .foregroundStyle(FlowerStyle.warning)
            }
        }
        .padding(13)
        .background(Color(red: 0.13, green: 0.138, blue: 0.15), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(focused ? FlowerStyle.accent.opacity(0.6) : FlowerStyle.stroke, lineWidth: 1)
        )
        .onAppear { focused = true }
    }

    private func submit() {
        guard !isEmpty, !ai.isBusy else { return }
        // Stopped first, so late speech cannot refill the emptied box.
        if voice.isListening { voice.stop() }
        FlowerHaptics.tap()
        send()
    }
}

/// Picks which AI answers. A dot marks the ones that are set up.
struct FlowerModelMenu: View {
    @ObservedObject private var ai = FlowbarAIService.shared
    @ObservedObject private var settings = FlowbarSettings.shared

    @ObservedObject private var more = BoulderServices.shared

    private static let order: [FlowbarAIProvider] = [.gemini, .claude, .gpt, .grok, .groq, .local, .extra, .custom, .group]

    var body: some View {
        Menu {
            ForEach(more.usable) { service in
                Button(service.name) {
                    more.chosenID = service.id
                    ai.activeProvider = .extra
                }
            }
            ForEach(Self.order.filter { $0 != .extra }) { provider in
                Button {
                    ai.activeProvider = provider
                } label: {
                    Text(settings.hasKey(for: provider) ? provider.displayName : "\(provider.displayName) (not set up)")
                }
            }
        } label: {
            Text(ai.activeProvider.displayName)
                .font(.system(size: 11, weight: .medium))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .padding(.horizontal, 6)
        .help("Choose which AI answers")
    }
}

/// One message. Questions sit in a bubble on the right; answers read as text.
struct FlowerMessageRow: View {
    let message: FlowbarChatMessage
    /// Leaves out the buttons under an answer.
    var compact = false
    var teach: ((FlowbarChatMessage) -> Void)?

    @State private var copied = false
    @State private var noted = false

    private var isUser: Bool { message.role == "user" }

    var body: some View {
        VStack(alignment: isUser ? .trailing : .leading, spacing: 5) {
            if !isUser {
                HStack(spacing: 6) {
                    FlowerProviderMark(provider: message.provider, size: 15)
                    Text(message.senderName)
                        .font(.system(size: 11, weight: .semibold))
                    if let service = message.poweredBy {
                        Text("with \(service)")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            if let encoded = message.attachmentBase64PNG,
               let data = Data(base64Encoded: encoded),
               let image = NSImage(data: data) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 130)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            if isUser {
                Text(verbatim: message.text)
                    .font(.system(size: compact ? 12.5 : 14))
                    .textSelection(.enabled)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.primary.opacity(0.10),
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .padding(.leading, 40)
            } else {
                Text(LocalizedStringKey(message.text))
                    .font(.system(size: compact ? 12.5 : 14))
                    .lineSpacing(compact ? 2 : 4)
                    .foregroundStyle(message.role == "system" ? Color.secondary : Color.primary)
                    .textSelection(.enabled)
            }
            ForEach(message.actions ?? []) { BoulderActionButton(action: $0) }
            if message.role == "assistant", !compact { actions }
        }
        .frame(maxWidth: .infinity, alignment: isUser ? .trailing : .leading)
    }

    private var actions: some View {
        HStack(spacing: 0) {
            FlowerIconButton(symbol: copied ? "checkmark" : "doc.on.doc", help: "Copy") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(message.text, forType: .string)
                copied = true
            }
            FlowerIconButton(symbol: noted ? "checkmark" : "note.text.badge.plus", help: "Save to Notes") {
                let first = message.text.split(separator: "\n").first.map(String.init) ?? "Note"
                BoulderNotes.shared.add(title: String(first.filter { $0 != "#" && $0 != "*" }.prefix(60)), text: message.text)
                noted = true
            }
            FlowerIconButton(symbol: "paperplane", help: "Send to your messages") {
                let channel: String
                switch message.provider {
                case .claude: channel = "claude-lab"
                case .gpt: channel = "gpt-lab"
                case .gemini: channel = "gemini-lab"
                case .grok, .groq, .local, .custom, .extra, .group: channel = "research-and-dev"
                }
                FlowbarDCServerStore.shared.post(
                    channelId: channel, author: message.senderName,
                    roleTag: message.provider.shortName, text: message.text
                )
                FlowbarSideDockController.shared.show(tab: .server)
            }
            if let teach {
                FlowerIconButton(symbol: "graduationcap", help: "Correct this answer and teach it") { teach(message) }
            }
        }
        .padding(.leading, -7)
    }
}

/// Something an answer offers to do. Pressing it does it.
private struct BoulderActionButton: View {
    let action: BoulderAction
    @ObservedObject private var plugins = BoulderPlugins.shared

    var body: some View {
        let result = plugins.results[action.id]
        Button { Task { await plugins.perform(action) } } label: {
            HStack(spacing: 7) {
                Image(systemName: action.symbol).foregroundStyle(FlowerStyle.accent)
                Text(verbatim: action.label).lineLimit(3).multilineTextAlignment(.leading)
                if let result {
                    Text(verbatim: result).foregroundStyle(.secondary)
                }
            }
            .font(.system(size: 11.5, weight: .medium))
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(FlowerStyle.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(result == "Working…")
        .help(action.place ?? action.text)
    }
}

struct FlowerProviderMark: View {
    let provider: FlowbarAIProvider
    var size: CGFloat = 18

    var body: some View {
        if provider == .local {
            FlowerBotFace(size: size * 1.25)
        } else if let name = provider.iconName, let image = FlowbarIconLoader.image(named: name) {
            Image(nsImage: image)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
        } else {
            Image(systemName: provider.sfSymbol)
                .font(.system(size: size * 0.8, weight: .medium))
                .foregroundStyle(provider.accentColor)
                .frame(width: size, height: size)
        }
    }
}

/// The small chat that opens from the mini bot. It shares its conversation
/// with the panel, so either can carry on where the other stopped.
struct FlowbarMiniChatView: View {
    @ObservedObject private var ai = FlowbarAIService.shared
    @ObservedObject private var settings = FlowbarSettings.shared
    @State private var draft = ""

    private var messages: [FlowbarChatMessage] { ai.messages(for: ai.activeProvider) }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 4) {
                Text("Boulder")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                FlowerIconButton(symbol: "arrow.up.left.and.arrow.down.right", help: "Open the full chat") {
                    FlowbarMiniBot.shared.closePopup()
                    FlowbarSideDockController.shared.show(tab: .chat)
                }
                FlowerIconButton(symbol: "xmark", help: "Close (Esc)") { FlowbarMiniBot.shared.closePopup() }
            }
            .padding(.leading, 6)
            .onFlowerFrame()

            interior
                .padding(10)
                .flowerInterior(radius: 18)
        }
        .padding(FlowerStyle.gap)
        .background(FlowerStyle.side)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Color.white.opacity(0.25), lineWidth: 1))
    }

    private var interior: some View {
        VStack(spacing: 10) {
            if messages.isEmpty {
                Spacer(minLength: 0)
                FlowerBotFace(size: 72, mood: ai.isBusy ? .thinking : .idle)
                Text("What can I help with?")
                    .font(.system(size: 15, weight: .semibold))
                if !settings.hasKey(for: ai.activeProvider) {
                    Button("Set up \(ai.activeProvider.displayName)") {
                        FlowbarMiniBot.shared.closePopup()
                        FlowbarSideDockController.shared.show(tab: .keys)
                    }
                    .controlSize(.small)
                }
                Spacer(minLength: 0)
            } else {
                FlowerMessageList(messages: messages, compact: true)
            }

            Button {
                let question = draft
                draft = ""
                FlowerHaptics.tap()
                FlowbarMiniBot.shared.closePopup()
                FlowbarSideDockController.shared.run(.explain(question))
            } label: {
                Label("Explain my screen", systemImage: "lightbulb")
                    .font(.system(size: 11, weight: .medium))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background(FlowerStyle.fill, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)

            FlowerComposer(draft: $draft) { ai.submit(&draft) }
        }
    }
}

struct FlowerMessageList: View {
    let messages: [FlowbarChatMessage]
    var compact = false
    var teach: ((FlowbarChatMessage) -> Void)?

    @ObservedObject private var ai = FlowbarAIService.shared

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    ForEach(messages) { message in
                        FlowerMessageRow(message: message, compact: compact, teach: teach).id(message.id)
                    }
                    if let status = ai.statusLine {
                        HStack(spacing: 8) {
                            FlowerBotFace(size: 24, mood: .thinking)
                            Text(status)
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        .id("status")
                    }
                }
                .padding(.vertical, 4)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
            .onAppear { scroll(proxy) }
            .onChange(of: messages.count) { _, _ in scroll(proxy) }
            .onChange(of: messages.last?.text) { _, _ in
                // Follow an answer while it is being written.
                if ai.isBusy, let last = messages.last { proxy.scrollTo(last.id, anchor: .bottom) }
            }
        }
    }

    private func scroll(_ proxy: ScrollViewProxy) {
        withAnimation(.easeOut(duration: 0.2)) {
            if ai.statusLine != nil {
                proxy.scrollTo("status", anchor: .bottom)
            } else if let last = messages.last {
                proxy.scrollTo(last.id, anchor: .bottom)
            }
        }
    }
}
