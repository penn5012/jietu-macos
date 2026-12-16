import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let space = CGColorSpace(name: CGColorSpace.sRGB)!
let source = URL(fileURLWithPath: "assets/JieTu.png")
let artwork = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(source as CFURL, nil)!, 0, nil)!
// The approved 1254px artwork includes presentation margins. Mask them at export.
let image = artwork.cropping(to: CGRect(x: 138, y: 138, width: 976, height: 976))!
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

let windows = destination.pathExtension.lowercased() == "ico"
let frames = windows ? [16, 24, 32, 48, 64, 128, 256].map { ("", $0) } : sizes
var entries = Data()
var directory = Data([0,0,1,0,UInt8(frames.count),0])
for (type, pixels) in frames {
    let target = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                           bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    target.interpolationQuality = .high
    let inset = Double(pixels) * (windows ? 0.025 : 0.10)
    let bounds = CGRect(x: 0, y: 0, width: pixels, height: pixels).insetBy(dx: inset, dy: inset)
    let radius = bounds.width * 0.27
    let shape = CGMutablePath()
    shape.move(to: CGPoint(x: bounds.minX + radius, y: bounds.minY))
    for (x, y, dx, dy) in [(bounds.maxX,bounds.minY,1,0),(bounds.maxX,bounds.maxY,0,1),
                            (bounds.minX,bounds.maxY,-1,0),(bounds.minX,bounds.minY,0,-1)] {
        let u = CGFloat(dx) * radius, v = CGFloat(dy) * radius
        shape.addLine(to: CGPoint(x:x-u,y:y-v))
        shape.addCurve(to: CGPoint(x:x-v,y:y+u),control1: CGPoint(x:x-u*0.40,y:y-v*0.40),
                       control2: CGPoint(x:x-v*0.40,y:y+u*0.40))
    }
    shape.closeSubpath()
    target.addPath(shape)
    target.clip()
    target.draw(image, in: bounds)
    let png = NSMutableData()
    let encoder = CGImageDestinationCreateWithData(png, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(encoder, target.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(encoder))
    if windows {
        let size = UInt8(truncatingIfNeeded: pixels)
        directory.append(contentsOf: [size,size,0,0,1,0,32,0])
        directory.append(contentsOf: lengthField(png.length).reversed())
        directory.append(contentsOf: lengthField(6 + 16 * frames.count + entries.count).reversed())
        entries.append(png as Data)
        continue
    }
    entries.append(Data(type.utf8))
    entries.append(lengthField(png.length + 8))
    entries.append(png as Data)
}
var icon = Data("icns".utf8)
icon.append(lengthField(entries.count + 8))
icon.append(entries)
if windows { icon = directory + entries }
try icon.write(to: destination, options: .atomic)
