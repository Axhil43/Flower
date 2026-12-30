// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AppKit
import SceneKit
import simd

/// The shape of Boulder's bot: a small stone made of blocks, with a dark face, gold eyes and one gold seam.
/// The 3D bot and the small flat face both read it, so they always match.
enum BoulderBlocks {
    typealias Cell = SIMD3<Int>
    typealias Spot = SIMD2<Int>

    enum Paint { case stone(Int), face, gold }

    static let width = 15
    static let height = 12
    static let depth = 11

    /// Whether a block belongs to the squarish stone, a little wider at the bottom.
    static func isInside(_ x: Int, _ y: Int, _ z: Int) -> Bool {
        let u: Double = (Double(x) - 7) / 7.5
        let v: Double = (Double(y) - 5.5) / 6
        let w: Double = (Double(z) - 5) / 5.5
        let grow: Double = 1 - 0.10 * v
        let across: Double = pow(abs(u / grow), 3.4)
        let up: Double = pow(abs(v), 3.6)
        let deep: Double = pow(abs(w / grow), 3.4)
        return across + up + deep <= 1
    }

    /// The block closest to the viewer at a place on the face.
    static func front(_ x: Int, _ y: Int) -> Int? {
        (0..<depth).last { isInside(x, y, $0) }
    }

    static func isFacePlate(_ x: Int, _ y: Int) -> Bool {
        guard (2...12).contains(x), (4...8).contains(y) else { return false }
        let isCorner = (x == 2 || x == 12) && (y == 4 || y == 8)
        return !isCorner
    }

    static func shade(_ x: Int, _ y: Int, _ z: Int) -> Int {
        abs(x * 7 + y * 13 + z * 5 + (x * y) % 3) % 4
    }

    /// Where the gold seam runs over the top, as x and z.
    static let seam: [Spot] = [Spot(11, 9), Spot(11, 8), Spot(12, 7), Spot(11, 6), Spot(12, 5), Spot(12, 4)]

    static func stone() -> [Cell: Paint] {
        var blocks: [Cell: Paint] = [:]
        for x in 0..<width {
            for y in 0..<height {
                for z in 0..<depth where isInside(x, y, z) {
                    blocks[Cell(x, y, z)] = .stone(shade(x, y, z))
                }
            }
        }
        for x in 0..<width {
            for y in 0..<height where isFacePlate(x, y) {
                if let z = front(x, y) { blocks[Cell(x, y, z)] = .face }
            }
        }
        for spot in seam {
            if let top = (0..<height).last(where: { isInside(spot.x, $0, spot.y) }) {
                blocks[Cell(spot.x, top, spot.y)] = .gold
            }
        }
        return blocks
    }

    static func box(_ wide: Int, _ high: Int, _ deep: Int) -> [Cell: Paint] {
        var blocks: [Cell: Paint] = [:]
        for x in 0..<wide {
            for y in 0..<high {
                for z in 0..<deep { blocks[Cell(x, y, z)] = .stone((x + y + z) % 3) }
            }
        }
        return blocks
    }

    // MARK: - Faces

    private static func eyes(_ columns: [Int], _ rows: ClosedRange<Int>) -> [Spot] {
        columns.flatMap { (x: Int) -> [Spot] in rows.map { (y: Int) -> Spot in Spot(x, y) } }
    }

    static let open: [Spot] = eyes([4, 5, 9, 10], 5...7)
    static let half: [Spot] = eyes([4, 5, 9, 10], 5...6)
    static let shut: [Spot] = eyes([3, 4, 5, 9, 10, 11], 5...5)
    static let lookLeft: [Spot] = eyes([3, 4, 8, 9], 6...7)
    static let lookRight: [Spot] = eyes([5, 6, 10, 11], 6...7)
    static let talkSmall: [Spot] = eyes([4, 5, 9, 10], 6...7) + [Spot(7, 4)]
    static let talkWide: [Spot] = eyes([4, 5, 9, 10], 6...7) + [Spot(6, 4), Spot(7, 4), Spot(8, 4)]
    static let happy: [Spot] = [Spot(3, 5), Spot(4, 6), Spot(5, 6), Spot(6, 5), Spot(8, 5), Spot(9, 6), Spot(10, 6), Spot(11, 5)]
}

/// The 3D bot on the desktop. It has the same handles as the old one, so it can take its place.
final class BoulderBlockBot: SCNView {
    var mood: BoulderMood = .idle {
        didSet { if mood != oldValue { moodChanged() } }
    }
    /// Kept so the old bot's callers still fit. This one carries no tools.
    var holdsWrench = false

    private let figure = SCNNode()
    private let body = SCNNode()
    private let face = SCNNode()
    private var arms: [SCNNode] = []
    private var feet: [SCNNode] = []
    private var lookTimer: Timer?
    private var faceTimer: Timer?
    private var beat = 0
    private var shown: [BoulderBlocks.Spot] = []
    private let isStill = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

    private static let block: Float = 0.142
    private static let gold = SIMD3<Float>(1.0, 0.74, 0.20)
    private static let dark = SIMD3<Float>(0.030, 0.032, 0.040)
    private static let stones: [SIMD3<Float>] = [
        SIMD3(0.235, 0.245, 0.270), SIMD3(0.275, 0.285, 0.310), SIMD3(0.200, 0.210, 0.235), SIMD3(0.310, 0.320, 0.345)
    ]

    init(size: CGFloat) {
        super.init(frame: NSRect(x: 0, y: 0, width: size, height: size), options: nil)
        backgroundColor = .clear
        antialiasingMode = .multisampling4X
        preferredFramesPerSecond = 60
        let world = SCNScene()
        world.background.contents = NSColor.clear
        scene = world
        build(in: world)
        moodChanged()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used from a nib") }

    /// Stands still while it cannot be seen.
    func setRunning(_ running: Bool) {
        lookTimer?.invalidate()
        faceTimer?.invalidate()
        lookTimer = nil
        faceTimer = nil
        isPlaying = running
        guard running, !isStill else { return }
        lookTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in self?.look() }
        faceTimer = Timer.scheduledTimer(withTimeInterval: 0.13, repeats: true) { [weak self] _ in self?.nextFace() }
    }

    // MARK: - Building

    private func build(in world: SCNScene) {
        let stone = SCNNode(geometry: Self.mesh(BoulderBlocks.stone(), middle: SIMD3(7, 5.5, 5)))
        body.addChildNode(stone)
        body.addChildNode(face)
        let size = Self.block
        for side in [Float(-1), 1] {
            // Hung from the shoulder, so turning the node swings the arm.
            let arm = SCNNode(geometry: Self.mesh(BoulderBlocks.box(2, 4, 3), middle: SIMD3(0.5, 3, 1)))
            arm.simdPosition = SIMD3(side * 8.7 * size, 0.2 * size, 0)
            body.addChildNode(arm)
            arms.append(arm)
            let foot = SCNNode(geometry: Self.mesh(BoulderBlocks.box(3, 2, 5), middle: SIMD3(1, 1, 2)))
            foot.simdPosition = SIMD3(side * 3 * size, -6.6 * size, 0.6 * size)
            figure.addChildNode(foot)
            feet.append(foot)
        }
        figure.addChildNode(body)
        figure.simdPosition = SIMD3(0, 0.08, 0)
        world.rootNode.addChildNode(figure)
        show(BoulderBlocks.open)

        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = 30
        camera.simdPosition = SIMD3(0, 1.5, 7.2)
        camera.simdEulerAngles = SIMD3(-0.205, 0, 0)
        world.rootNode.addChildNode(camera)

        addLight(to: world, kind: .directional, strength: 1150, color: .white, turn: SIMD3(-0.9, -0.5, 0))
        addLight(to: world, kind: .ambient, strength: 420, color: .white, turn: SIMD3(0, 0, 0))
        // Warm light from behind draws a thin gold edge on dark wallpapers.
        let warm = NSColor(calibratedRed: 1, green: 0.76, blue: 0.36, alpha: 1)
        addLight(to: world, kind: .directional, strength: 520, color: warm, turn: SIMD3(-0.3, 2.6, 0))
    }

    private func addLight(to world: SCNScene, kind: SCNLight.LightType, strength: CGFloat, color: NSColor, turn: SIMD3<Float>) {
        let light = SCNLight()
        light.type = kind
        light.intensity = strength
        light.color = color
        let node = SCNNode()
        node.light = light
        node.simdEulerAngles = turn
        world.rootNode.addChildNode(node)
    }

    private struct Side {
        let step: SIMD3<Int>
        let corners: [SIMD3<Float>]
    }

    private static let sides: [Side] = [
        Side(step: SIMD3(0, 1, 0), corners: [SIMD3(0, 1, 1), SIMD3(1, 1, 1), SIMD3(1, 1, 0), SIMD3(0, 1, 0)]),
        Side(step: SIMD3(0, -1, 0), corners: [SIMD3(0, 0, 0), SIMD3(1, 0, 0), SIMD3(1, 0, 1), SIMD3(0, 0, 1)]),
        Side(step: SIMD3(0, 0, 1), corners: [SIMD3(0, 0, 1), SIMD3(1, 0, 1), SIMD3(1, 1, 1), SIMD3(0, 1, 1)]),
        Side(step: SIMD3(0, 0, -1), corners: [SIMD3(1, 0, 0), SIMD3(0, 0, 0), SIMD3(0, 1, 0), SIMD3(1, 1, 0)]),
        Side(step: SIMD3(1, 0, 0), corners: [SIMD3(1, 0, 1), SIMD3(1, 0, 0), SIMD3(1, 1, 0), SIMD3(1, 1, 1)]),
        Side(step: SIMD3(-1, 0, 0), corners: [SIMD3(0, 0, 0), SIMD3(0, 0, 1), SIMD3(0, 1, 1), SIMD3(0, 1, 0)])
    ]

    /// One mesh for many blocks: only the sides that can be seen, each a touch smaller so thin joints show.
    private static func mesh(_ blocks: [BoulderBlocks.Cell: BoulderBlocks.Paint], middle: SIMD3<Float>) -> SCNGeometry {
        var plain = Quads()
        var glowing = Quads()
        for (cell, paint) in blocks {
            var color = gold
            var glows = false
            switch paint {
            case .stone(let shade): color = stones[shade % stones.count]
            case .face: color = dark
            case .gold: glows = true
            }
            let corner = SIMD3<Float>(Float(cell.x), Float(cell.y), Float(cell.z)) - middle - SIMD3<Float>(repeating: 0.5)
            for side in sides where blocks[cell &+ side.step] == nil {
                let normal = SIMD3<Float>(Float(side.step.x), Float(side.step.y), Float(side.step.z))
                let points = side.corners.map { (point: SIMD3<Float>) -> SIMD3<Float> in
                    let inset: SIMD3<Float> = (point - SIMD3<Float>(repeating: 0.5)) * 0.965
                    return (corner + SIMD3<Float>(repeating: 0.5) + inset) * block
                }
                if glows { glowing.add(points, normal, color) } else { plain.add(points, normal, color) }
            }
        }
        return Quads.geometry(plain: plain, glowing: glowing)
    }

    private struct Quads {
        var points: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var colors: [Float] = []

        mutating func add(_ corners: [SIMD3<Float>], _ normal: SIMD3<Float>, _ color: SIMD3<Float>) {
            // SceneKit reads corner colors as linear light, so screen colors are converted first.
            let light = SIMD3<Float>(pow(color.x, 2.2), pow(color.y, 2.2), pow(color.z, 2.2))
            for index in [0, 1, 2, 0, 2, 3] {
                points.append(SCNVector3(corners[index]))
                normals.append(SCNVector3(normal))
                colors += [light.x, light.y, light.z]
            }
        }

        static func geometry(plain: Quads, glowing: Quads) -> SCNGeometry {
            let points = plain.points + glowing.points
            let colors = plain.colors + glowing.colors
            let stride = MemoryLayout<Float>.size * 3
            let tint = SCNGeometrySource(
                data: colors.withUnsafeBufferPointer { Data(buffer: $0) }, semantic: .color, vectorCount: points.count,
                usesFloatComponents: true, componentsPerVector: 3, bytesPerComponent: MemoryLayout<Float>.size,
                dataOffset: 0, dataStride: stride
            )
            var elements: [SCNGeometryElement] = []
            var materials: [SCNMaterial] = []
            let split = Int32(plain.points.count)
            if split > 0 {
                elements.append(SCNGeometryElement(indices: Array(0..<split), primitiveType: .triangles))
                let stone = SCNMaterial()
                stone.lightingModel = .lambert
                stone.diffuse.contents = NSColor.white
                materials.append(stone)
            }
            if !glowing.points.isEmpty {
                elements.append(SCNGeometryElement(indices: Array(split..<Int32(points.count)), primitiveType: .triangles))
                let light = SCNMaterial()
                light.lightingModel = .constant
                light.diffuse.contents = NSColor.white
                materials.append(light)
            }
            let sources = [SCNGeometrySource(vertices: points), SCNGeometrySource(normals: plain.normals + glowing.normals), tint]
            let geometry = SCNGeometry(sources: sources, elements: elements)
            geometry.materials = materials
            return geometry
        }
    }

    // MARK: - Face

    private func show(_ spots: [BoulderBlocks.Spot]) {
        guard spots != shown else { return }
        shown = spots
        var quads = Quads()
        for spot in spots {
            guard let z = BoulderBlocks.front(spot.x, spot.y) else { continue }
            let middle = SIMD3<Float>(Float(spot.x) - 7, Float(spot.y) - 5.5, Float(z) - 5 + 0.56)
            let ends: [SIMD3<Float>] = [SIMD3(-0.5, -0.5, 0), SIMD3(0.5, -0.5, 0), SIMD3(0.5, 0.5, 0), SIMD3(-0.5, 0.5, 0)]
            let corners = ends.map { (end: SIMD3<Float>) -> SIMD3<Float> in (middle + end) * Self.block }
            quads.add(corners, SIMD3(0, 0, 1), Self.gold)
        }
        face.geometry = Quads.geometry(plain: Quads(), glowing: quads)
    }

    private func nextFace() {
        guard window?.isVisible == true else { return }
        beat += 1
        switch mood {
        case .idle: show(beat % 24 == 0 ? BoulderBlocks.shut : BoulderBlocks.open)
        case .listening: show(beat % 30 == 0 ? BoulderBlocks.shut : BoulderBlocks.open)
        case .thinking: show(beat % 12 < 6 ? BoulderBlocks.lookLeft : BoulderBlocks.lookRight)
        case .speaking: show(beat % 2 == 0 ? BoulderBlocks.talkSmall : BoulderBlocks.talkWide)
        case .happy: show(BoulderBlocks.happy)
        case .working: show(BoulderBlocks.half)
        }
    }

    // MARK: - Moving

    private func look() {
        guard let window, window.isVisible else { return }
        let mouse = NSEvent.mouseLocation
        let dx = Float(mouse.x - window.frame.midX)
        let dy = Float(mouse.y - window.frame.midY)
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.12
        figure.simdEulerAngles = SIMD3(-atan(dy / 500) * 0.30, atan(dx / 420) * 0.55, 0)
        SCNTransaction.commit()
    }

    /// Steps while the bot's window travels to the place where it clicks.
    func setWalking(_ walking: Bool) {
        for (index, foot) in feet.enumerated() {
            foot.removeAction(forKey: "walk")
            let floor = -6.6 * Self.block
            foot.simdPosition.y = floor
            guard walking, !isStill else { continue }
            let up = SCNAction.moveBy(x: 0, y: 0.16, z: 0, duration: 0.10)
            let down = SCNAction.moveBy(x: 0, y: -0.16, z: 0, duration: 0.10)
            let step = SCNAction.repeatForever(.sequence([up, down, .wait(duration: 0.20)]))
            foot.runAction(.sequence([.wait(duration: index == 0 ? 0 : 0.20), step]), forKey: "walk")
        }
    }

    private func moodChanged() {
        beat = 0
        body.removeAction(forKey: "mood")
        for arm in arms { arm.removeAction(forKey: "arm") }
        switch mood {
        case .idle, .listening: show(BoulderBlocks.open)
        case .thinking: show(BoulderBlocks.lookLeft)
        case .speaking: show(BoulderBlocks.talkSmall)
        case .happy: show(BoulderBlocks.happy)
        case .working: show(BoulderBlocks.half)
        }
        guard !isStill else { return }
        let settle = SCNAction.group([.move(to: SCNVector3Zero, duration: 0.12), .rotateTo(x: 0, y: 0, z: 0, duration: 0.12)])
        body.runAction(.sequence([settle, .repeatForever(motion())]), forKey: "mood")
        let rest = SCNAction.rotateTo(x: 0, y: 0, z: 0, duration: 0.15)
        for (index, arm) in arms.enumerated() { arm.runAction(.sequence([rest, armMotion(index)]), forKey: "arm") }
    }

    private func motion() -> SCNAction {
        switch mood {
        case .idle: return Self.bounce(0.05, 0.9)
        case .listening:
            return .sequence([.rotateTo(x: 0.05, y: 0, z: 0.10, duration: 0.35), .rotateTo(x: 0.05, y: 0, z: 0.04, duration: 0.45)])
        case .thinking:
            return .sequence([.rotateTo(x: 0, y: 0.10, z: 0.05, duration: 0.7), .rotateTo(x: 0, y: -0.10, z: -0.05, duration: 0.7)])
        case .speaking: return Self.bounce(0.05, 0.22)
        case .happy: return Self.bounce(0.26, 0.18)
        case .working: return Self.bounce(0.03, 0.16)
        }
    }

    private func armMotion(_ index: Int) -> SCNAction {
        let side: CGFloat = index == 0 ? -1 : 1
        switch mood {
        case .happy:
            let up = SCNAction.rotateTo(x: 0, y: 0, z: side * 2.6, duration: 0.18)
            let wave = SCNAction.sequence([.rotateBy(x: 0, y: 0, z: 0.35, duration: 0.14), .rotateBy(x: 0, y: 0, z: -0.35, duration: 0.14)])
            return .sequence([up, .repeatForever(wave)])
        case .working:
            let tap = SCNAction.sequence([.rotateTo(x: -1.3, y: 0, z: 0, duration: 0.09), .rotateTo(x: -0.9, y: 0, z: 0, duration: 0.09)])
            return .sequence([.wait(duration: index == 0 ? 0 : 0.09), .repeatForever(tap)])
        case .speaking:
            let open = SCNAction.sequence([.rotateTo(x: -0.5, y: 0, z: side * 0.35, duration: 0.3), .rotateTo(x: 0, y: 0, z: 0, duration: 0.35)])
            return .sequence([.wait(duration: index == 0 ? 0 : 0.35), .repeatForever(open)])
        case .thinking where index == 1:
            return .rotateTo(x: -2.0, y: 0, z: -0.35, duration: 0.25)
        default:
            return .wait(duration: 0.1)
        }
    }

    private static func bounce(_ height: CGFloat, _ time: TimeInterval) -> SCNAction {
        let up = SCNAction.moveBy(x: 0, y: height, z: 0, duration: time)
        up.timingMode = .easeInEaseOut
        let down = SCNAction.moveBy(x: 0, y: -height, z: 0, duration: time)
        down.timingMode = .easeInEaseOut
        return .sequence([up, down])
    }
}
