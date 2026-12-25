// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AppKit
import SpriteKit
import SwiftUI

/// Snow inside the side panel: it falls over the white area and lies along its
/// bottom, where scrolling or dragging rolls it into balls. Two balls on top
/// of each other make a snowman. Clicks anywhere else reach the panel.
final class FlowerSnow {
    static let shared = FlowerSnow()

    /// How much room the panel leaves for the snow on the ground.
    static let groundHeight: CGFloat = 24

    private weak var container: NSView?
    private var host: FlowerSnowHost?
    private var isRunning = false
    /// The white area, measured from the panel's top left corner.
    private var interior = CGRect.zero

    private init() {}

    /// Puts the panel's own view and the snow above it into one container.
    func wrap(_ content: NSView, size: NSSize) -> NSView {
        let container = NSView(frame: NSRect(origin: .zero, size: size))
        content.frame = container.bounds
        content.autoresizingMask = [.width, .height]
        container.addSubview(content)
        self.container = container
        sync()
        return container
    }

    func place(in area: CGRect) {
        interior = area
        layout()
    }

    func sync() {
        guard let container else { return }
        guard FlowbarSettings.shared.snowEnabled else {
            host?.removeFromSuperview()
            host = nil
            return
        }
        guard host == nil else { return }
        let fresh = FlowerSnowHost(frame: .zero)
        container.addSubview(fresh)
        host = fresh
        layout()
        fresh.snow.isPaused = !isRunning
    }

    /// Stands still while the panel is closed, so it costs nothing.
    func setRunning(_ running: Bool) {
        isRunning = running
        host?.snow.isPaused = !running
    }

    private func layout() {
        guard let container, let host, interior.width > 60, interior.height > 60 else { return }
        let frame = NSRect(x: interior.minX, y: container.bounds.height - interior.maxY,
                           width: interior.width, height: interior.height)
        guard host.frame != frame else { return }
        host.frame = frame
        host.snow.frame = host.bounds
        host.start()
    }
}

/// Keeps the snow inside the rounded corners of the white area.
private final class FlowerSnowHost: NSView {
    let snow = FlowerSnowView(frame: .zero)

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 13
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        snow.allowsTransparency = true
        snow.preferredFramesPerSecond = 30
        addSubview(snow)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used from a nib") }

    func start() {
        guard snow.scene == nil else { return }
        snow.presentScene(FlowerSnowScene(size: bounds.size))
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit === self ? nil : hit
    }
}

private final class FlowerSnowView: SKView {
    private var field: FlowerSnowScene? { scene as? FlowerSnowScene }

    /// Only snow takes the pointer; everything else belongs to the panel below.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let spot = superview.map { convert(point, from: $0) } ?? point
        return field?.isSnow(at: spot) == true ? self : nil
    }

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private func spot(_ event: NSEvent) -> CGPoint { convert(event.locationInWindow, from: nil) }

    override func mouseDown(with event: NSEvent) { field?.press(at: spot(event), clicks: event.clickCount) }
    override func mouseDragged(with event: NSEvent) { field?.drag(to: spot(event), by: event.deltaX) }
    override func mouseUp(with event: NSEvent) { field?.letGo() }
    override func scrollWheel(with event: NSEvent) { field?.scroll(event, at: spot(event)) }
}

private final class FlowerSnowball: SKSpriteNode {
    /// The ball this one stands on.
    weak var base: FlowerSnowball?
    private(set) var radius: CGFloat = 0

    func resize(to radius: CGFloat) {
        self.radius = radius
        size = CGSize(width: radius * 2, height: radius * 2)
        let old = physicsBody
        let body = SKPhysicsBody(circleOfRadius: radius)
        body.restitution = 0.05
        body.friction = 0.95
        body.linearDamping = 1
        body.angularDamping = 3
        body.velocity = old?.velocity ?? .zero
        body.affectedByGravity = old?.affectedByGravity ?? true
        physicsBody = body
    }
}

private final class FlowerSnowScene: SKScene {
    private static let floor: CGFloat = 13
    private static let smallest: CGFloat = 11
    private static let largest: CGFloat = 46
    private static let mostBalls = 12

    private var balls: [FlowerSnowball] = []
    private var held: FlowerSnowball?
    /// Rolling along the ground, which makes the ball grow.
    private var isRolling = false
    private var target = CGPoint.zero
    /// When the last scroll arrived, while scrolling rolls a ball.
    private var lastScroll: Date?
    private var scrolled: CGFloat = 0
    /// How long a pause ends the rolling. Trackpads say so themselves.
    private var patience: TimeInterval = 0.4
    private let scenery = SKNode()
    private let isStill = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    private lazy var ballTexture = FlowerSnowArt.ball()

    override init(size: CGSize) {
        super.init(size: size)
        scaleMode = .resizeFill
        backgroundColor = .clear
        addChild(scenery)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used from a file") }

    override func didMove(to view: SKView) { build() }

    override func didChangeSize(_ oldSize: CGSize) {
        guard view != nil, oldSize != size else { return }
        build()
    }

    // MARK: - Scenery

    private func build() {
        scenery.removeAllChildren()
        physicsBody = SKPhysicsBody(edgeLoopFrom: CGRect(
            x: 0, y: Self.floor, width: size.width, height: max(size.height - Self.floor, 1)
        ))
        physicsBody?.friction = 0.95
        for ball in balls {
            ball.position.x = min(max(ball.position.x, ball.radius), max(size.width - ball.radius, ball.radius))
            ball.position.y = min(ball.position.y, max(size.height - ball.radius, Self.floor + ball.radius))
        }
        // Behind the balls, then a low drift in front that they sink into.
        addDrift(height: 20, wave: 3.2, shift: 0, shade: FlowerSnowArt.farSnow, depth: 1)
        addDrift(height: 14, wave: 2.4, shift: 2, shade: FlowerSnowArt.nearSnow, depth: 5)
        if !isStill { addFlakes() }
    }

    private func addDrift(height: CGFloat, wave: CGFloat, shift: CGFloat, shade: NSColor, depth: CGFloat) {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -4, y: -4))
        var x: CGFloat = -4
        while x <= size.width + 8 {
            let long: CGFloat = sin(x / 38 + shift) * wave
            let short: CGFloat = sin(x / 17 + shift) * wave * 0.35
            path.addLine(to: CGPoint(x: x, y: height + long + short))
            x += 6
        }
        path.addLine(to: CGPoint(x: size.width + 8, y: -4))
        path.closeSubpath()
        let drift = SKShapeNode(path: path)
        drift.fillColor = shade
        drift.strokeColor = FlowerSnowArt.edge
        drift.lineWidth = 1
        drift.zPosition = depth
        scenery.addChild(drift)
    }

    private func addFlakes() {
        let snow = SKEmitterNode()
        snow.particleTexture = FlowerSnowArt.flake()
        snow.particleSize = CGSize(width: 7, height: 7)
        snow.position = CGPoint(x: size.width / 2, y: size.height + 6)
        snow.particlePositionRange = CGVector(dx: size.width + 60, dy: 0)
        snow.emissionAngle = -.pi / 2
        snow.emissionAngleRange = 0.35
        snow.particleSpeed = 42
        snow.particleSpeedRange = 20
        snow.particleLifetime = size.height / 32
        snow.particleBirthRate = size.width / 170
        snow.particleScaleRange = 0.7
        snow.particleAlpha = 0.85
        snow.particleAlphaRange = 0.3
        snow.advanceSimulationTime(Double(size.height / 32))
        scenery.addChild(snow)
    }

    // MARK: - Pointer

    func isSnow(at point: CGPoint) -> Bool {
        guard CGRect(origin: .zero, size: size).contains(point) else { return false }
        return point.y <= FlowerSnow.groundHeight || ball(at: point) != nil
    }

    private func ball(at point: CGPoint) -> FlowerSnowball? {
        balls.last { hypot($0.position.x - point.x, $0.position.y - point.y) <= $0.radius }
    }

    func press(at point: CGPoint, clicks: Int) {
        letGo()
        if let ball = ball(at: point) {
            if clicks > 1 { melt(ball) } else { hold(ball, rolling: false, at: point) }
        } else if point.y <= FlowerSnow.groundHeight {
            hold(makeBall(at: point.x), rolling: true, at: point)
        }
    }

    func drag(to point: CGPoint, by distance: CGFloat) {
        guard let held else { return }
        // Lifting the ball off the ground ends the rolling.
        if isRolling, point.y > Self.floor + held.radius * 2 + 14 { isRolling = false }
        if isRolling {
            roll(held, by: distance)
            target.x = point.x
        } else {
            target = point
        }
    }

    /// Two fingers on the trackpad, or a mouse wheel, over the snow.
    func scroll(_ event: NSEvent, at point: CGPoint) {
        if event.phase.contains(.ended) || event.phase.contains(.cancelled) {
            if lastScroll != nil { letGo() }
            scrolled = 0
            return
        }
        // What glides on after the fingers have left does not count.
        guard event.momentumPhase.isEmpty, held == nil || lastScroll != nil else { return }
        let scale: CGFloat = event.hasPreciseScrollingDeltas ? 1 : 12
        let across = event.scrollingDeltaX * scale
        let along = event.scrollingDeltaY * scale
        let distance = abs(across) > abs(along) ? across : along
        guard distance != 0 else { return }

        if held == nil {
            // A touch is not a scroll yet.
            scrolled += abs(distance)
            guard scrolled > 3 else { return }
            let found: FlowerSnowball? = ball(at: point).flatMap { $0.base == nil && above($0) == nil ? $0 : nil }
            hold(found ?? makeBall(at: point.x), rolling: true, at: point)
        }
        lastScroll = Date()
        patience = event.phase.isEmpty ? 0.4 : 3
        guard let held else { return }
        roll(held, by: distance)
        target.x = min(max(target.x + distance, held.radius), size.width - held.radius)
    }

    /// Rolling picks up snow.
    private func roll(_ ball: FlowerSnowball, by distance: CGFloat) {
        let grown = min(ball.radius + abs(distance) * 0.06, Self.largest)
        if grown > ball.radius { ball.resize(to: grown) }
        target.y = Self.floor + ball.radius
    }

    // MARK: - Snowballs

    private func makeBall(at x: CGFloat) -> FlowerSnowball {
        if balls.count >= Self.mostBalls, let oldest = balls.first(where: { $0.base == nil && above($0) == nil }) ?? balls.first {
            melt(oldest)
        }
        let ball = FlowerSnowball(texture: ballTexture)
        ball.resize(to: Self.smallest)
        ball.position = CGPoint(x: min(max(x, Self.smallest), size.width - Self.smallest), y: Self.floor + Self.smallest)
        ball.zPosition = 2
        addChild(ball)
        balls.append(ball)
        return ball
    }

    private func hold(_ ball: FlowerSnowball, rolling: Bool, at point: CGPoint) {
        if ball.base != nil {
            // Lifted off its stack, together with whatever stands on it.
            ball.base = nil
            free(ball)
            dress()
        }
        ball.physicsBody?.affectedByGravity = false
        held = ball
        isRolling = rolling
        target = rolling ? ball.position : point
        FlowerHaptics.tap()
    }

    func letGo() {
        lastScroll = nil
        scrolled = 0
        isRolling = false
        guard let ball = held else { return }
        held = nil
        ball.physicsBody?.affectedByGravity = true
        // Close enough above another ball counts as putting it there.
        land(ball, reach: 26)
    }

    override func update(_ currentTime: TimeInterval) {
        // A mouse wheel does not say when it stops.
        if let lastScroll, Date().timeIntervalSince(lastScroll) > patience { letGo() }
        if let held {
            // Pulled toward the pointer rather than set there, so it bumps into the others.
            let pull: CGFloat = 14
            let x = min(max(target.x, held.radius), size.width - held.radius)
            let y = min(max(target.y, Self.floor + held.radius), size.height - held.radius)
            let speed = CGVector(dx: (x - held.position.x) * pull, dy: (y - held.position.y) * pull)
            held.physicsBody?.velocity = speed
            let spins = isRolling && above(held) == nil
            held.physicsBody?.angularVelocity = spins ? -speed.dx / max(held.radius, 1) : 0
        }
        // One that falls onto another sticks, too.
        for ball in balls where ball !== held && ball.base == nil { land(ball, reach: 2) }
    }

    /// Whatever stands on a ball moves along with it.
    override func didSimulatePhysics() {
        for ball in balls where ball.base == nil {
            var lower = ball
            var steps = 0
            while let upper = above(lower), steps < balls.count {
                upper.position = CGPoint(x: lower.position.x, y: lower.position.y + (lower.radius + upper.radius) * 0.86)
                lower = upper
                steps += 1
            }
        }
    }

    private func above(_ ball: FlowerSnowball) -> FlowerSnowball? { balls.first { $0.base === ball } }

    /// Gives a ball its own movement back.
    private func free(_ ball: FlowerSnowball) {
        ball.physicsBody?.isDynamic = true
        ball.physicsBody?.categoryBitMask = .max
        ball.physicsBody?.collisionBitMask = .max
    }

    private func land(_ ball: FlowerSnowball, reach: CGFloat) {
        let below = balls.filter { other in
            // Only the top of a stack has room, and never one that this ball carries.
            guard other !== ball, other !== held, above(other) == nil, root(of: other) !== ball else { return false }
            let across = abs(other.position.x - ball.position.x)
            let up = ball.position.y - other.position.y
            let gap = hypot(across, up) - other.radius - ball.radius
            return up > (other.radius + ball.radius) * 0.45 && across < (other.radius + ball.radius) * 0.65 && gap < reach
        }
        guard let base = below.max(by: { $0.position.y < $1.position.y }) else { return }
        let foot = root(of: base)
        ball.base = base
        ball.zRotation = 0
        // It follows the ball under it from here on, instead of falling by itself.
        ball.physicsBody?.isDynamic = false
        ball.physicsBody?.categoryBitMask = 0
        ball.physicsBody?.collisionBitMask = 0
        foot.zRotation = 0
        foot.physicsBody?.allowsRotation = false
        foot.physicsBody?.velocity = .zero
        dress()
        FlowerHaptics.step()
    }

    private func root(of ball: FlowerSnowball) -> FlowerSnowball {
        var foot = ball
        var steps = 0
        while let next = foot.base, steps < balls.count {
            foot = next
            steps += 1
        }
        return foot
    }

    private func melt(_ ball: FlowerSnowball) {
        if held === ball { held = nil }
        if let upper = above(ball) {
            upper.base = nil
            free(upper)
        }
        ball.base = nil
        balls.removeAll { $0 === ball }
        ball.physicsBody = nil
        dress()
        ball.run(.sequence([.group([.fadeOut(withDuration: 0.35), .scale(to: 0.4, duration: 0.35)]), .removeFromParent()]))
    }

    // MARK: - Snowmen

    /// Two or more balls on top of each other are a snowman: the top one gets
    /// the face and hat, the one under it the arms, scarf and buttons.
    private func dress() {
        for ball in balls {
            ball.removeAllChildren()
            // Upper balls are drawn over the ones they stand on.
            var level: CGFloat = 0
            var next = ball.base
            while let lower = next, level < 12 {
                level += 1
                next = lower.base
            }
            ball.zPosition = 2 + level * 0.2
            if ball.base == nil, above(ball) == nil { ball.physicsBody?.allowsRotation = true }
        }
        for head in balls where above(head) == nil {
            guard let body = head.base else { continue }
            add(FlowerSnowArt.face(head.radius), to: head)
            add(FlowerSnowArt.body(body.radius), to: body)
            var lower = body.base
            while let ball = lower {
                add(FlowerSnowArt.buttons(ball.radius), to: ball)
                lower = ball.base
            }
        }
    }

    private func add(_ parts: [SKShapeNode], to ball: FlowerSnowball) {
        for (index, part) in parts.enumerated() {
            part.zPosition = 0.01 * CGFloat(index + 1)
            ball.addChild(part)
        }
    }
}

/// Small pictures drawn once in code.
private enum FlowerSnowArt {
    // Blue enough to be seen on the white inside of the panel.
    static let farSnow = NSColor(calibratedRed: 0.80, green: 0.89, blue: 0.96, alpha: 1)
    static let nearSnow = NSColor(calibratedRed: 0.91, green: 0.96, blue: 0.99, alpha: 1)
    static let edge = NSColor(calibratedRed: 0.62, green: 0.76, blue: 0.88, alpha: 1)
    private static let coal = NSColor(calibratedRed: 0.13, green: 0.14, blue: 0.18, alpha: 1)
    private static let scarf = NSColor(calibratedRed: 0.86, green: 0.18, blue: 0.22, alpha: 1)

    // MARK: Snowman parts, for a ball of the given radius

    static func face(_ r: CGFloat) -> [SKShapeNode] {
        let eyes = [-1, 1].map { dot(x: CGFloat($0) * r * 0.32, y: r * 0.18, radius: r * 0.1) }
        let nose = CGMutablePath()
        nose.move(to: CGPoint(x: 0, y: r * 0.09))
        nose.addLine(to: CGPoint(x: r * 0.62, y: -r * 0.06))
        nose.addLine(to: CGPoint(x: 0, y: -r * 0.13))
        nose.closeSubpath()
        let smile = [-2, -1, 0, 1, 2].map { step -> SKShapeNode in
            let across = CGFloat(step) * r * 0.17
            let bend: CGFloat = across * across / r * 0.9
            return dot(x: across, y: bend - r * 0.44, radius: r * 0.05)
        }
        let brim = SKShapeNode(rect: CGRect(x: -r * 0.8, y: r * 0.72, width: r * 1.6, height: r * 0.16), cornerRadius: r * 0.07)
        let top = SKShapeNode(rect: CGRect(x: -r * 0.5, y: r * 0.84, width: r, height: r * 0.72), cornerRadius: r * 0.06)
        let band = SKShapeNode(rect: CGRect(x: -r * 0.5, y: r * 0.88, width: r, height: r * 0.17))
        return eyes + smile + [
            fill(SKShapeNode(path: nose), NSColor(calibratedRed: 0.95, green: 0.50, blue: 0.13, alpha: 1)),
            fill(top, coal), fill(band, scarf), fill(brim, coal)
        ]
    }

    static func body(_ r: CGFloat) -> [SKShapeNode] {
        let arms = [-1, 1].map { side -> SKShapeNode in
            let s = CGFloat(side)
            let path = CGMutablePath()
            path.move(to: CGPoint(x: s * r * 0.86, y: r * 0.22))
            path.addLine(to: CGPoint(x: s * r * 1.6, y: r * 0.72))
            path.move(to: CGPoint(x: s * r * 1.36, y: r * 0.56))
            path.addLine(to: CGPoint(x: s * r * 1.66, y: r * 0.46))
            let arm = SKShapeNode(path: path)
            arm.strokeColor = NSColor(calibratedRed: 0.43, green: 0.29, blue: 0.18, alpha: 1)
            arm.lineWidth = max(r * 0.08, 1.2)
            arm.lineCap = .round
            return arm
        }
        let wrap = SKShapeNode(rect: CGRect(x: -r * 0.6, y: r * 0.66, width: r * 1.2, height: r * 0.2), cornerRadius: r * 0.1)
        let tail = SKShapeNode(rect: CGRect(x: r * 0.2, y: r * 0.24, width: r * 0.22, height: r * 0.5), cornerRadius: r * 0.05)
        return arms + buttons(r) + [fill(tail, scarf), fill(wrap, scarf)]
    }

    static func buttons(_ r: CGFloat) -> [SKShapeNode] {
        [0.22, -0.1, -0.42].map { dot(x: 0, y: r * $0, radius: r * 0.08) }
    }

    private static func dot(x: CGFloat, y: CGFloat, radius: CGFloat) -> SKShapeNode {
        let node = SKShapeNode(circleOfRadius: radius)
        node.position = CGPoint(x: x, y: y)
        return fill(node, coal)
    }

    private static func fill(_ node: SKShapeNode, _ color: NSColor) -> SKShapeNode {
        node.fillColor = color
        node.strokeColor = .clear
        return node
    }

    // MARK: Textures

    static func flake() -> SKTexture {
        texture(20) { context, size in
            glow(context, size, [(0, color(0.80, 0.90, 0.98, 1)), (0.45, color(0.72, 0.85, 0.96, 0.95)), (1, blue(0))])
        }
    }

    static func ball() -> SKTexture {
        texture(160) { context, size in
            let circle = CGRect(x: 2, y: 2, width: size - 4, height: size - 4)
            context.saveGState()
            context.addEllipse(in: circle)
            context.clip()
            let light = CGPoint(x: size * 0.38, y: size * 0.64)
            if let shade = gradient([(0, white(1)), (0.5, color(0.94, 0.97, 1, 1)), (1, color(0.68, 0.81, 0.92, 1))]) {
                context.drawRadialGradient(shade, startCenter: light, startRadius: 0,
                                           endCenter: light, endRadius: size * 0.72, options: [.drawsAfterEndLocation])
            }
            context.restoreGState()
            context.setStrokeColor(color(0.58, 0.73, 0.86, 1))
            context.setLineWidth(3)
            context.strokeEllipse(in: circle.insetBy(dx: 1.5, dy: 1.5))
        }
    }

    private static func texture(_ side: Int, draw: (CGContext, CGFloat) -> Void) -> SKTexture {
        guard let context = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return SKTexture() }
        draw(context, CGFloat(side))
        return context.makeImage().map { SKTexture(cgImage: $0) } ?? SKTexture()
    }

    private static func glow(_ context: CGContext, _ size: CGFloat, _ stops: [(CGFloat, CGColor)]) {
        guard let fade = gradient(stops) else { return }
        let middle = CGPoint(x: size / 2, y: size / 2)
        context.drawRadialGradient(fade, startCenter: middle, startRadius: 0,
                                   endCenter: middle, endRadius: size / 2, options: [])
    }

    private static func gradient(_ stops: [(CGFloat, CGColor)]) -> CGGradient? {
        CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: stops.map(\.1) as CFArray,
                   locations: stops.map(\.0))
    }

    private static func color(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat) -> CGColor {
        CGColor(red: red, green: green, blue: blue, alpha: alpha)
    }

    private static func white(_ alpha: CGFloat) -> CGColor { color(1, 1, 1, alpha) }
    private static func blue(_ alpha: CGFloat) -> CGColor { color(0.62, 0.77, 0.92, alpha) }
}

/// Little lights along the top edge of Boulder, twinkling in turns.
struct FlowerGarland: View {
    private static let colors: [Color] = [
        Color(red: 1.0, green: 0.38, blue: 0.36), Color(red: 1.0, green: 0.82, blue: 0.30),
        Color(red: 0.45, green: 0.93, blue: 0.55), Color(red: 0.52, green: 0.78, blue: 1.0)
    ]
    @Environment(\.accessibilityReduceMotion) private var isStill

    var body: some View {
        TimelineView(.periodic(from: .now, by: isStill ? 3600 : 0.7)) { timeline in
            let beat = isStill ? 0 : Int(timeline.date.timeIntervalSinceReferenceDate / 0.7)
            Canvas { context, size in draw(in: context, size: size, beat: beat) }
        }
        .frame(height: 24)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func draw(in context: GraphicsContext, size: CGSize, beat: Int) {
        let count = max(Int((size.width - 24) / 84), 1)
        let width = (size.width - 24) / CGFloat(count)
        for index in 0..<count {
            let start = 12 + CGFloat(index) * width
            var wire = Path()
            wire.move(to: CGPoint(x: start, y: 2))
            wire.addQuadCurve(to: CGPoint(x: start + width, y: 2), control: CGPoint(x: start + width / 2, y: 18))
            context.stroke(wire, with: .color(.white.opacity(0.45)), lineWidth: 1)
            for light in 0..<3 {
                let part = (CGFloat(light) + 0.5) / 3
                let sag: CGFloat = 2 * part * (1 - part) * 16
                let center = CGPoint(x: start + width * part, y: 6 + sag)
                let number = index * 3 + light
                let color = Self.colors[number % Self.colors.count]
                let isBright = isStill || (number + beat) % 3 != 0
                if isBright {
                    let halo = CGRect(x: center.x - 7, y: center.y - 7, width: 14, height: 14)
                    context.fill(Path(ellipseIn: halo), with: .radialGradient(
                        Gradient(colors: [color.opacity(0.65), color.opacity(0)]),
                        center: center, startRadius: 0, endRadius: 7
                    ))
                }
                let bulb = CGRect(x: center.x - 2.75, y: center.y - 3.75, width: 5.5, height: 7.5)
                context.fill(Path(ellipseIn: bulb), with: .color(color.opacity(isBright ? 1 : 0.45)))
            }
        }
    }
}
