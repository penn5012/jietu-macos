import AppKit
import Carbon
import ScreenCaptureKit
import UniformTypeIdentifiers
import Vision

final class CaptureWindow: NSWindow {
    override var canBecomeKey: Bool { true }
}

@MainActor final class App: NSObject, NSApplicationDelegate {
    private var status: NSStatusItem!
    private var hotKey: EventHotKeyRef?
    private var hotKeyHandler: EventHandlerRef?
    private var overlay: CaptureWindow?
    private var capturing = false
    private var previousApp: NSRunningApplication?
    private var shortcut = ""

    func applicationDidFinishLaunching(_ notification: Notification) {
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let installed = InstallEventHandler(GetApplicationEventTarget(), { _, _, pointer in
            guard let pointer else { return OSStatus(eventNotHandledErr) }
            let app = Unmanaged<App>.fromOpaque(pointer).takeUnretainedValue()
            DispatchQueue.main.async { app.capture() }
            return noErr
        }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), &hotKeyHandler)
        if installed == noErr {
            let identifier = EventHotKeyID(signature: 0x4A495455, id: 1)
            if RegisterEventHotKey(UInt32(kVK_F1), UInt32(shiftKey), identifier,
                                   GetApplicationEventTarget(), 0, &hotKey) == noErr {
                shortcut = "⇧F1"
            }
        }
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName: "viewfinder", accessibilityDescription: "即截")
        status.button?.toolTip = shortcut.isEmpty ? "即截" : "即截 · \(shortcut)"
        let menu = NSMenu()
        let start = menu.addItem(withTitle: shortcut.isEmpty ? "区域截图" : "区域截图  \(shortcut)",
                                 action: #selector(startCapture), keyEquivalent: "")
        start.target = self
        if shortcut.isEmpty {
            let unavailable = NSMenuItem(title: "⇧F1 无法注册", action: nil, keyEquivalent: "")
            unavailable.isEnabled = false
            menu.addItem(unavailable)
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "退出即截", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        status.menu = menu
    }

    @objc private func startCapture() { capture() }

    func capture() {
        guard !capturing, overlay == nil,
              let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main,
              let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return }
        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
            showMessage("需要屏幕录制权限", "请在「系统设置 → 隐私与安全性 → 屏幕与系统音频录制」中启用「即截」，然后重新打开应用。")
            return
        }
        capturing = true
        previousApp = NSWorkspace.shared.frontmostApplication
        Task {
            defer { capturing = false }
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                guard let display = content.displays.first(where: { $0.displayID == id.uint32Value }) else {
                    showMessage("找不到显示器", "请将指针移到要截图的屏幕上再试一次。")
                    return
                }
                let filter = SCContentFilter(display: display, excludingWindows: [])
                let configuration = SCStreamConfiguration()
                configuration.width = Int(CGFloat(display.width) * CGFloat(filter.pointPixelScale))
                configuration.height = Int(CGFloat(display.height) * CGFloat(filter.pointPixelScale))
                configuration.showsCursor = false
                let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
                showOverlay(screen: screen, image: image)
            } catch {
                showMessage("截图失败", error.localizedDescription)
            }
        }
    }

    private func showOverlay(screen: NSScreen, image: CGImage) {
        let window = CaptureWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.setFrame(screen.frame, display: false)
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.isReleasedWhenClosed = false
        let editor = Editor(frame: CGRect(origin: .zero, size: screen.frame.size), image: image)
        editor.finish = { [weak self] in
            self?.overlay?.orderOut(nil)
            self?.overlay = nil
            self?.previousApp?.activate()
            self?.previousApp = nil
        }
        window.contentView = editor
        overlay = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(editor)
    }

    private func showMessage(_ title: String, _ message: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.runModal()
    }
}

enum Tool: Int, CaseIterable {
    case rectangle, oval, arrow, pen, text, mosaic

    var label: String {
        ["矩形", "椭圆", "箭头", "画笔", "文字", "马赛克"][rawValue]
    }

    var icon: String {
        ["rectangle", "circle", "arrow.up.right", "pencil.tip", "textformat", "square.grid.3x3.fill"][rawValue]
    }
}

struct Mark {
    let tool: Tool
    let color: NSColor
    var points: [CGPoint]
    var text = ""

    var rect: CGRect {
        let first = points[0]
        let last = points[points.count - 1]
        return CGRect(x: min(first.x, last.x), y: min(first.y, last.y),
                      width: abs(first.x - last.x), height: abs(first.y - last.y))
    }

    func draw(mosaic: NSImage?, screenBounds: CGRect) {
        let start = points[0]
        let end = points[points.count - 1]
        color.setStroke()
        switch tool {
        case .rectangle, .oval:
            let path = tool == .oval ? NSBezierPath(ovalIn: rect) : NSBezierPath(rect: rect)
            path.lineWidth = 3
            path.stroke()
        case .arrow, .pen:
            let path = NSBezierPath()
            path.lineWidth = 3
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            path.move(to: start)
            for point in points.dropFirst() { path.line(to: point) }
            if tool == .arrow {
                let angle = atan2(end.y - start.y, end.x - start.x)
                let length = min(CGFloat(13), hypot(end.x - start.x, end.y - start.y))
                for offset in [-CGFloat.pi / 6, CGFloat.pi / 6] {
                    path.move(to: end)
                    path.line(to: CGPoint(x: end.x - length * cos(angle + offset),
                                          y: end.y - length * sin(angle + offset)))
                }
            }
            path.stroke()
        case .text:
            (text as NSString).draw(at: start, withAttributes: [
                .font: NSFont.systemFont(ofSize: 21, weight: .semibold), .foregroundColor: color
            ])
        case .mosaic:
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(rect: rect).addClip()
            NSGraphicsContext.current?.imageInterpolation = .none
            mosaic?.draw(in: screenBounds, from: .zero, operation: .copy, fraction: 1,
                         respectFlipped: true, hints: [.interpolation: NSImageInterpolation.none.rawValue])
            NSGraphicsContext.restoreGraphicsState()
        }
    }
}

struct CaptureImage {
    let source: CGImage
    let bounds: CGRect
    let preview: NSImage
    let mosaic: NSImage?

    init(source: CGImage, bounds: CGRect) {
        self.source = source
        self.bounds = bounds
        preview = NSImage(cgImage: source, size: bounds.size)
        let width = max(1, Int(bounds.width / 12))
        let height = max(1, Int(bounds.height / 12))
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        context?.interpolationQuality = .high
        context?.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
        mosaic = context?.makeImage().map { NSImage(cgImage: $0, size: bounds.size) }
    }

    func render(selection: CGRect, marks: [Mark]) -> CGImage? {
        let sx = CGFloat(source.width) / bounds.width
        let sy = CGFloat(source.height) / bounds.height
        let crop = CGRect(x: selection.minX * sx, y: selection.minY * sy,
                          width: selection.width * sx, height: selection.height * sy).integral
        guard let base = source.cropping(to: crop) else { return nil }
        if marks.isEmpty { return base }
        guard let context = CGContext(data: nil, width: base.width, height: base.height,
                                      bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.draw(base, in: CGRect(x: 0, y: 0, width: base.width, height: base.height))
        context.translateBy(x: -crop.minX, y: CGFloat(base.height) + crop.minY)
        context.scaleBy(x: sx, y: -sy)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        NSBezierPath(rect: selection).addClip()
        for mark in marks { mark.draw(mosaic: mosaic, screenBounds: bounds) }
        NSGraphicsContext.restoreGraphicsState()
        return context.makeImage()
    }
}

@MainActor final class Editor: NSView {
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    var finish: (() -> Void)?
    private let capture: CaptureImage
    private let bar = NSView()
    private let material = NSVisualEffectView()
    private let controls = NSStackView()
    private let dimensions = NSVisualEffectView()
    private weak var undoButton: NSButton?
    private let measure = NSTextField(labelWithString: "")
    private var toolButtons: [NSButton] = []
    private var selection = CGRect.zero
    private var anchor: CGPoint?
    private var tool: Tool?
    private var color = NSColor.systemRed
    private var marks: [Mark] = []
    private var draft: Mark?
    private var busy = false
    private static let colors: [NSColor] = [.systemRed, .systemOrange, .systemGreen, .systemBlue, .white, .black]

    init(frame: CGRect, image: CGImage) {
        capture = CaptureImage(source: image, bounds: CGRect(origin: .zero, size: frame.size))
        super.init(frame: frame)
        setupBar()
    }

    required init?(coder: NSCoder) { nil }

    private func setupBar() {
        bar.wantsLayer = true
        bar.shadow = NSShadow()
        bar.layer?.shadowColor = NSColor.black.cgColor
        bar.layer?.shadowOpacity = 0.3
        bar.layer?.shadowRadius = 15
        bar.layer?.shadowOffset = CGSize(width: 0, height: -5)
        configureMaterial(material, radius: 15)
        material.autoresizingMask = [.width, .height]
        bar.addSubview(material)
        controls.spacing = 4
        controls.alignment = .centerY
        controls.edgeInsets = NSEdgeInsets(top: 7, left: 8, bottom: 7, right: 8)
        controls.autoresizingMask = [.width, .height]
        material.addSubview(controls)
        for tool in Tool.allCases {
            let button = addButton(tool.label, icon: tool.icon, action: #selector(pickTool(_:)))
            button.tag = tool.rawValue
            toolButtons.append(button)
        }
        addButton("颜色", icon: "circle.fill", action: #selector(pickColor(_:))).contentTintColor = color
        addDivider()
        undoButton = addButton("撤销 ⌘Z", icon: "arrow.uturn.backward", action: #selector(undoMark))
        addButton("重选", icon: "viewfinder", action: #selector(reset))
        addButton("识别文字", icon: "text.viewfinder", action: #selector(recognize))
        addDivider()
        addButton("保存 ⌘S", icon: "square.and.arrow.down", action: #selector(save))
        addButton("取消 Esc", icon: "xmark", action: #selector(cancel))
        let complete = NSButton(title: "复制", target: self, action: #selector(copyImage))
        complete.bezelStyle = .rounded
        complete.bezelColor = .controlAccentColor
        complete.font = .systemFont(ofSize: 13, weight: .semibold)
        complete.toolTip = "复制到剪贴板 · Return / ⌘C"
        complete.widthAnchor.constraint(greaterThanOrEqualToConstant: 58).isActive = true
        controls.addArrangedSubview(complete)
        addSubview(bar)

        configureMaterial(dimensions, radius: 7)
        measure.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        measure.textColor = .labelColor
        measure.alignment = .center
        dimensions.addSubview(measure)
        addSubview(dimensions)
        placeControls()
    }

    private func configureMaterial(_ view: NSVisualEffectView, radius: CGFloat) {
        view.material = .popover
        view.blendingMode = .withinWindow
        view.state = .active
        view.wantsLayer = true
        view.layer?.cornerRadius = radius
        view.layer?.masksToBounds = true
        view.layer?.borderWidth = 0.5
        view.layer?.borderColor = NSColor.separatorColor.cgColor
    }

    private func addDivider() {
        let divider = NSBox()
        divider.boxType = .separator
        divider.widthAnchor.constraint(equalToConstant: 1).isActive = true
        divider.heightAnchor.constraint(equalToConstant: 20).isActive = true
        controls.addArrangedSubview(divider)
    }

    @discardableResult private func addButton(_ title: String, icon: String, action: Selector) -> NSButton {
        let button = NSButton()
        let symbol = NSImage(systemSymbolName: icon, accessibilityDescription: title)
        button.image = symbol?.withSymbolConfiguration(.init(pointSize: 14, weight: .medium))
        button.imagePosition = .imageOnly
        button.isBordered = false
        button.wantsLayer = true
        button.layer?.cornerRadius = 7
        button.target = self
        button.action = action
        button.toolTip = title
        button.setAccessibilityLabel(title)
        button.widthAnchor.constraint(equalToConstant: 29).isActive = true
        button.heightAnchor.constraint(equalToConstant: 29).isActive = true
        controls.addArrangedSubview(button)
        return button
    }

    private func placeControls() {
        let hasSelection = selection.width >= 4 && selection.height >= 4
        dimensions.isHidden = !hasSelection
        undoButton?.isEnabled = !marks.isEmpty
        bar.isHidden = !hasSelection || anchor != nil
        if hasSelection {
            let w = Int((selection.width * CGFloat(capture.source.width) / bounds.width).rounded())
            let h = Int((selection.height * CGFloat(capture.source.height) / bounds.height).rounded())
            measure.stringValue = "\(w) × \(h)"
            let width = ceil(measure.fittingSize.width) + 17
            let y = selection.minY >= 27 ? selection.minY - 26 : selection.minY + 7
            dimensions.frame = CGRect(x: max(6, min(selection.minX, bounds.width - width - 6)),
                                      y: y, width: width, height: 21)
            measure.frame = CGRect(x: 0, y: 3, width: width, height: 15)
        }
        if !bar.isHidden {
            let size = controls.fittingSize
            let x = max(8, min(selection.maxX - size.width, bounds.width - size.width - 8))
            let below = selection.maxY + 8
            let above = selection.minY - size.height - 8
            let y = below + size.height <= bounds.height - 8 ? below : max(8, above)
            bar.frame = CGRect(origin: CGPoint(x: x, y: y), size: size)
            material.frame = bar.bounds
            controls.frame = material.bounds
        }
        needsDisplay = true
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
        if !bar.isHidden { addCursorRect(bar.frame, cursor: .arrow) }
    }

    override func draw(_ dirtyRect: NSRect) {
        capture.preview.draw(in: bounds, from: .zero, operation: .copy, fraction: 1, respectFlipped: true, hints: nil)
        let shade = NSBezierPath(rect: bounds)
        shade.appendRect(selection)
        shade.windingRule = .evenOdd
        NSColor.black.withAlphaComponent(0.37).setFill()
        shade.fill()
        if !selection.isEmpty {
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(rect: selection).addClip()
            for mark in marks { mark.draw(mosaic: capture.mosaic, screenBounds: bounds) }
            draft?.draw(mosaic: capture.mosaic, screenBounds: bounds)
            NSGraphicsContext.restoreGraphicsState()
            let border = NSBezierPath(rect: selection)
            NSColor.black.withAlphaComponent(0.30).setStroke()
            border.lineWidth = 3
            border.stroke()
            NSColor.white.withAlphaComponent(0.94).setStroke()
            border.lineWidth = 1
            border.stroke()
        }
    }

    private func location(_ event: NSEvent, within limit: CGRect) -> CGPoint {
        let point = convert(event.locationInWindow, from: nil)
        return CGPoint(x: min(limit.maxX, max(limit.minX, point.x)),
                       y: min(limit.maxY, max(limit.minY, point.y)))
    }

    override func mouseDown(with event: NSEvent) {
        guard !busy else { return }
        window?.makeFirstResponder(self)
        let point = location(event, within: bounds)
        if selection.contains(point), event.clickCount == 2, tool == nil {
            copyImage()
        } else if let tool, selection.contains(point) {
            if tool == .text { enterText(at: point) }
            else { draft = Mark(tool: tool, color: color, points: [point, point]) }
        } else if selection.isEmpty || !selection.contains(point) {
            reset()
            anchor = point
        }
    }

    override func mouseDragged(with event: NSEvent) {
        if let anchor {
            let point = location(event, within: bounds)
            selection = CGRect(x: min(anchor.x, point.x), y: min(anchor.y, point.y),
                               width: abs(anchor.x - point.x), height: abs(anchor.y - point.y))
            placeControls()
        } else if let current = draft {
            let point = location(event, within: selection)
            if current.tool == .pen { draft?.points.append(point) }
            else { draft?.points[1] = point }
            needsDisplay = true
        }
    }

    override func mouseUp(with event: NSEvent) {
        if anchor != nil || draft != nil { mouseDragged(with: event) }
        if selection.width < 4 || selection.height < 4 { selection = .zero }
        anchor = nil
        if let draft, let first = draft.points.first,
           draft.points.contains(where: { hypot($0.x - first.x, $0.y - first.y) > 1 }) {
            marks.append(draft)
        }
        draft = nil
        placeControls()
        window?.invalidateCursorRects(for: self)
    }

    override func rightMouseDown(with event: NSEvent) { cancel() }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { cancel(); return }
        if event.keyCode == 36 || event.keyCode == 76 { copyImage(); return }
        super.keyDown(with: event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command else {
            return super.performKeyEquivalent(with: event)
        }
        switch event.charactersIgnoringModifiers {
        case "z": undoMark()
        case "c": copyImage()
        case "s": save()
        default: return super.performKeyEquivalent(with: event)
        }
        return true
    }

    @objc private func pickTool(_ sender: NSButton) {
        let selected = Tool(rawValue: sender.tag)
        tool = tool == selected ? nil : selected
        updateTools()
    }

    private func updateTools() {
        for button in toolButtons {
            let selected = button.tag == tool?.rawValue
            button.contentTintColor = selected ? .controlAccentColor : .labelColor
            button.layer?.backgroundColor = selected ? NSColor.controlAccentColor.withAlphaComponent(0.18).cgColor : nil
            button.setAccessibilityValue(selected ? 1 : 0)
        }
    }

    @objc private func pickColor(_ sender: NSButton) {
        let menu = NSMenu()
        for (index, title) in ["红色", "橙色", "绿色", "蓝色", "白色", "黑色"].enumerated() {
            let item = menu.addItem(withTitle: title, action: #selector(setColor(_:)), keyEquivalent: "")
            item.target = self
            item.tag = index
            item.representedObject = sender
            item.state = color == Self.colors[index] ? .on : .off
        }
        menu.popUp(positioning: nil, at: CGPoint(x: 0, y: sender.bounds.height), in: sender)
    }

    @objc private func setColor(_ item: NSMenuItem) {
        color = Self.colors[item.tag]
        (item.representedObject as? NSButton)?.contentTintColor = color
    }

    private func enterText(at point: CGPoint) {
        guard let window else { return }
        busy = true
        let field = NSTextField(frame: CGRect(x: 0, y: 0, width: 280, height: 25))
        field.placeholderString = "输入文字"
        let alert = NSAlert()
        alert.messageText = "添加文字"
        alert.accessoryView = field
        alert.addButton(withTitle: "添加")
        alert.addButton(withTitle: "取消")
        alert.window.initialFirstResponder = field
        alert.beginSheetModal(for: window) { [weak self] answer in
            guard let self else { return }
            self.busy = false
            if answer == .alertFirstButtonReturn, !field.stringValue.isEmpty {
                self.marks.append(Mark(tool: .text, color: self.color, points: [point], text: field.stringValue))
                self.placeControls()
            }
            window.makeFirstResponder(self)
        }
    }

    @objc private func undoMark() {
        guard !busy, !marks.isEmpty else { return }
        marks.removeLast()
        placeControls()
    }

    @objc private func reset() {
        guard !busy else { return }
        selection = .zero
        marks.removeAll()
        draft = nil
        tool = nil
        updateTools()
        placeControls()
    }

    @objc private func cancel() {
        guard !busy else { return }
        finish?()
    }

    @objc private func copyImage() {
        guard !busy, !selection.isEmpty, let png = pngData() else { return }
        let board = NSPasteboard.general
        board.clearContents()
        if board.setData(png, forType: .png) { finish?() }
        else { showMessage("无法复制到剪贴板") }
    }

    @objc private func save() {
        guard !busy, !selection.isEmpty, let window, let png = pngData() else { return }
        busy = true
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        let stamp = Date.now.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false).timeSeparator(.omitted).timeZone(separator: .omitted))
        panel.nameFieldStringValue = "即截-\(stamp).png"
        panel.canCreateDirectories = true
        panel.beginSheetModal(for: window) { [weak self] response in
            guard let self else { return }
            self.busy = false
            if response == .OK, let url = panel.url {
                do {
                    try png.write(to: url, options: .atomic)
                    self.finish?()
                } catch {
                    self.showMessage("无法保存", error.localizedDescription)
                }
            }
        }
    }

    @objc private func recognize() {
        guard !busy, !selection.isEmpty, let image = capture.render(selection: selection, marks: marks) else { return }
        busy = true
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.recognitionLanguages = ["zh-Hans", "en-US"]
                do {
                    try VNImageRequestHandler(cgImage: image).perform([request])
                    return Result<String, Error>.success(
                        (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
                    )
                } catch { return .failure(error) }
            }.value
            busy = false
            switch result {
            case .success(let text) where !text.isEmpty:
                showMessage("识别结果", text, copyText: true)
            case .success:
                showMessage("选区中未识别到文字")
            case .failure(let error):
                showMessage("识别失败", error.localizedDescription)
            }
        }
    }

    private func showMessage(_ title: String, _ message: String = "", copyText: Bool = false) {
        guard let window else { return }
        busy = true
        let alert = NSAlert()
        alert.messageText = title
        if copyText {
            let scroll = NSScrollView(frame: CGRect(x: 0, y: 0, width: 340, height: 160))
            let text = NSTextView(frame: scroll.bounds)
            text.string = message
            text.isEditable = false
            text.isVerticallyResizable = true
            text.autoresizingMask = [.width]
            text.textContainer?.widthTracksTextView = true
            scroll.documentView = text
            scroll.hasVerticalScroller = true
            scroll.borderType = .bezelBorder
            alert.accessoryView = scroll
            alert.addButton(withTitle: "复制文字")
            alert.addButton(withTitle: "关闭")
        } else {
            alert.informativeText = message
            alert.addButton(withTitle: "好")
        }
        alert.beginSheetModal(for: window) { [weak self] answer in
            if copyText, answer == .alertFirstButtonReturn {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(message, forType: .string)
            }
            self?.busy = false
            window.makeFirstResponder(self)
        }
    }

    private func pngData() -> Data? {
        guard let image = capture.render(selection: selection, marks: marks),
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            showMessage("无法生成截图")
            return nil
        }
        return png
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    if CommandLine.arguments.contains("--self-test") {
        runSelfTest()
    } else {
        let delegate = App()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        app.run()
    }
}
