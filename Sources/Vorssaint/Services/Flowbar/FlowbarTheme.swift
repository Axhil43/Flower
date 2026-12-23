// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import SwiftUI

/// One set of spacing, shape and colour rules for the whole side panel.
enum FlowerStyle {
    /// The teal frame. White text on it is easy to read, and so is it on white.
    static let accent = Color(red: 0.02, green: 0.47, blue: 0.46)
    /// Orange that can be read on the white inside.
    static let warning = Color(red: 0.70, green: 0.32, blue: 0.0)
    static let gap: CGFloat = 7
    static let cardRadius: CGFloat = 12
    static let controlRadius: CGFloat = 8
    static let pad: CGFloat = 14
    /// Based on the primary colour, so it shows in light and dark appearance.
    static let fill = Color.primary.opacity(0.06)
    static let stroke = Color.primary.opacity(0.09)
}

extension View {
    /// Controls that sit on the teal frame: light text, white highlights.
    func onFlowerFrame() -> some View {
        environment(\.colorScheme, .dark)
    }

    /// The white area inside the teal frame.
    func flowerInterior(radius: CGFloat = 13) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return self
            .tint(FlowerStyle.accent)
            .environment(\.colorScheme, .light)
            .background(Color.white, in: shape)
            .clipShape(shape)
    }

    func flowerCard(selected: Bool = false, tint: Color = FlowerStyle.accent, padding: CGFloat = 11) -> some View {
        let shape = RoundedRectangle(cornerRadius: FlowerStyle.cardRadius, style: .continuous)
        return self
            .padding(padding)
            .background(selected ? tint.opacity(0.12) : FlowerStyle.fill, in: shape)
            .overlay(shape.stroke(selected ? tint.opacity(0.55) : FlowerStyle.stroke, lineWidth: 1))
    }

    func flowerField() -> some View {
        let shape = RoundedRectangle(cornerRadius: FlowerStyle.controlRadius, style: .continuous)
        return self
            .textFieldStyle(.plain)
            .font(.system(size: 12))
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(FlowerStyle.fill, in: shape)
            .overlay(shape.stroke(FlowerStyle.stroke, lineWidth: 1))
    }
}

struct FlowerIconButton: View {
    let symbol: String
    let help: String
    var active = false
    let action: () -> Void

    @State private var hovering = false
    @Environment(\.colorScheme) private var colorScheme

    /// Teal on the white inside, white on the teal frame.
    private var highlight: Color { colorScheme == .dark ? .white : FlowerStyle.accent }

    var body: some View {
        Button {
            FlowerHaptics.tap()
            action()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .frame(width: 28, height: 28)
                .foregroundStyle(active ? highlight : Color.secondary)
                .background(
                    active ? highlight.opacity(0.2) : (hovering ? FlowerStyle.fill : Color.clear),
                    in: RoundedRectangle(cornerRadius: FlowerStyle.controlRadius, style: .continuous)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(help)
        .accessibilityLabel(help)
    }
}

/// A row of equal-width choices, used for the tabs, models and dim presets.
struct FlowerSegments<Value: Hashable>: View {
    let options: [(value: Value, label: String)]
    let selection: Value?
    var tint: Color = FlowerStyle.accent
    let select: (Value) -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.value) { option in
                let selected = selection == option.value
                Button {
                    if !selected { FlowerHaptics.tap() }
                    select(option.value)
                } label: {
                    Text(option.label)
                        .font(.system(size: 11, weight: selected ? .semibold : .regular))
                        .foregroundStyle(selected ? Color.primary : Color.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(
                            selected ? (colorScheme == .dark ? Color.white : tint).opacity(0.24) : Color.clear,
                            in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(FlowerStyle.fill, in: RoundedRectangle(cornerRadius: FlowerStyle.controlRadius, style: .continuous))
    }
}
