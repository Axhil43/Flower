// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import SwiftUI

struct BoulderCodeView: View {
    @ObservedObject private var code = BoulderCode.shared
    @ObservedObject private var settings = FlowbarSettings.shared
    @ObservedObject private var dock = FlowbarSideDockController.shared
    @State private var draft = ""
    @State private var undoing = false
    @FocusState private var focused: Bool

    private static let ideas = ["Make a simple website about me", "Explain this project", "Find and fix a bug", "Write a BOULDER.md with notes about this project"]
    /// Good at code first. The group cannot take turns with tools.
    private static let providers: [FlowbarAIProvider] = [.local, .claude, .gpt, .gemini, .grok, .groq, .extra, .custom]

    var body: some View {
        VStack(spacing: 8) {
            toolbar
            if code.steps.isEmpty { welcome } else { feed }
            composer
        }
        .padding(.horizontal, FlowerStyle.pad)
        .padding(.bottom, 10)
    }

    private var toolbar: some View {
        HStack(spacing: 4) {
            Button { code.chooseFolder() } label: {
                Label(code.folder?.lastPathComponent ?? "Choose a folder", systemImage: "folder")
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
            }
            .controlSize(.small)
            .disabled(code.isWorking)
            .help(code.folder?.path ?? "The folder Boulder Code works in")
            Spacer()
            if !code.changedFiles.isEmpty {
                Button("Undo \(code.changedFiles.count) changed") { undoing = true }
                    .controlSize(.small)
                    .disabled(code.isWorking)
                    .help(code.changedFiles.joined(separator: "\n"))
                    .confirmationDialog("Put these files back to how they were?\n" + code.changedFiles.joined(separator: "\n"),
                                        isPresented: $undoing) {
                        Button("Undo changes", role: .destructive) { code.undoAll() }
                    }
            }
            FlowerIconButton(symbol: "square.and.pencil", help: "Start over") { code.reset() }
        }
    }

    private var welcome: some View {
        ScrollView {
            VStack(spacing: 12) {
                FlowerBotFace(size: 84).padding(.top, 18)
                Text("Boulder Code")
                    .font(.system(size: 22, weight: .semibold))
                Text("Tell it what to build. It reads and writes files in your folder, and asks before it changes or runs anything.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                if !code.canWork {
                    HStack {
                        Text("Connect an AI first. Gemini and Groq have free keys.")
                            .font(.system(size: 11))
                        Spacer()
                        Button("Set up") { dock.selectedTab = .keys }.controlSize(.small)
                    }
                    .flowerCard(tint: FlowerStyle.warning)
                }
                if code.folder == nil {
                    Button("Choose or make a folder") { code.chooseFolder() }
                        .buttonStyle(.borderedProminent)
                } else {
                    ForEach(Self.ideas, id: \.self) { idea in
                        Button {
                            draft = idea
                            focused = true
                        } label: {
                            Text(idea)
                                .font(.system(size: 12, weight: .medium))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .flowerCard()
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var feed: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(code.steps) { step in
                        BoulderStepRow(step: step).id(step.id)
                    }
                    if code.isWorking, !code.steps.contains(where: { $0.state == .waiting }) {
                        HStack(spacing: 8) {
                            FlowerBotFace(size: 24, mood: .thinking)
                            Text("Working…")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                    }
                    Color.clear.frame(height: 1).id("end")
                }
                .padding(.vertical, 4)
            }
            .onAppear { proxy.scrollTo("end", anchor: .bottom) }
            .onChange(of: code.steps.count) { _, _ in
                withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo("end", anchor: .bottom) }
            }
        }
    }

    private var isEmpty: Bool { draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField(code.folder == nil ? "Choose a folder first" : "What should I build or fix?", text: $draft, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .lineLimit(1...6)
                .focused($focused)
                .onSubmit(send)
                .disabled(code.folder == nil)
                .padding(.horizontal, 4)
            HStack(spacing: 6) {
                Menu {
                    ForEach(Self.providers) { provider in
                        Button(settings.hasKey(for: provider) ? provider.displayName : "\(provider.displayName) (not set up)") {
                            code.provider = provider
                        }
                    }
                } label: {
                    Text(code.provider.displayName).font(.system(size: 11, weight: .medium))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .disabled(code.isWorking)
                Menu {
                    ForEach(BoulderCode.Mode.allCases, id: \.self) { mode in
                        Button(mode.label) { code.mode = mode }
                    }
                } label: {
                    Text(code.mode.label).font(.system(size: 11))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .disabled(code.isWorking)
                .help("Ask first: a yes for each change. Plan only: looks and plans. Auto-edit: changes files by itself. Commands always ask.")
                Spacer()
                Button { code.isWorking ? code.stop() : send() } label: {
                    Image(systemName: code.isWorking ? "stop.fill" : "arrow.up")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(isEmpty && !code.isWorking ? Color.secondary : Color.white)
                        .frame(width: 28, height: 28)
                        .background(isEmpty && !code.isWorking ? FlowerStyle.fill : FlowerStyle.accent, in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(!code.isWorking && (isEmpty || code.folder == nil))
                .accessibilityLabel(code.isWorking ? "Stop" : "Send")
            }
            Text("Files it reads are sent to \(settings.service(behind: code.provider).displayName).")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
        .padding(10)
        .background(FlowerStyle.fill, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(FlowerStyle.stroke, lineWidth: 1))
    }

    private func send() {
        guard !isEmpty, !code.isWorking, code.folder != nil else { return }
        guard code.canWork else {
            dock.selectedTab = .keys
            return
        }
        FlowerHaptics.tap()
        code.send(draft)
        draft = ""
    }
}

private struct BoulderStepRow: View {
    let step: BoulderCode.Step
    @State private var isOpen = false

    var body: some View {
        switch step.kind {
        case .you:
            Text(verbatim: step.title)
                .font(.system(size: 12.5))
                .textSelection(.enabled)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(FlowerStyle.accent.opacity(0.13), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .padding(.leading, 40)
                .frame(maxWidth: .infinity, alignment: .trailing)
        case .answer:
            Text(LocalizedStringKey(step.title))
                .font(.system(size: 12.5))
                .lineSpacing(2)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .problem:
            Text(verbatim: step.title)
                .font(.system(size: 12))
                .foregroundStyle(FlowerStyle.warning)
                .textSelection(.enabled)
        case .tool:
            tool
        }
    }

    private var tool: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { isOpen.toggle() } label: {
                HStack(spacing: 7) {
                    mark.frame(width: 14)
                    Text(verbatim: step.title)
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    if hasDetail, step.state != .waiting {
                        Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .allowsHitTesting(hasDetail)

            if hasDetail, isOpen || step.state == .waiting {
                // All of it, so nothing can hide below what is approved.
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        if !step.removed.isEmpty { block(step.removed, .red) }
                        if !step.detail.isEmpty { block(step.detail, step.removed.isEmpty ? .gray : .green) }
                    }
                }
                .frame(maxHeight: 200)
                .fixedSize(horizontal: false, vertical: true)
            }
            if step.state == .waiting {
                HStack {
                    Spacer()
                    Button("No") { BoulderCode.shared.answer(false) }
                    Button("Yes, do it") { BoulderCode.shared.answer(true) }
                        .buttonStyle(.borderedProminent)
                }
                .controlSize(.small)
            }
        }
        .flowerCard(selected: step.state == .waiting, padding: 9)
    }

    private var hasDetail: Bool { !step.detail.isEmpty || !step.removed.isEmpty }

    @ViewBuilder
    private var mark: some View {
        switch step.state {
        case .running: ProgressView().controlSize(.mini)
        case .waiting: Image(systemName: "hand.raised.fill").foregroundStyle(FlowerStyle.warning).font(.system(size: 10))
        case .done: Image(systemName: "checkmark").foregroundStyle(FlowerStyle.accent).font(.system(size: 10, weight: .bold))
        case .refused, .failed: Image(systemName: "xmark").foregroundStyle(FlowerStyle.warning).font(.system(size: 10, weight: .bold))
        case .none: EmptyView()
        }
    }

    private func block(_ text: String, _ color: Color) -> some View {
        Text(verbatim: text)
            .font(.system(size: 10.5, design: .monospaced))
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(7)
            .background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}
