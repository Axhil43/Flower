// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import SwiftUI

/// The biochemical pathways: a list, then one drawn from top to bottom.
struct BoulderPathwaysView: View {
    @State private var openName: String?
    @State private var search = ""
    @State private var isQuiz = false
    @State private var shown: Set<Int> = []
    @State private var saved = false

    private var found: [BoulderPathway] {
        let words = search.trimmingCharacters(in: .whitespaces)
        guard !words.isEmpty else { return BoulderPathway.all }
        return BoulderPathway.all.filter { $0.text.localizedCaseInsensitiveContains(words) }
    }

    var body: some View {
        if let pathway = BoulderPathway.all.first(where: { $0.name == openName }) {
            detail(pathway)
        } else {
            list
        }
    }

    private var list: some View {
        VStack(spacing: 8) {
            TextField("Search a molecule, enzyme or disease", text: $search).flowerField()
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(BoulderPathway.groups, id: \.self) { group in
                        let members = found.filter { $0.group == group }
                        if !members.isEmpty {
                            Text(group).font(.system(size: 12, weight: .semibold)).padding(.top, 4)
                            ForEach(members) { row($0) }
                        }
                    }
                    if found.isEmpty {
                        Text("Nothing here has that word. Ask the Biology & Biochemistry agent instead.")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(12)
    }

    private func row(_ pathway: BoulderPathway) -> some View {
        Button {
            FlowerHaptics.tap()
            open(pathway.name)
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(pathway.name).font(.system(size: 12.5, weight: .semibold))
                    Text(pathway.idea)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 6)
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
            }
            .flowerCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func open(_ name: String?) {
        openName = name
        isQuiz = false
        shown = []
        saved = false
    }

    // MARK: - One pathway

    private func detail(_ pathway: BoulderPathway) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                FlowerIconButton(symbol: "chevron.left", help: "All pathways") { open(nil) }
                Text(pathway.name).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                Spacer()
                Button(isQuiz ? "Show all" : "Quiz me") {
                    isQuiz.toggle()
                    shown = []
                }
                Button("Explain") { explain(pathway) }
                FlowerIconButton(symbol: saved ? "checkmark" : "note.text.badge.plus", help: "Save to Notes") {
                    BoulderNotes.shared.add(title: pathway.name, text: pathway.text)
                    saved = true
                }
            }
            .controlSize(.small)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text(pathway.idea).font(.system(size: 12.5))
                    Label(pathway.place, systemImage: "mappin.and.ellipse")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    if isQuiz {
                        Text("Say the enzyme, then press the line to check.")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(FlowerStyle.accent)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(pathway.steps.indices, id: \.self) { index in
                            // A step that starts where the last one ended needs no second label.
                            if index == 0 || pathway.steps[index - 1].to != pathway.steps[index].from {
                                molecule(pathway.steps[index].from).padding(.top, index == 0 ? 0 : 10)
                            }
                            arrow(pathway.steps[index], index)
                            molecule(pathway.steps[index].to)
                        }
                    }
                    fact("Total", pathway.total)
                    fact("Control", pathway.control)
                    fact("Why it matters", pathway.link)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
            }
        }
        .padding(12)
    }

    private func molecule(_ name: String) -> some View {
        Text(name)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(FlowerStyle.accent, in: Capsule())
    }

    private func arrow(_ step: BoulderPathway.Step, _ index: Int) -> some View {
        let isHidden = isQuiz && !shown.contains(index)
        return HStack(alignment: .center, spacing: 10) {
            BoulderReactionArrow(isOneWay: step.isOneWay)
                .stroke(step.isOneWay ? FlowerStyle.warning : FlowerStyle.accent,
                        style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                .frame(width: 16)
                .padding(.vertical, 3)
                .help(step.isOneWay ? "One way only" : "Can run both ways")
            VStack(alignment: .leading, spacing: 3) {
                Text(isHidden ? "Which enzyme?" : step.enzyme)
                    .font(.system(size: 12))
                    .foregroundStyle(isHidden ? Color.secondary : Color.primary)
                    .fixedSize(horizontal: false, vertical: true)
                if !step.changes.isEmpty, !isHidden {
                    HStack(spacing: 4) {
                        ForEach(step.changes, id: \.self) { change in
                            Text(change)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(change.hasPrefix("−") ? FlowerStyle.warning : FlowerStyle.accent)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(FlowerStyle.fill, in: Capsule())
                        }
                    }
                }
                if !step.note.isEmpty, !isHidden {
                    Text(step.note)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.vertical, 6)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 44)
        .padding(.leading, 14)
        .contentShape(Rectangle())
        .onTapGesture {
            guard isHidden else { return }
            FlowerHaptics.tap()
            shown.insert(index)
        }
    }

    private func fact(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 11, weight: .semibold))
            Text(text).font(.system(size: 11.5)).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .flowerCard()
    }

    private func explain(_ pathway: BoulderPathway) {
        FlowbarAIService.shared.begin("Biology & Biochemistry", asking: "Teach me this pathway simply, then ask me one question about it.\n\n" + pathway.text)
        FlowbarSideDockController.shared.selectedTab = .chat
    }
}

/// Down for a step that runs one way, down and up for one that runs both ways.
private struct BoulderReactionArrow: Shape {
    let isOneWay: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let down = isOneWay ? rect.midX : rect.midX - 3.5
        path.move(to: CGPoint(x: down, y: rect.minY))
        path.addLine(to: CGPoint(x: down, y: rect.maxY))
        path.move(to: CGPoint(x: down - 4, y: rect.maxY - 5))
        path.addLine(to: CGPoint(x: down, y: rect.maxY))
        if isOneWay { path.addLine(to: CGPoint(x: down + 4, y: rect.maxY - 5)) } else {
            let up = rect.midX + 3.5
            path.move(to: CGPoint(x: up, y: rect.maxY))
            path.addLine(to: CGPoint(x: up, y: rect.minY))
            path.addLine(to: CGPoint(x: up + 4, y: rect.minY + 5))
        }
        return path
    }
}
