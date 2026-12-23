// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SwiftUI

private struct FlowerInkStroke: Identifiable {
    let id = UUID()
    var color: Color
    var points: [CGPoint]
}

struct FlowerWhiteboardView: View {
    @ObservedObject private var ai = FlowbarAIService.shared
    @ObservedObject private var dock = FlowbarSideDockController.shared
    @State private var strokes: [FlowerInkStroke] = []
    @State private var current: FlowerInkStroke?
    @State private var ink: Color = .blue
    @State private var exportSize = CGSize(width: 360, height: 480)
    @State private var exportError = false
    private let colors: [Color] = [.blue, .purple, .pink, .orange, .black]

    private func board(_ allStrokes: [FlowerInkStroke]) -> some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white))
            for stroke in allStrokes {
                guard let first = stroke.points.first else { continue }
                var path = Path()
                path.move(to: first)
                for point in stroke.points.dropFirst() { path.addLine(to: point) }
                context.stroke(path, with: .color(stroke.color),
                               style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Whiteboard").font(.system(size: 19, weight: .bold))
                Spacer()
                Button("Undo") { if !strokes.isEmpty { strokes.removeLast() } }
                    .disabled(strokes.isEmpty)
                Button("Clear") { strokes.removeAll() }.disabled(strokes.isEmpty)
            }
            HStack(spacing: 10) {
                ForEach(Array(colors.enumerated()), id: \.offset) { _, color in
                    Circle().fill(color).frame(width: 22, height: 22)
                        .overlay(Circle().stroke(Color.primary, lineWidth: ink == color ? 2 : 0))
                        .onTapGesture { ink = color }
                }
                Spacer()
            }
            GeometryReader { geometry in
                board(strokes + (current.map { [$0] } ?? []))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            if current == nil { current = FlowerInkStroke(color: ink, points: [value.startLocation]) }
                            current?.points.append(value.location)
                        }
                        .onEnded { _ in
                            if let current { strokes.append(current) }
                            current = nil
                        })
                    .onAppear { exportSize = geometry.size }
                    .onChange(of: geometry.size) { _, size in exportSize = size }
            }
            Button {
                let renderer = ImageRenderer(content: board(strokes).frame(width: exportSize.width, height: exportSize.height))
                renderer.scale = 2
                if let image = renderer.nsImage, let tiff = image.tiffRepresentation,
                   let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
                    ai.attachScreenshot(pngData: png)
                    ai.activeProvider = .flower
                    dock.selectedTab = .chat
                } else {
                    exportError = true
                }
            } label: {
                Label("Discuss with Flower", systemImage: "sparkle")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(strokes.isEmpty)
            .alert("Could not export the whiteboard", isPresented: $exportError) {
                Button("OK", role: .cancel) {}
            }
            Text("Draw here or annotate your screen from the Messages tab.")
                .font(.system(size: 10)).foregroundStyle(.secondary)
        }
        .padding(14)
    }
}
