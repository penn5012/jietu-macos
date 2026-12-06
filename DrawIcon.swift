import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let space = CGColorSpace(name: CGColorSpace.sRGB)!
let canvas = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8,
                       bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
func color(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
}

let tile = CGRect(x: 102, y: 102, width: 820, height: 820)
let silhouette = CGPath(roundedRect: tile, cornerWidth: 181, cornerHeight: 181, transform: nil)
canvas.saveGState()
canvas.setShadow(offset: CGSize(width: 0, height: -17), blur: 36, color: color(0.03, 0.13, 0.30, 0.33))
canvas.setFillColor(color(0.12, 0.35, 0.8))
canvas.addPath(silhouette)
canvas.fillPath()
canvas.restoreGState()
canvas.saveGState()
canvas.addPath(silhouette)
canvas.clip()
let base = CGGradient(colorsSpace: space, colors: [
    color(0.20, 0.73, 0.99), color(0.10, 0.45, 0.91), color(0.16, 0.26, 0.70)
] as CFArray, locations: [0, 0.52, 1])!
canvas.drawLinearGradient(base, start: CGPoint(x: 195, y: 900), end: CGPoint(x: 830, y: 175),
                          options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
let glow = CGGradient(colorsSpace: space, colors: [
    color(0.65, 0.93, 1, 0.60), color(0.35, 0.81, 1, 0)
] as CFArray, locations: [0, 1])!
let light = CGPoint(x: 230, y: 950)
canvas.drawRadialGradient(glow, startCenter: light, startRadius: 0, endCenter: light, endRadius: 730, options: [])
canvas.setStrokeColor(color(1, 1, 1, 0.34))
canvas.setLineWidth(5)
canvas.addPath(silhouette)
canvas.strokePath()
canvas.restoreGState()

let lens = CGRect(x: 270, y: 270, width: 484, height: 484)
let glass = CGPath(roundedRect: lens, cornerWidth: 92, cornerHeight: 92, transform: nil)
canvas.setFillColor(color(1, 1, 1, 0.10))
canvas.addPath(glass)
canvas.fillPath()
canvas.setStrokeColor(color(1, 1, 1, 0.23))
canvas.setLineWidth(3)
canvas.addPath(glass)
canvas.strokePath()

canvas.setLineWidth(37)
canvas.setLineCap(.round)
canvas.setLineJoin(.round)
canvas.setStrokeColor(color(0.97, 0.99, 1))
for dx in [-1.0, 1.0] {
    for dy in [-1.0, 1.0] {
        canvas.move(to: CGPoint(x: 512 + dx * 97, y: 512 + dy * 180))
        canvas.addLine(to: CGPoint(x: 512 + dx * 145, y: 512 + dy * 180))
        canvas.addQuadCurve(to: CGPoint(x: 512 + dx * 180, y: 512 + dy * 145),
                            control: CGPoint(x: 512 + dx * 180, y: 512 + dy * 180))
        canvas.addLine(to: CGPoint(x: 512 + dx * 180, y: 512 + dy * 97))
    }
}
canvas.strokePath()
canvas.setLineWidth(15)
canvas.setStrokeColor(color(0.84, 0.97, 1, 0.88))
canvas.move(to: CGPoint(x: 470, y: 512))
canvas.addLine(to: CGPoint(x: 554, y: 512))
canvas.move(to: CGPoint(x: 512, y: 470))
canvas.addLine(to: CGPoint(x: 512, y: 554))
canvas.strokePath()

let image = canvas.makeImage()!
let destination = URL(fileURLWithPath: CommandLine.arguments[1])
let sizes: [(type: String, pixels: Int)] = [
    ("icp4", 16), ("icp5", 32), ("ic11", 32), ("ic12", 64),
    ("ic07", 128), ("ic08", 256), ("ic13", 256), ("ic09", 512),
    ("ic14", 512), ("ic10", 1024)
]

func lengthField(_ size: Int) -> Data {
    var encoded = UInt32(size).bigEndian
    return withUnsafeBytes(of: &encoded) { Data($0) }
}

var entries = Data()
for (type, pixels) in sizes {
    let target = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                           bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    target.interpolationQuality = .high
    target.draw(image, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
    let png = NSMutableData()
    let encoder = CGImageDestinationCreateWithData(png, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(encoder, target.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(encoder))
    entries.append(Data(type.utf8))
    entries.append(lengthField(png.length + 8))
    entries.append(png as Data)
}
var icon = Data("icns".utf8)
icon.append(lengthField(entries.count + 8))
icon.append(entries)
try icon.write(to: destination, options: .atomic)
