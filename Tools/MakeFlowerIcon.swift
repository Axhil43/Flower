// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit

let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let iconset = output.appendingPathComponent("AppIcon.iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

func render(_ pixels: Int, height: Int? = nil, markOnly: Bool = false, monochrome: Bool = false) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: height ?? pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let graphics = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = graphics
    let ctx = graphics.cgContext
    let s = CGFloat(pixels)
    ctx.translateBy(x: 0, y: CGFloat((height ?? pixels) - pixels) / 2)
    ctx.scaleBy(x: s, y: s)
    if !markOnly && !monochrome {
        let shape = CGPath(roundedRect: CGRect(x: 0.08, y: 0.08, width: 0.84, height: 0.84),
                           cornerWidth: 0.22, cornerHeight: 0.22, transform: nil)
        ctx.saveGState()
        ctx.addPath(shape)
        ctx.clip()
        let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [NSColor(calibratedRed: 0.24, green: 0.12, blue: 0.58, alpha: 1).cgColor,
                     NSColor(calibratedRed: 0.23, green: 0.56, blue: 0.98, alpha: 1).cgColor] as CFArray,
            locations: [0, 1])!
        ctx.drawLinearGradient(gradient, start: .init(x: 0, y: 1), end: .init(x: 1, y: 0), options: [])
        ctx.restoreGState()
    }
    ctx.translateBy(x: 0.5, y: 0.5)
    let scale: CGFloat = markOnly || monochrome ? 1 : 0.9
    ctx.scaleBy(x: scale, y: scale)
    ctx.setFillColor((monochrome ? NSColor.black : NSColor(calibratedRed: 0.83, green: 0.89, blue: 1, alpha: 1)).cgColor)
    for _ in 0..<6 {
        ctx.fillEllipse(in: CGRect(x: -0.074, y: 0.045, width: 0.148, height: 0.28))
        ctx.rotate(by: .pi / 3)
    }
    ctx.setFillColor((monochrome ? NSColor.black : NSColor.white).cgColor)
    ctx.fillEllipse(in: CGRect(x: -0.052, y: -0.052, width: 0.104, height: 0.104))
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}
let sizes = [("icon_16x16",16),("icon_16x16@2x",32),("icon_32x32",32),("icon_32x32@2x",64),
             ("icon_128x128",128),("icon_128x128@2x",256),("icon_256x256",256),
             ("icon_256x256@2x",512),("icon_512x512",512),("icon_512x512@2x",1024)]
for (name, size) in sizes { try render(size).write(to: iconset.appendingPathComponent(name + ".png")) }
try render(26, height: 20, monochrome: true).write(to: output.appendingPathComponent("MenuBarIcon.png"))
try render(52, height: 40, monochrome: true).write(to: output.appendingPathComponent("MenuBarIcon@2x.png"))
try render(640, markOnly: true).write(to: output.appendingPathComponent("BrandMark.png"))

// Build the standard ICNS container directly from the PNG renditions.
let chunks = [("ic11","icon_16x16@2x"),("ic12","icon_32x32@2x"),
              ("ic07","icon_128x128"),("ic13","icon_128x128@2x"),
              ("ic08","icon_256x256"),("ic14","icon_256x256@2x"),
              ("ic09","icon_512x512"),("ic10","icon_512x512@2x")]
func bigEndian(_ value: Int) -> Data {
    let number = UInt32(value).bigEndian
    return withUnsafeBytes(of: number) { Data($0) }
}
var payload = Data()
for (type, name) in chunks {
    let image = try Data(contentsOf: iconset.appendingPathComponent(name + ".png"))
    payload.append(contentsOf: type.utf8)
    payload.append(bigEndian(image.count + 8))
    payload.append(image)
}
var container = Data("icns".utf8)
container.append(bigEndian(payload.count + 8))
container.append(payload)
try container.write(to: output.appendingPathComponent("AppIcon.icns"))
