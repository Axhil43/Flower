// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import SwiftUI

/// Switches for what Boulder AI may offer to do.
struct BoulderPluginsView: View {
    @ObservedObject private var plugins = BoulderPlugins.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("Ask in the chat, such as “remind me to study at 5” or “open Spotify”. Boulder shows a button, and nothing happens until you press it. By voice it does it right away.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(BoulderPlugin.allCases) { plugin in
                    HStack(spacing: 10) {
                        Image(systemName: plugin.symbol)
                            .font(.system(size: 14))
                            .foregroundStyle(FlowerStyle.accent)
                            .frame(width: 24)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(plugin.title).font(.system(size: 12, weight: .semibold))
                            Text(plugin.detail)
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Toggle(plugin.title, isOn: Binding(get: { plugins.isOn(plugin) },
                                                           set: { plugins.set(plugin, on: $0) }))
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }
                    .flowerCard()
                }
            }
            .padding(.horizontal, FlowerStyle.pad)
            .padding(.bottom, 12)
        }
    }
}
