// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AVFoundation
import SwiftUI

/// Turns hand control on and says what each sign does.
struct BoulderMotionView: View {
    @ObservedObject private var motion = BoulderMotion.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 18) {
                    preview
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Control your Mac with your hand").font(.system(size: 17, weight: .semibold))
                        Text("Sit so your camera sees your hand, about an arm's length away. Pictures stay on this Mac and are not kept.")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Button(motion.isOn ? "Turn the camera off" : "Turn the camera on") { motion.toggle() }
                            .buttonStyle(.borderedProminent)
                        Text(motion.problem ?? (motion.isOn ? motion.seen : "The camera is off."))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(motion.problem == nil ? FlowerStyle.accent : FlowerStyle.warning)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                heading("Always")
                line("hand.point.up.left", "Point with one finger", "Moves the pointer")
                line("hand.pinch", "Pinch thumb and finger", "Clicks")
                line("hand.draw", "Two fingers, up or down", "Scrolls")
                line("hand.raised.slash", "Hold a fist", "Stops everything")
                heading("Yours to choose")
                Text("Write what each sign does, the way you would say it. “listen” makes Boulder hear you.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                ForEach(BoulderMotion.Sign.allCases) { sign in
                    HStack(spacing: 12) {
                        Image(systemName: sign.symbol).foregroundStyle(FlowerStyle.accent).frame(width: 24)
                        Text(sign.title).font(.system(size: 12.5)).frame(width: 180, alignment: .leading)
                        TextField(sign.usual, text: Binding(get: { motion.words(for: sign) }, set: { motion.set($0, for: sign) })).flowerField()
                    }
                    .flowerCard()
                }
            }
            .padding(FlowerStyle.pad)
        }
    }

    private var preview: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.black)
            if let session = motion.session, motion.isOn {
                BoulderCameraPicture(session: session)
                Canvas { context, size in
                    for joint in motion.joints {
                        let dot = CGRect(x: joint.x * size.width - 4, y: joint.y * size.height - 4, width: 8, height: 8)
                        context.fill(Path(ellipseIn: dot), with: .color(FlowerStyle.accent))
                    }
                }
            } else {
                Image(systemName: "hand.raised").font(.system(size: 40, weight: .light)).foregroundStyle(.secondary)
            }
        }
        .frame(width: 280, height: 210)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(FlowerStyle.stroke, lineWidth: 1))
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary).padding(.top, 4)
    }

    private func line(_ symbol: String, _ sign: String, _ result: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).foregroundStyle(FlowerStyle.accent).frame(width: 24)
            Text(sign).font(.system(size: 12.5)).frame(width: 180, alignment: .leading)
            Text(result).font(.system(size: 12.5)).foregroundStyle(.secondary)
            Spacer()
        }
        .flowerCard()
    }
}

/// The camera's picture, mirrored.
private struct BoulderCameraPicture: NSViewRepresentable {
    let session: AVCaptureSession

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        if let connection = layer.connection, connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = true
        }
        view.layer = layer
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        (view.layer as? AVCaptureVideoPreviewLayer)?.session = session
    }
}
