// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AppKit
import SceneKit
import simd

enum BoulderMood { case idle, thinking, listening, speaking, happy }

/// The 3D character on the desktop: a small stone figure with snow on its
/// head. It breathes, blinks, looks at the pointer, hops and waves.
final class BoulderBotScene: SCNView {
    var mood: BoulderMood = .idle {
        didSet { if mood != oldValue { moodChanged() } }
    }

    private let figure = SCNNode()
    /// Carries the hops and tilts, so they do not fight with looking around.
    private let body = SCNNode()
    private var eyes: [SCNNode] = []
    private var hands: [SCNNode] = []
    private var lookTimer: Timer?
    private var blinkTimer: Timer?
    private let isStill = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

    init(size: CGFloat) {
        super.init(frame: NSRect(x: 0, y: 0, width: size, height: size), options: nil)
        backgroundColor = .clear
        antialiasingMode = .multisampling4X
        preferredFramesPerSecond = 30
        let scene = SCNScene()
        scene.background.contents = NSColor.clear
        self.scene = scene
        build(in: scene)
        moodChanged()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used from a nib") }

    /// Stands still while it cannot be seen.
    func setRunning(_ running: Bool) {
        lookTimer?.invalidate()
        blinkTimer?.invalidate()
        lookTimer = nil
        blinkTimer = nil
        isPlaying = running
        guard running, !isStill else { return }
        lookTimer = Timer.scheduledTimer(withTimeInterval: 0.12, repeats: true) { [weak self] _ in self?.look() }
        blinkTimer = Timer.scheduledTimer(withTimeInterval: 3.7, repeats: true) { [weak self] _ in self?.blink() }
    }

    // MARK: - Building

    private func build(in scene: SCNScene) {
        body.addChildNode(Self.rock(detail: 2, seed: 0.7, scale: SIMD3(1.08, 0.95, 0.98), snow: true))
        for (index, side) in [Float(-1), 1].enumerated() {
            let hand = Self.rock(detail: 1, seed: Float(index) + 2, scale: SIMD3(0.24, 0.22, 0.22), snow: false)
            hand.simdPosition = Self.handHome(index)
            body.addChildNode(hand)
            hands.append(hand)
            let foot = Self.rock(detail: 1, seed: Float(index) + 4, scale: SIMD3(0.32, 0.17, 0.38), snow: false)
            foot.simdPosition = SIMD3(side * 0.42, -0.96, 0.25)
            figure.addChildNode(foot)
        }

        let visor = SCNNode(geometry: SCNCapsule(capRadius: 0.28, height: 1.12))
        visor.geometry?.firstMaterial = Self.material(NSColor(calibratedRed: 0.06, green: 0.11, blue: 0.15, alpha: 1), shine: 0.9)
        visor.simdEulerAngles = SIMD3(0, 0, .pi / 2)
        visor.simdScale = SIMD3(1, 1, 0.9)
        visor.simdPosition = SIMD3(0, -0.10, 0.90)
        body.addChildNode(visor)

        for side in [Float(-1), 1] {
            let eye = SCNNode(geometry: SCNCapsule(capRadius: 0.065, height: 0.30))
            let glow = SCNMaterial()
            glow.lightingModel = .constant
            glow.diffuse.contents = NSColor(calibratedRed: 0.55, green: 0.97, blue: 0.90, alpha: 1)
            eye.geometry?.firstMaterial = glow
            eye.simdPosition = SIMD3(side * 0.24, -0.10, 1.12)
            body.addChildNode(eye)
            eyes.append(eye)
        }
        figure.addChildNode(body)
        scene.rootNode.addChildNode(figure)

        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = 30
        camera.simdPosition = SIMD3(0, 0.02, 6.1)
        scene.rootNode.addChildNode(camera)

        let sun = SCNNode()
        sun.light = SCNLight()
        sun.light?.type = .directional
        sun.light?.intensity = 850
        sun.simdEulerAngles = SIMD3(-0.8, -0.6, 0)
        scene.rootNode.addChildNode(sun)
        let sky = SCNNode()
        sky.light = SCNLight()
        sky.light?.type = .ambient
        sky.light?.intensity = 480
        scene.rootNode.addChildNode(sky)
    }

    private static func material(_ color: NSColor, shine: CGFloat = 0) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = shine > 0 ? .blinn : .lambert
        material.diffuse.contents = color
        material.specular.contents = NSColor(white: shine, alpha: 1)
        material.shininess = 0.6
        return material
    }

    /// A ball of flat faces, pushed in and out a little so it looks like stone.
    private static func rock(detail: Int, seed: Float, scale: SIMD3<Float>, snow: Bool) -> SCNNode {
        func bump(_ p: SIMD3<Float>) -> Float {
            let slow: Float = 0.055 * sin(p.x * 3.1 + seed) * cos(p.z * 2.7 - seed)
            let tilt: Float = 0.04 * sin(p.y * 4.3 + p.z * 2 + seed * 2)
            let fine: Float = 0.025 * sin((p.x - p.z) * 6 + seed)
            return 1 + slow + tilt + fine
        }
        var points: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var colors: [Float] = []
        for face in ball(detail: detail) {
            let middle = (face.0 + face.1 + face.2) / 3
            let edge: Float = 0.36 + 0.10 * sin(atan2(middle.z, middle.x) * 5 + 1)
            let isSnow = snow && middle.y > edge
            let push: Float = isSnow ? 1.05 : 1
            let corners = [face.0, face.1, face.2].map { (corner: SIMD3<Float>) -> SIMD3<Float> in
                let amount: Float = bump(corner) * push
                return corner * amount * scale
            }
            let normal = simd_normalize(simd_cross(corners[1] - corners[0], corners[2] - corners[0]))
            let mix: Float = 0.5 + 0.5 * sin(middle.x * 12.9 + middle.y * 78.2 + middle.z * 37.7)
            let shade: Float = 0.88 + 0.24 * mix
            let color: SIMD3<Float> = isSnow ? SIMD3(0.95, 0.98, 1) : SIMD3(0.45, 0.55, 0.64) * shade
            for corner in corners {
                points.append(SCNVector3(corner))
                normals.append(SCNVector3(normal))
                colors += [color.x, color.y, color.z]
            }
        }
        let tint = SCNGeometrySource(
            data: colors.withUnsafeBufferPointer { Data(buffer: $0) }, semantic: .color, vectorCount: points.count,
            usesFloatComponents: true, componentsPerVector: 3, bytesPerComponent: MemoryLayout<Float>.size,
            dataOffset: 0, dataStride: MemoryLayout<Float>.size * 3
        )
        let order = (0..<Int32(points.count)).map { $0 }
        let geometry = SCNGeometry(
            sources: [SCNGeometrySource(vertices: points), SCNGeometrySource(normals: normals), tint],
            elements: [SCNGeometryElement(indices: order, primitiveType: .triangles)]
        )
        let stone = material(.white)
        stone.isDoubleSided = true
        geometry.firstMaterial = stone
        return SCNNode(geometry: geometry)
    }

    private typealias Face = (SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)

    /// An even ball of triangles: an icosahedron, split `detail` times.
    private static func ball(detail: Int) -> [Face] {
        let t: Float = 1.618034
        let corners: [SIMD3<Float>] = [
            SIMD3(-1, t, 0), SIMD3(1, t, 0), SIMD3(-1, -t, 0), SIMD3(1, -t, 0),
            SIMD3(0, -1, t), SIMD3(0, 1, t), SIMD3(0, -1, -t), SIMD3(0, 1, -t),
            SIMD3(t, 0, -1), SIMD3(t, 0, 1), SIMD3(-t, 0, -1), SIMD3(-t, 0, 1)
        ]
        let order: [[Int]] = [
            [0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6],
            [7, 1, 8], [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10],
            [8, 6, 7], [9, 8, 1]
        ]
        let ends = corners.map { (corner: SIMD3<Float>) -> SIMD3<Float> in simd_normalize(corner) }
        var faces: [Face] = []
        for three in order { faces.append((ends[three[0]], ends[three[1]], ends[three[2]])) }
        for _ in 0..<detail {
            var finer: [Face] = []
            for face in faces {
                let ab = simd_normalize(face.0 + face.1)
                let bc = simd_normalize(face.1 + face.2)
                let ca = simd_normalize(face.2 + face.0)
                finer.append((face.0, ab, ca))
                finer.append((ab, face.1, bc))
                finer.append((ca, bc, face.2))
                finer.append((ab, bc, ca))
            }
            faces = finer
        }
        return faces
    }

    // MARK: - Moving

    private func look() {
        guard let window, window.isVisible else { return }
        let mouse = NSEvent.mouseLocation
        let dx = Float(mouse.x - window.frame.midX)
        let dy = Float(mouse.y - window.frame.midY)
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.25
        figure.simdEulerAngles = SIMD3(-atan(dy / 500) * 0.35 + 0.06, atan(dx / 420) * 0.5, 0)
        SCNTransaction.commit()
    }

    private func blink() {
        let close = SCNAction.customAction(duration: 0.18) { node, time in
            let part = Float(time / 0.18)
            node.simdScale.y = max(abs(part * 2 - 1), 0.08)
        }
        for eye in eyes { eye.runAction(close, forKey: "blink") }
    }

    private func moodChanged() {
        body.removeAction(forKey: "mood")
        for (index, hand) in hands.enumerated() {
            hand.removeAction(forKey: "wave")
            hand.simdPosition = Self.handHome(index)
        }
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.2
        for eye in eyes {
            eye.simdScale = mood == .listening ? SIMD3(1.15, 1.25, 1) : (mood == .thinking ? SIMD3(1.1, 0.35, 1) : SIMD3(1, 1, 1))
        }
        SCNTransaction.commit()
        guard !isStill else { return }

        let move: SCNAction
        switch mood {
        case .idle:
            move = Self.bounce(0.05, 1.6)
        case .listening:
            move = .sequence([.rotateTo(x: 0, y: 0, z: 0.12, duration: 0.5), .rotateTo(x: 0, y: 0, z: 0.05, duration: 0.7)])
        case .thinking:
            move = .sequence([.rotateTo(x: 0, y: 0, z: 0.14, duration: 0.45), .rotateTo(x: 0, y: 0, z: -0.14, duration: 0.45)])
        case .speaking:
            move = Self.bounce(0.09, 0.24)
        case .happy:
            move = Self.bounce(0.30, 0.2)
            hands.last?.runAction(.repeat(.sequence([.moveBy(x: 0.05, y: 0.5, z: 0, duration: 0.18),
                                                     .moveBy(x: -0.05, y: -0.5, z: 0, duration: 0.18)]), count: 4), forKey: "wave")
        }
        let settle = SCNAction.group([.move(to: SCNVector3Zero, duration: 0.15), .rotateTo(x: 0, y: 0, z: 0, duration: 0.15)])
        body.runAction(.sequence([settle, .repeatForever(move)]), forKey: "mood")
    }

    private static func handHome(_ index: Int) -> SIMD3<Float> {
        SIMD3(index == 0 ? -1.18 : 1.18, -0.28, 0.28)
    }

    private static func bounce(_ height: CGFloat, _ time: TimeInterval) -> SCNAction {
        let up = SCNAction.moveBy(x: 0, y: height, z: 0, duration: time)
        up.timingMode = .easeInEaseOut
        let down = SCNAction.moveBy(x: 0, y: -height, z: 0, duration: time)
        down.timingMode = .easeInEaseOut
        return .sequence([up, down])
    }
}
