// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AppKit
import SwiftUI
import WebKit

/// Mirrors all major Flowbar apps (ChatGPT, Claude, Gemini, Brave, Gmail,
/// Spotify, YouTube, Khan Academy, IXL, Duolingo, GradeWay, Instagram, TikTok)
/// either inside an embedded WKWebView browser or directly in Brave / native app.
struct FlowbarQuickAppsView: View {
    @State private var selectedCategory = "All"
    @State private var mirroredURL: URL?
    @State private var mirroredTitle: String = ""

    private let categories = ["All", "AI", "Study", "Browser", "Media", "Social", "Productivity"]

    private var filteredApps: [FlowbarQuickApp] {
        guard selectedCategory != "All" else { return FlowbarQuickApp.catalog }
        return FlowbarQuickApp.catalog.filter { $0.category == selectedCategory }
    }

    var body: some View {
        if let url = mirroredURL {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Button {
                        mirroredURL = nil
                    } label: {
                        Label("Apps", systemImage: "chevron.left")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Text(mirroredTitle)
                        .font(.system(size: 11.5, weight: .bold))
                        .lineLimit(1)
                    Spacer()

                    Button {
                        openInBraveOrDefault(url)
                    } label: {
                        Image(systemName: "arrow.up.right.square")
                            .font(.system(size: 12))
                    }
                    .buttonStyle(.plain)
                    .help("Open in Brave / Browser")
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)

                FlowbarWebMirrorView(url: url)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            VStack(spacing: 8) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(categories, id: \.self) { cat in
                            let selected = selectedCategory == cat
                            Button {
                                selectedCategory = cat
                            } label: {
                                Text(cat)
                                    .font(.system(size: 10, weight: selected ? .bold : .medium))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(selected ? Color.accentColor.opacity(0.28) : Color.white.opacity(0.06), in: Capsule())
                                    .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 10)
                }

                ScrollView {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 9) {
                        ForEach(filteredApps) { app in
                            Button {
                                if let url = URL(string: app.url) {
                                    mirroredTitle = app.name
                                    mirroredURL = url
                                }
                            } label: {
                                VStack(spacing: 6) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 12)
                                            .fill(app.accentColor.opacity(0.16))
                                            .frame(width: 44, height: 44)
                                        if let iconName = app.iconName, let img = FlowbarIconLoader.image(named: iconName) {
                                            Image(nsImage: img)
                                                .resizable()
                                                .scaledToFit()
                                                .frame(width: 28, height: 28)
                                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                        } else {
                                            Image(systemName: app.sfSymbol)
                                                .font(.system(size: 19, weight: .semibold))
                                                .foregroundStyle(app.accentColor)
                                        }
                                    }
                                    Text(app.name)
                                        .font(.system(size: 10, weight: .semibold))
                                        .lineLimit(1)
                                    Text(app.category)
                                        .font(.system(size: 8.5))
                                        .foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 12))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.08), lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button("Open inside Side Hub") {
                                    if let url = URL(string: app.url) {
                                        mirroredTitle = app.name
                                        mirroredURL = url
                                    }
                                }
                                Button("Open in Brave / Browser") {
                                    if let url = URL(string: app.url) { openInBraveOrDefault(url) }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
                }
            }
        }
    }

    private func openInBraveOrDefault(_ url: URL) {
        if let braveURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.brave.Browser") {
            let cfg = NSWorkspace.OpenConfiguration()
            NSWorkspace.shared.open([url], withApplicationAt: braveURL, configuration: cfg)
        } else {
            NSWorkspace.shared.open(url)
        }
    }
}

private struct FlowbarWebMirrorView: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()
        let web = WKWebView(frame: .zero, configuration: cfg)
        web.load(URLRequest(url: url))
        return web
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {
        if nsView.url != url {
            nsView.load(URLRequest(url: url))
        }
    }
}
