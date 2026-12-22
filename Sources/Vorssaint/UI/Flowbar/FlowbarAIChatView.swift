// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import SwiftUI

struct FlowbarAIChatView: View {
    @ObservedObject private var ai = FlowbarAIService.shared
    @ObservedObject private var settings = FlowbarSettings.shared
    @ObservedObject private var dock = FlowbarSideDockController.shared
    @State private var draft = ""
    @State private var copiedID: UUID?

    private var currentMessages: [FlowbarChatMessage] {
        ai.messages(for: ai.activeProvider)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Provider Switcher
            HStack(spacing: 4) {
                ForEach(FlowbarAIProvider.allCases) { provider in
                    let active = ai.activeProvider == provider
                    Button {
                        ai.activeProvider = provider
                    } label: {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(settings.hasKey(for: provider) ? Color.green : Color.orange.opacity(0.8))
                                .frame(width: 5, height: 5)
                            Text(provider.shortName)
                                .font(.system(size: 10.5, weight: active ? .bold : .medium))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(
                            active ? provider.accentColor.opacity(0.26) : Color.white.opacity(0.05),
                            in: RoundedRectangle(cornerRadius: 8)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(active ? provider.accentColor.opacity(0.7) : Color.clear, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)
            .padding(.bottom, 6)

            // Active Tutor / Agent Bar + Group Debate toggle
            HStack(spacing: 6) {
                Menu {
                    ForEach(settings.allTutors) { tutor in
                        Button {
                            ai.activeTutor = tutor
                        } label: {
                            Label(tutor.name, systemImage: tutor.sfSymbol)
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: ai.activeTutor.sfSymbol)
                            .font(.system(size: 10))
                            .foregroundStyle(ai.activeTutor.accentColor)
                        Text(ai.activeTutor.name)
                            .font(.system(size: 10, weight: .semibold))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.07), in: Capsule())
                }
                .menuStyle(.borderlessButton)

                if ai.activeProvider == .group {
                    Toggle(isOn: $settings.groupDebateSynthesis) {
                        Text("Synthesize")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .toggleStyle(.checkbox)
                    .controlSize(.mini)
                }

                Spacer()

                Button {
                    ai.clear(provider: ai.activeProvider)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Clear chat")
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 6)

            // Message Feed
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        if currentMessages.isEmpty {
                            VStack(spacing: 8) {
                                Image(systemName: ai.activeProvider.sfSymbol)
                                    .font(.system(size: 28))
                                    .foregroundStyle(ai.activeProvider.accentColor.opacity(0.8))
                                Text(ai.activeProvider.displayName)
                                    .font(.system(size: 14, weight: .bold))
                                Text(ai.activeProvider.subtitle)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                                if !settings.hasKey(for: ai.activeProvider) {
                                    Button("Add API Key") {
                                        dock.selectedTab = .keys
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .controlSize(.small)
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.top, 54)
                        }

                        ForEach(currentMessages) { msg in
                            messageBubble(msg)
                                .id(msg.id)
                        }

                        if let status = ai.statusLine {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.mini)
                                Text(status)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 4)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                }
                .onChange(of: currentMessages.count) { _, _ in
                    if let last = currentMessages.last {
                        withAnimation(.easeOut(duration: 0.2)) {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }
            }

            // Attached Screenshot Preview
            if let img = ai.pendingAttachmentPreview {
                HStack(spacing: 8) {
                    Image(nsImage: img)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 48, height: 34)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    Text("Annotated screenshot attached")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        ai.clearAttachment()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.06))
            }

            // Composer
            HStack(alignment: .bottom, spacing: 6) {
                Button {
                    FlowbarScreenAnnotator.shared.beginCaptureAndAnnotate()
                } label: {
                    Image(systemName: "camera.viewfinder")
                        .font(.system(size: 13))
                        .frame(width: 30, height: 30)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .help("Annotate screen & attach")

                TextField("Ask \(ai.activeProvider.displayName)...", text: $draft, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .lineLimit(1...5)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                    .onSubmit { submit() }

                Button {
                    submit()
                } label: {
                    Image(systemName: ai.isBusy ? "hourglass" : "arrow.up.circle.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || ai.isBusy ? Color.secondary : ai.activeProvider.accentColor)
                }
                .buttonStyle(.plain)
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || ai.isBusy)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
    }

    private func messageBubble(_ msg: FlowbarChatMessage) -> some View {
        let isUser = msg.role == "user"
        return VStack(alignment: isUser ? .trailing : .leading, spacing: 4) {
            HStack(spacing: 5) {
                if !isUser {
                    Circle()
                        .fill(msg.provider.accentColor)
                        .frame(width: 6, height: 6)
                }
                Text(msg.senderName)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(isUser ? .secondary : msg.provider.accentColor)
                if let agent = msg.agentName {
                    Text("· \(agent)")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                }
            }

            if let b64 = msg.attachmentBase64PNG,
               let data = Data(base64Encoded: b64),
               let img = NSImage(data: data) {
                Image(nsImage: img)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 130)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            Text(LocalizedStringKey(msg.text))
                .font(.system(size: 11.5))
                .textSelection(.enabled)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(
                    isUser
                        ? Color.accentColor.opacity(0.24)
                        : Color.white.opacity(0.07),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(isUser ? Color.accentColor.opacity(0.35) : msg.provider.accentColor.opacity(0.2), lineWidth: 1)
                )

            if !isUser {
                HStack(spacing: 8) {
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(msg.text, forType: .string)
                        copiedID = msg.id
                    } label: {
                        Label(copiedID == msg.id ? "Copied" : "Copy", systemImage: copiedID == msg.id ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 9.5))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)

                    Button {
                        let targetChannel = msg.provider == .claude ? "claude-lab"
                            : msg.provider == .gpt ? "gpt-lab"
                            : msg.provider == .gemini ? "gemini-lab"
                            : "research-and-dev"
                        FlowbarDCServerStore.shared.post(
                            channelId: targetChannel,
                            author: msg.senderName,
                            roleTag: msg.provider.shortName,
                            text: msg.text,
                            attachmentBase64PNG: msg.attachmentBase64PNG
                        )
                        dock.selectedTab = .server
                    } label: {
                        Label("Send to Server", systemImage: "paperplane")
                            .font(.system(size: 9.5))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: isUser ? .trailing : .leading)
    }

    private func submit() {
        let prompt = draft
        guard !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !ai.isBusy else { return }
        draft = ""
        let target = ai.activeProvider
        Task {
            await ai.send(prompt: prompt, to: target)
        }
    }
}
