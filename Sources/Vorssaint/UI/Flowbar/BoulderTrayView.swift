// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import SwiftUI

/// The buttons and cards under the desktop character.
struct BoulderTrayView: View {
    @ObservedObject private var buddy = BoulderBuddy.shared
    @ObservedObject private var talk = BoulderTalk.shared
    @ObservedObject private var watch = BoulderWatch.shared
    @ObservedObject private var ai = FlowbarAIService.shared
    @State private var improving = false
    @State private var trouble: String?
    @FocusState private var writing: Bool

    var body: some View {
        VStack(alignment: .trailing, spacing: 7) {
            if buddy.opensUp {
                Spacer(minLength: 0)
                cards
                buttons
            } else {
                buttons
                cards
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(6)
        .tint(FlowerStyle.accent)
    }

    @ViewBuilder
    private var cards: some View {
        if let notice = buddy.notice { note(notice) }
        switch buddy.card {
        case .closed: EmptyView()
        case .draft: draft
        case .voice: voice
        case .watch: watcher
        }
    }

    private var buttons: some View {
        HStack(spacing: 2) {
            FlowerIconButton(symbol: "square.and.pencil", help: "Draft a message", active: buddy.card == .draft) { toggle(.draft) }
            FlowerIconButton(symbol: "waveform", help: "Talk with Boulder", active: buddy.card == .voice) {
                toggle(.voice)
                if buddy.card == .voice { talk.start() }
            }
            FlowerIconButton(symbol: watch.watching.isEmpty ? "eye" : "eye.fill", help: "Watch a window and tell me when it's done",
                             active: buddy.card == .watch || !watch.watching.isEmpty) {
                toggle(.watch)
                if buddy.card == .watch { Task { await watch.loadChoices() } }
            }
            FlowerIconButton(symbol: "lightbulb", help: "Explain my screen") {
                buddy.card = .closed
                FlowbarSideDockController.shared.run(.explain(""))
            }
            Menu {
                Button("Open the chat") { FlowbarSideDockController.shared.show(tab: .chat) }
                Button("Boulder Code") { FlowbarSideDockController.shared.show(tab: .code) }
                Button("Notes") { FlowbarSideDockController.shared.show(tab: .notes) }
                Button("Messages") { FlowbarSideDockController.shared.show(tab: .server) }
                Divider()
                Button("Annotate the screen") { FlowbarSideDockController.shared.run(.annotate) }
                Button("Record the screen") { FlowbarSideDockController.shared.run(.record) }
                Divider()
                ForEach(FlowbarMode.allCases, id: \.self) { mode in
                    Button(mode == .off ? "Normal screen" : "\(mode.label) mode") { FlowbarSideDockController.shared.run(.mode(mode)) }
                }
                Divider()
                Button("Hide Boulder") { FlowbarSettings.shared.miniBotEnabled = false }
            } label: {
                Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(width: 28, height: 28)
            .help("More")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().stroke(FlowerStyle.stroke, lineWidth: 1))
        .onHover { buddy.pointer(isOver: $0) }
    }

    private func toggle(_ card: BoulderBuddy.Card) {
        buddy.card = buddy.card == card ? .closed : card
    }

    private func panel<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) { content() }
            .font(.system(size: 12))
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(FlowerStyle.side, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(FlowerStyle.accent.opacity(0.6), lineWidth: 1.5))
            .environment(\.colorScheme, .dark)
    }

    // MARK: - Notice

    private func note(_ notice: BoulderBuddy.Notice) -> some View {
        Button {
            notice.open()
            buddy.dismissNotice()
        } label: {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: notice.isGood ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .foregroundStyle(notice.isGood ? Color.green : FlowerStyle.warning)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: notice.title).font(.system(size: 13, weight: .semibold))
                    Text(verbatim: notice.text)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(FlowerStyle.stroke, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu { Button("Dismiss") { buddy.dismissNotice() } }
    }

    // MARK: - Draft

    private var isEmpty: Bool { buddy.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private var draft: some View {
        panel {
            TextField("Write to \(ai.activeProvider.displayName)…", text: $buddy.draft, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .lineLimit(3...9)
                .focused($writing)
                .onSubmit(send)
                .onAppear { writing = true }
            if ai.pendingAttachmentPreview != nil {
                Text("Screenshot attached").foregroundStyle(.secondary)
            }
            if let trouble {
                Text(verbatim: trouble).foregroundStyle(FlowerStyle.warning).lineLimit(3)
            }
            HStack(spacing: 4) {
                FlowerIconButton(symbol: "camera.viewfinder", help: "Mark up the screen and attach it") {
                    FlowbarSideDockController.shared.run(.annotate)
                }
                FlowerIconButton(symbol: "doc.on.doc", help: "Copy, to paste into another app") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(buddy.draft, forType: .string)
                }
                Button(improving ? "Improving…" : "Improve") { improve() }
                    .disabled(isEmpty || improving)
                    .help("Rewrites your prompt so an AI understands it better")
                Spacer()
                Button("Send", action: send)
                    .buttonStyle(.borderedProminent)
                    .disabled(isEmpty || ai.isBusy)
            }
            .controlSize(.small)
            Text("Drafts are kept until you send them. I'll tell you when the answer is there.")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
    }

    private func send() {
        guard !isEmpty, !ai.isBusy else { return }
        FlowerHaptics.tap()
        ai.submit(&buddy.draft)
        buddy.card = .closed
    }

    private func improve() {
        let original = buddy.draft
        improving = true
        trouble = nil
        Task { @MainActor in
            defer { improving = false }
            do {
                let better = try await ai.ask(
                    FlowbarSettings.shared.hasKey(for: ai.activeProvider) && ai.activeProvider != .group ? ai.activeProvider : .local,
                    prompt: original,
                    system: "Rewrite the user's text as a clear prompt for an AI. Keep their goal, facts and language. Add structure where it helps, and [brackets] where a needed detail is missing. Do not answer it. Reply with the prompt only.",
                    imageBase64PNG: nil
                )
                // Typing in the meantime wins.
                if buddy.draft == original { buddy.draft = better }
            } catch {
                trouble = error.localizedDescription
            }
        }
    }

    // MARK: - Voice

    private var voice: some View {
        panel {
            HStack {
                Text(voiceTitle).font(.system(size: 13, weight: .semibold))
                Spacer()
                Text(talk.provider.displayName).font(.system(size: 11)).foregroundStyle(.secondary)
                BoulderVoiceMenu()
            }
            if !talk.heard.isEmpty { Text(verbatim: talk.heard).lineLimit(4) }
            if talk.phase == .speaking {
                Text(verbatim: talk.said).foregroundStyle(.secondary).lineLimit(6)
            }
            if let problem = talk.problem {
                Text(verbatim: problem).foregroundStyle(FlowerStyle.warning).lineLimit(4)
            }
            HStack {
                Button(talk.phase == .off ? "Talk" : (talk.phase == .speaking ? "Skip" : "Send now")) { talk.next() }
                    .disabled(talk.phase == .thinking || (talk.phase == .listening && talk.heard.isEmpty))
                Spacer()
                Button("End") { buddy.card = .closed }
            }
            .controlSize(.small)
        }
    }

    private var voiceTitle: String {
        switch talk.phase {
        case .off: return "Voice mode"
        case .listening: return "Listening…"
        case .thinking: return "Thinking…"
        case .speaking: return "Speaking"
        }
    }

    // MARK: - Watch

    private var watcher: some View {
        panel {
            ForEach(watch.watching) { target in
                HStack {
                    Image(systemName: "eye.fill").foregroundStyle(FlowerStyle.accent)
                    Text(verbatim: "\(target.app): \(target.title)").lineLimit(1)
                    Spacer()
                    Button("Stop") { watch.stop(target) }.controlSize(.small)
                }
            }
            Button("Watch the window in front") {
                buddy.card = .closed
                Task { await watch.watchFront() }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            Text("Which window should I watch?").font(.system(size: 13, weight: .semibold))
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(watch.choices.filter { !watch.watching.contains($0) }) { target in
                        Button { watch.start(target) } label: {
                            VStack(alignment: .leading, spacing: 0) {
                                Text(verbatim: target.app).font(.system(size: 12, weight: .medium))
                                Text(verbatim: target.title)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(6)
                            .background(FlowerStyle.fill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(height: 118)
            if let problem = watch.problem {
                Text(verbatim: problem).foregroundStyle(FlowerStyle.warning)
            }
            Toggle("Let the AI check the picture", isOn: $watch.asksAI)
                .toggleStyle(.checkbox)
                .font(.system(size: 11))
            Text(watch.checker.map { "When the window goes quiet, a picture of it goes to \($0.displayName) to see if it's done. Keep it open, in its own window." }
                 ?? "I'll tell you when the window stops changing. Keep it open, in its own window.")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
