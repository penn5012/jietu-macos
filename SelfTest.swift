import AppKit
import Carbon
import Vision

@MainActor func runSelfTest() {
    func keyEvent(_ key: Int, _ flags: NSEvent.ModifierFlags, _ characters: String) -> NSEvent {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                         windowNumber: 0, context: nil, characters: characters,
                         charactersIgnoringModifiers: characters, isARepeat: false, keyCode: UInt16(key))!
    }
    let function = CaptureShortcut.recording(keyEvent(kVK_F1, .function, "\u{F704}"))
    precondition(function == .defaultValue)
    let shifted = CaptureShortcut.recording(keyEvent(kVK_F1, [.shift, .function], "\u{F704}"))
    precondition(shifted?.label == "⇧F1" && shifted?.modifiers == UInt32(shiftKey))
    let custom = CaptureShortcut.recording(keyEvent(kVK_ANSI_A, [.option, .command], "a"))!
    precondition(custom.label == "⌥⌘A" && custom.modifiers == UInt32(optionKey | cmdKey))
    precondition(CaptureShortcut.recording(keyEvent(kVK_ANSI_A, [], "a")) == nil)
    precondition(CaptureShortcut.recording(keyEvent(kVK_ANSI_S, .command, "s")) == nil)
    precondition(CaptureShortcut.recording(keyEvent(kVK_ANSI_S, [.command, .shift], "S"))?.label == "⇧⌘S")
    let bytes = try! JSONEncoder().encode(custom)
    precondition((try! JSONDecoder().decode(CaptureShortcut.self, from: bytes)) == custom)
    print("PASS: default shortcut, custom combinations and settings serialization")

    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    let context = CGContext(data: nil, width: 400, height: 240, bitsPerComponent: 8,
                            bytesPerRow: 0, space: colorSpace,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: 400, height: 240))
    context.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
    context.fill(CGRect(x: 0, y: 120, width: 400, height: 120))
    let image = CaptureImage(source: context.makeImage()!, bounds: CGRect(x: 0, y: 0, width: 200, height: 120))
    let selection = CGRect(x: 10, y: 10, width: 150, height: 90)
    let base = image.render(selection: selection, marks: [])!
    precondition(base.width == 300 && base.height == 180)
    let edgeSelection = CGRect(x: 190.25, y: 111.25, width: 10, height: 10)
    let edge = image.render(selection: edgeSelection, marks: [])!
    precondition(edge.width == 20 && edge.height == 18)
    precondition(image.pixelRect(for: edgeSelection).size == CGSize(width: edge.width, height: edge.height))
    let marks = [
        Mark(tool: .rectangle, color: .red, points: [CGPoint(x: 20, y: 20), CGPoint(x: 110, y: 58)]),
        Mark(tool: .oval, color: .green, points: [CGPoint(x: 90, y: 30), CGPoint(x: 130, y: 65)]),
        Mark(tool: .arrow, color: .red, points: [CGPoint(x: 22, y: 40), CGPoint(x: 48, y: 55)]),
        Mark(tool: .pen, color: .red, points: [CGPoint(x: 22, y: 75), CGPoint(x: 30, y: 85)]),
        Mark(tool: .text, color: .black, points: [CGPoint(x: 72, y: 66)], text: "Hello"),
        Mark(tool: .mosaic, color: .black, points: [CGPoint(x: 134, y: 44), CGPoint(x: 155, y: 76)])
    ]
    let output = image.render(selection: selection, marks: marks)!
    let bitmap = NSBitmapImageRep(cgImage: output)
    let upper = bitmap.colorAt(x: 6, y: 6)!.usingColorSpace(.deviceRGB)!
    let lower = bitmap.colorAt(x: 6, y: 168)!.usingColorSpace(.deviceRGB)!
    let border = bitmap.colorAt(x: 20, y: 20)!.usingColorSpace(.deviceRGB)!
    precondition(upper.blueComponent > 0.9 && upper.redComponent < 0.1)
    precondition(lower.redComponent > 0.9 && lower.greenComponent > 0.9)
    precondition(border.redComponent > 0.9 && border.blueComponent < 0.1)
    let obscuredEdge = bitmap.colorAt(x: 260, y: 105)!.usingColorSpace(.deviceRGB)!
    precondition(obscuredEdge.redComponent < 0.98 && obscuredEdge.blueComponent > 0.9)
    let png = bitmap.representation(using: .png, properties: [:])!
    let saved = NSBitmapImageRep(data: png)!
    precondition(saved.pixelsWide == 300 && saved.pixelsHigh == 180)
    for roundImage in [NSBitmapImageRep(cgImage: base), saved] {
        for x in [0, roundImage.pixelsWide - 1] {
            for y in [0, roundImage.pixelsHigh - 1] {
                precondition(roundImage.colorAt(x: x, y: y)!.alphaComponent < 0.02)
            }
        }
        precondition(roundImage.colorAt(x: 150, y: 0)!.alphaComponent > 0.98)
        precondition(roundImage.colorAt(x: 150, y: 90)!.alphaComponent > 0.98)
    }
    let editor = Editor(frame: image.bounds, image: image.source)
    editor.display()
    let request = VNRecognizeTextRequest()
    request.recognitionLanguages = ["zh-Hans", "en-US"]
    print("PASS: Retina crop, annotation coordinates, transparent rounded PNG, editor initialization")
    do {
        try VNImageRequestHandler(cgImage: output).perform([request])
        guard request.results?.contains(where: { $0.topCandidates(1).first?.string.contains("Hello") == true }) == true else {
            print("FAIL: Vision did not recognize the fixture text")
            exit(1)
        }
        print("PASS: Vision OCR")
    } catch {
        print("FAIL: Vision OCR: \(error)")
        exit(1)
    }
}
