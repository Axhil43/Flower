// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AppKit
import SpriteKit
import SwiftUI

/// Falling snow, snow on the ground that rolls into snowballs, and a string of
/// lights along the top. Clicks pass through everywhere except on a snowball
/// and on the thin strip of snow at the very bottom.
final class FlowerSnow {
    static let shared = FlowerSnow()

    private var window: NSPanel?
    private var isHidden = false

    private init() {
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            guard let self, let window = self.window, let area = Self.area, window.frame != area else { return }
            self.sync()
        }
    }

    /// Without the menu bar and the Dock, so the snow lies on top of the Dock.
    private static var area: NSRect? { NSScreen.screens.first?.visibleFrame }

    func sync() {
        window?.orderOut(nil)
        window?.close()
        window = nil
        let settings = FlowbarSettings.shared
        guard settings.snowEnabled || settings.lightsEnabled, let area = Self.area else { return }

        let panel = OverlayPanel(contentRect: area, styleMask: [.borderless, .nonactivatingPanel],
                                 backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        // Over ordinary windows, under the menu bar and Flower's own panels.
        panel.level = .floating
        panel.sharingType = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]

        let view = FlowerSnowView(frame: NSRect(origin: .zero, size: area.size))
        view.allowsTransparency = true
        view.preferredFramesPerSecond = settings.snowEnabled ? 30 : 10
        let scene = FlowerSnowScene(size: area.size)
        scene.hasSnow = settings.snowEnabled
        scene.hasLights = settings.lightsEnabled
        view.presentScene(scene)
        panel.contentView = view
        panel.setFrame(area, display: true)
        window = panel
        if !isHidden { panel.orderFrontRegardless() }
    }

    func setHidden(_ hidden: Bool) {
        guard hidden != isHidden else { return }
        isHidden = hidden
        if hidden { window?.orderOut(nil) } else { window?.orderFrontRegardless() }
    }
}

private final class FlowerSnowView: SKView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private final class FlowerSnowball: SKSpriteNode {
    /// The ball this one was put on.
    weak var base: FlowerSnowball?

    private(set) var radius: CGFloat = 0

    /// How many balls are stacked here, up to and including this one.
    var height: Int {
        var count = 1
        var next = base
        while let ball = next, count < 20 {
            count += 1
            next = ball.base
        }
        return count
    }

    func resize(to radius: CGFloat) {
        self.radius = radius
        size = CGSize(width: radius * 2, height: radius * 2)
        let old = physicsBody
        let body = SKPhysicsBody(circleOfRadius: radius)
        body.restitution = 0.05
        body.friction = 0.95
        body.linearDamping = 0.4
        body.angularDamping = 3
        body.velocity = old?.velocity ?? .zero
        body.affectedByGravity = old?.affectedByGravity ?? true
        body.allowsRotation = old?.allowsRotation ?? true
        physicsBody = body
    }
}

private final class FlowerSnowScene: SKScene {
    var hasSnow = true
    var hasLights = true

    /// The strip at the bottom that can be grabbed. Kept thin, because clicks
    /// there do not reach the window underneath.
    private static let groundHeight: CGFloat = 14
    private static let smallest: CGFloat = 10
    private static let largest: CGFloat = 52
    private static let mostBalls = 30

    private var balls: [FlowerSnowball] = []
    private var held: FlowerSnowball?
    private var isRolling = false
    private var target = CGPoint.zero
    private let isStill = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

    private lazy var ballTexture = FlowerSnowArt.ball()

    override init(size: CGSize) {
        super.init(size: size)
        scaleMode = .resizeFill
        backgroundColor = .clear
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used from a file") }

    override func didMove(to view: SKView) {
        physicsWorld.gravity = CGVector(dx: 0, dy: -9.8)
        // Walls and a floor. The top is far up, so a ball can be thrown.
        physicsBody = SKPhysicsBody(edgeLoopFrom: CGRect(
            x: 0, y: Self.groundHeight * 0.6, width: size.width, height: size.height * 2
        ))
        physicsBody?.friction = 0.95
        if hasSnow {
            addGround()
            if !isStill { addFlakes() }
        }
        if hasLights { addLights() }
    }

    // MARK: - Scenery

    private func addGround() {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: -4))
        var x: CGFloat = 0
        while x <= size.width + 12 {
            let wave = sin(x / 90) * 3 + sin(x / 37 + 1) * 1.6
            path.addLine(to: CGPoint(x: x, y: Self.groundHeight - 2 + wave))
            x += 12
        }
        path.addLine(to: CGPoint(x: size.width + 12, y: -4))
        path.closeSubpath()
        let ground = SKShapeNode(path: path)
        ground.fillColor = NSColor(calibratedRed: 0.97, green: 0.99, blue: 1, alpha: 1)
        ground.strokeColor = NSColor(calibratedRed: 0.72, green: 0.83, blue: 0.93, alpha: 1)
        ground.lineWidth = 1
        // In front of the balls, so they sink in a little.
        ground.zPosition = 3
        addChild(ground)
    }

    private func addFlakes() {
        let snow = SKEmitterNode()
        snow.particleTexture = FlowerSnowArt.flake()
        snow.particleSize = CGSize(width: 7, height: 7)
        snow.position = CGPoint(x: size.width / 2, y: size.height + 10)
        snow.particlePositionRange = CGVector(dx: size.width + 200, dy: 0)
        snow.emissionAngle = -.pi / 2
        snow.emissionAngleRange = 0.35
        snow.particleSpeed = 62
        snow.particleSpeedRange = 34
        snow.particleLifetime = size.height / 45
        snow.particleBirthRate = size.width / 260
        snow.particleScaleRange = 0.7
        snow.particleAlpha = 0.9
        snow.particleAlphaRange = 0.3
        snow.zPosition = 1
        // Starts with snow already in the air.
        snow.advanceSimulationTime(Double(size.height / 45))
        addChild(snow)
    }

    private func addLights() {
        let textures = FlowerSnowArt.lightColors.map { FlowerSnowArt.bulb($0) }
        let span: CGFloat = 190
        let wire = CGMutablePath()
        wire.move(to: CGPoint(x: 0, y: size.height - 3))
        var start: CGFloat = 0
        var index = 0
        while start < size.width {
            wire.addQuadCurve(to: CGPoint(x: start + span, y: size.height - 3),
                              control: CGPoint(x: start + span / 2, y: size.height - 27))
            for part in [0.125, 0.375, 0.625, 0.875] as [CGFloat] {
                // Where the curve is at this part of the way.
                let sag = 2 * part * (1 - part) * 24
                let bulb = SKSpriteNode(texture: textures[index % textures.count], size: CGSize(width: 26, height: 26))
                bulb.position = CGPoint(x: start + span * part, y: size.height - 9 - sag)
                bulb.zPosition = 2
                addChild(bulb)
                if !isStill {
                    let time = Double.random(in: 0.7...1.6)
                    bulb.run(.repeatForever(.sequence([
                        .wait(forDuration: Double.random(in: 0...1)),
                        .fadeAlpha(to: 0.35, duration: time),
                        .fadeAlpha(to: 1, duration: time)
                    ])))
                }
                index += 1
            }
            start += span
        }
        let line = SKShapeNode(path: wire)
        line.strokeColor = NSColor(calibratedRed: 0.10, green: 0.32, blue: 0.22, alpha: 1)
        line.lineWidth = 1.5
        line.zPosition = 1.5
        addChild(line)
    }

    // MARK: - Snowballs

    private func ball(at point: CGPoint) -> FlowerSnowball? {
        balls.last { hypot($0.position.x - point.x, $0.position.y - point.y) <= $0.radius }
    }

    override func update(_ currentTime: TimeInterval) {
        guard hasSnow, let window = view?.window else { return }
        if let held {
            // Pulled toward the pointer rather than placed there, so it still
            // bumps into the others.
            let pull: CGFloat = 14
            let speed = CGVector(dx: (target.x - held.position.x) * pull, dy: (target.y - held.position.y) * pull)
            held.physicsBody?.velocity = speed
            held.physicsBody?.angularVelocity = isRolling ? -speed.dx / max(held.radius, 1) : 0
            return
        }
        // A drag that began in another window is left alone.
        guard NSEvent.pressedMouseButtons == 0 else { return }
        let mouse = NSEvent.mouseLocation
        let point = CGPoint(x: mouse.x - window.frame.minX, y: mouse.y - window.frame.minY)
        let onSnow = point.y >= 0 && point.y <= Self.groundHeight && point.x >= 0 && point.x <= size.width
        let wantsClicks = onSnow || ball(at: point) != nil
        if window.ignoresMouseEvents == wantsClicks { window.ignoresMouseEvents = !wantsClicks }
    }

    override func mouseDown(with event: NSEvent) {
        guard hasSnow else { return }
        let point = event.location(in: self)
        target = point
        if let ball = ball(at: point) {
            if event.clickCount > 1 { melt(ball) } else { pickUp(ball) }
            return
        }
        guard point.y <= Self.groundHeight + 4 else { return }
        if balls.count >= Self.mostBalls, let oldest = balls.first { melt(oldest) }
        let ball = FlowerSnowball(texture: ballTexture)
        ball.resize(to: Self.smallest)
        ball.position = CGPoint(x: point.x, y: Self.groundHeight * 0.6 + Self.smallest)
        ball.zPosition = 2
        addChild(ball)
        balls.append(ball)
        isRolling = true
        ball.physicsBody?.affectedByGravity = false
        held = ball
        target.y = ball.position.y
        FlowerHaptics.tap()
    }

    override func mouseDragged(with event: NSEvent) {
        guard let held else { return }
        let point = event.location(in: self)
        if isRolling {
            // Rolling along the ground picks up snow; lifting it ends that.
            if point.y > Self.groundHeight + held.radius * 2 + 16 {
                isRolling = false
            } else {
                let grown = min(held.radius + abs(event.deltaX) * 0.055, Self.largest)
                if grown - held.radius > 0.05 { held.resize(to: grown) }
                target = CGPoint(x: point.x, y: Self.groundHeight * 0.6 + held.radius)
                return
            }
        }
        target = point
    }

    override func mouseUp(with event: NSEvent) {
        guard let ball = held else { return }
        held = nil
        isRolling = false
        ball.physicsBody?.affectedByGravity = true
        ball.physicsBody?.angularVelocity = 0
        stack(ball)
    }

    private func pickUp(_ ball: FlowerSnowball) {
        release(ball)
        ball.physicsBody?.affectedByGravity = false
        held = ball
        FlowerHaptics.tap()
    }

    /// Takes a ball out of its stack.
    private func release(_ ball: FlowerSnowball) {
        for joint in ball.physicsBody?.joints ?? [] { physicsWorld.remove(joint) }
        ball.physicsBody?.allowsRotation = true
        ball.removeAllChildren()
        ball.base = nil
        for other in balls where other.base === ball {
            other.base = nil
            other.removeAllChildren()
        }
    }

    /// A ball let go just above another one sticks to it. Round things would
    /// otherwise always roll off.
    private func stack(_ ball: FlowerSnowball) {
        let below = balls.filter { other in
            guard other !== ball, other.base !== ball, other.position.y < ball.position.y,
                  !balls.contains(where: { $0 !== ball && $0.base === other }) else { return false }
            let gap = hypot(other.position.x - ball.position.x, other.position.y - ball.position.y)
                - other.radius - ball.radius
            return abs(other.position.x - ball.position.x) < other.radius * 0.8 && gap < 30
        }
        guard let base = below.max(by: { $0.position.y < $1.position.y }),
              let upper = ball.physicsBody, let lower = base.physicsBody else { return }
        ball.position = CGPoint(x: base.position.x, y: base.position.y + (base.radius + ball.radius) * 0.9)
        ball.zRotation = 0
        upper.velocity = .zero
        lower.velocity = .zero
        // Upright and unable to turn, so the stack does not topple.
        upper.allowsRotation = false
        lower.allowsRotation = false
        let touch = CGPoint(x: base.position.x, y: base.position.y + base.radius * 0.95)
        physicsWorld.add(SKPhysicsJointFixed.joint(withBodyA: lower, bodyB: upper, anchor: touch))
        ball.base = base
        FlowerHaptics.step()
        if ball.height == 3 { addFace(to: ball) }
    }

    /// The third ball makes it a snowman.
    private func addFace(to ball: FlowerSnowball) {
        let unit = ball.radius
        for side in [-1, 1] as [CGFloat] {
            let eye = SKShapeNode(circleOfRadius: unit * 0.09)
            eye.fillColor = .black
            eye.strokeColor = .clear
            eye.position = CGPoint(x: side * unit * 0.3, y: unit * 0.25)
            eye.zPosition = 0.1
            ball.addChild(eye)
        }
        let nose = CGMutablePath()
        nose.move(to: CGPoint(x: 0, y: unit * 0.1))
        nose.addLine(to: CGPoint(x: unit * 0.55, y: -unit * 0.03))
        nose.addLine(to: CGPoint(x: 0, y: -unit * 0.1))
        nose.closeSubpath()
        let carrot = SKShapeNode(path: nose)
        carrot.fillColor = NSColor(calibratedRed: 0.95, green: 0.50, blue: 0.13, alpha: 1)
        carrot.strokeColor = .clear
        carrot.zPosition = 0.2
        ball.addChild(carrot)
    }

    private func melt(_ ball: FlowerSnowball) {
        release(ball)
        balls.removeAll { $0 === ball }
        ball.physicsBody = nil
        ball.run(.sequence([.group([.fadeOut(withDuration: 0.35), .scale(to: 0.4, duration: 0.35)]), .removeFromParent()]))
    }
}

/// Small pictures drawn once in code.
private enum FlowerSnowArt {
    static let lightColors: [NSColor] = [
        NSColor(calibratedRed: 0.93, green: 0.20, blue: 0.22, alpha: 1),
        NSColor(calibratedRed: 1.00, green: 0.76, blue: 0.20, alpha: 1),
        NSColor(calibratedRed: 0.16, green: 0.72, blue: 0.38, alpha: 1),
        NSColor(calibratedRed: 0.22, green: 0.52, blue: 0.98, alpha: 1),
        NSColor(calibratedRed: 0.93, green: 0.36, blue: 0.72, alpha: 1)
    ]

    /// White, with a faint blue rim so it also shows on white windows.
    static func flake() -> SKTexture {
        texture(20) { context, size in
            glow(context, size, [(0, white(1)), (0.5, white(0.95)), (0.72, blue(0.55)), (1, blue(0))])
        }
    }

    static func ball() -> SKTexture {
        texture(160) { context, size in
            let circle = CGRect(x: 2, y: 2, width: size - 4, height: size - 4)
            context.addEllipse(in: circle)
            context.clip()
            let light = CGPoint(x: size * 0.38, y: size * 0.64)
            if let shade = gradient([(0, white(1)), (0.6, color(0.93, 0.97, 1, 1)), (1, color(0.70, 0.81, 0.92, 1))]) {
                context.drawRadialGradient(shade, startCenter: light, startRadius: 0,
                                           endCenter: light, endRadius: size * 0.72, options: [.drawsAfterEndLocation])
            }
        }
    }

    static func bulb(_ tint: NSColor) -> SKTexture {
        texture(78) { context, size in
            let color = tint.cgColor
            let halo = color.copy(alpha: 0.5) ?? color
            let none = color.copy(alpha: 0) ?? color
            glow(context, size, [(0, halo), (1, none)])
            context.setFillColor(self.color(0.10, 0.32, 0.22, 1))
            context.fill(CGRect(x: size * 0.43, y: size * 0.66, width: size * 0.14, height: size * 0.12))
            context.setFillColor(color)
            context.fillEllipse(in: CGRect(x: size * 0.36, y: size * 0.28, width: size * 0.28, height: size * 0.42))
            context.setFillColor(white(0.6))
            context.fillEllipse(in: CGRect(x: size * 0.42, y: size * 0.48, width: size * 0.08, height: size * 0.13))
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

/// Little lights along the top edge of the side panel.
struct FlowerGarland: View {
    private static let colors: [Color] = [
        Color(red: 0.98, green: 0.36, blue: 0.36), Color(red: 1.0, green: 0.80, blue: 0.30),
        Color(red: 0.45, green: 0.90, blue: 0.55), Color(red: 0.50, green: 0.75, blue: 1.0)
    ]

    var body: some View {
        Canvas { context, size in
            let span: CGFloat = 84
            let count = max(Int((size.width - 24) / span), 1)
            let width = (size.width - 24) / CGFloat(count)
            for index in 0..<count {
                let start = 12 + CGFloat(index) * width
                var wire = Path()
                wire.move(to: CGPoint(x: start, y: 2))
                wire.addQuadCurve(to: CGPoint(x: start + width, y: 2), control: CGPoint(x: start + width / 2, y: 18))
                context.stroke(wire, with: .color(.white.opacity(0.45)), lineWidth: 1)
                for light in 0..<3 {
                    let part = (CGFloat(light) + 0.5) / 3
                    let sag = 2 * part * (1 - part) * 16
                    let bulb = CGRect(x: start + width * part - 2.5, y: 2 + sag, width: 5, height: 7)
                    context.fill(Path(ellipseIn: bulb),
                                 with: .color(Self.colors[(index * 3 + light) % Self.colors.count]))
                }
            }
        }
        .frame(height: 20)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
