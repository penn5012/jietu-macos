import AppKit
import Carbon
import ScreenCaptureKit
import UniformTypeIdentifiers
import Vision

final class CaptureWindow: NSWindow {
    override var canBecomeKey: Bool { true }
}

struct CaptureShortcut: Codable, Equatable {
    let key: UInt32
    let modifiers: UInt32
    let label: String

    static let defaultValue = CaptureShortcut(key: UInt32(kVK_F1), modifiers: 0, label: "Fn + F1")
    static let preferencesKey = "captureShortcut"
    private static let functionKeys: [Int] = [
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
        kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20
    ]
    private static let namedKeys: [Int: String] = [
        kVK_Space: "空格", kVK_Tab: "Tab", kVK_Return: "回车", kVK_Delete: "删除",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓"
    ]

    var isSuitableForGlobalCapture: Bool {
        Self.functionKeys.contains(Int(key)) ||
            modifiers & UInt32(controlKey | optionKey) != 0 ||
            modifiers == UInt32(cmdKey | shiftKey)
    }

    static func recording(_ event: NSEvent) -> CaptureShortcut? {
        let key = Int(event.keyCode)
        let modifierKeys: [(NSEvent.ModifierFlags, Int, String)] = [
            (.control, controlKey, "⌃"), (.option, optionKey, "⌥"),
            (.shift, shiftKey, "⇧"), (.command, cmdKey, "⌘")
        ]
        var modifiers = 0
        var symbols = ""
        for (flag, carbon, symbol) in modifierKeys where event.modifierFlags.contains(flag) {
            modifiers |= carbon
            symbols += symbol
        }
        if let index = functionKeys.firstIndex(of: key) {
            if key == kVK_F1, modifiers == 0 { return defaultValue }
            return CaptureShortcut(key: UInt32(key), modifiers: UInt32(modifiers), label: symbols + "F" + String(index + 1))
        }
        let characters = event.charactersIgnoringModifiers ?? ""
        let printable = characters.unicodeScalars.allSatisfy { $0.value >= 32 && $0.value != 127 && !(0xF700...0xF8FF).contains($0.value) }
        guard let name = namedKeys[key] ?? (printable && !characters.isEmpty ? characters.uppercased() : nil) else { return nil }
        let shortcut = CaptureShortcut(key: UInt32(key), modifiers: UInt32(modifiers), label: symbols + name)
        return shortcut.isSuitableForGlobalCapture ? shortcut : nil
    }

    func matches(_ other: CaptureShortcut) -> Bool {
        key == other.key && modifiers == other.modifiers
    }
}

@MainActor final class App: NSObject, NSApplicationDelegate {
    private var status: NSStatusItem!
    private var hotKey: EventHotKeyRef?
    private var hotKeyHandler: EventHandlerRef?
    private var overlay: CaptureWindow?
    private var capturing = false
    private var previousApp: NSRunningApplication?
    private var shortcut = CaptureShortcut.defaultValue
    private var nextHotKeyID: UInt32 = 1
    private var editingShortcut = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, pointer in
            guard let pointer else { return OSStatus(eventNotHandledErr) }
            let app = Unmanaged<App>.fromOpaque(pointer).takeUnretainedValue()
            DispatchQueue.main.async { app.capture() }
            return noErr
        }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), &hotKeyHandler)
        if let data = UserDefaults.standard.data(forKey: CaptureShortcut.preferencesKey),
           let saved = try? JSONDecoder().decode(CaptureShortcut.self, from: data), saved.isSuitableForGlobalCapture {
            shortcut = saved
        }
        _ = register(shortcut)
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = Self.menuBarIcon()
        updateMenu()
    }

    static func menuBarIcon() -> NSImage {
        let image = NSImage(size: NSSize(width: 20, height: 18), flipped: false) { _ in
            NSColor.black.setStroke()
            let frame = NSBezierPath()
            frame.lineWidth = 1.45
            frame.lineCapStyle = .round
            frame.lineJoinStyle = .round
            frame.move(to: NSPoint(x: 4.2, y: 9.5))
            frame.line(to: NSPoint(x: 4.2, y: 13.7))
            frame.curve(to: NSPoint(x: 6.2, y: 15.7), controlPoint1: NSPoint(x: 4.2, y: 14.8), controlPoint2: NSPoint(x: 5.1, y: 15.7))
            frame.line(to: NSPoint(x: 8.0, y: 15.7))
            frame.move(to: NSPoint(x: 12.0, y: 15.7))
            frame.line(to: NSPoint(x: 13.8, y: 15.7))
            frame.curve(to: NSPoint(x: 15.8, y: 13.7), controlPoint1: NSPoint(x: 14.9, y: 15.7), controlPoint2: NSPoint(x: 15.8, y: 14.8))
            frame.line(to: NSPoint(x: 15.8, y: 9.5))
            frame.move(to: NSPoint(x: 4.2, y: 7.4))
            frame.line(to: NSPoint(x: 4.2, y: 6.4))
            frame.curve(to: NSPoint(x: 6.0, y: 4.6), controlPoint1: NSPoint(x: 4.2, y: 5.3), controlPoint2: NSPoint(x: 4.9, y: 4.6))
            frame.line(to: NSPoint(x: 6.7, y: 4.6))
            frame.move(to: NSPoint(x: 13.3, y: 4.6))
            frame.line(to: NSPoint(x: 14.0, y: 4.6))
            frame.curve(to: NSPoint(x: 15.8, y: 6.4), controlPoint1: NSPoint(x: 15.1, y: 4.6), controlPoint2: NSPoint(x: 15.8, y: 5.3))
            frame.line(to: NSPoint(x: 15.8, y: 7.4))
            frame.stroke()
            let scissors = NSBezierPath()
            scissors.lineWidth = 1.35
            scissors.lineCapStyle = .round
            scissors.move(to: NSPoint(x: 7.25, y: 8.3))
            scissors.line(to: NSPoint(x: 11.75, y: 3.45))
            scissors.move(to: NSPoint(x: 12.75, y: 8.3))
            scissors.line(to: NSPoint(x: 8.25, y: 3.45))
            scissors.appendOval(in: NSRect(x: 6.25, y: 1.05, width: 2.6, height: 2.6))
            scissors.appendOval(in: NSRect(x: 11.15, y: 1.05, width: 2.6, height: 2.6))
            scissors.stroke()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Grab"
        return image
    }

    private func register(_ candidate: CaptureShortcut) -> Bool {
        guard hotKeyHandler != nil else { return false }
        if hotKey != nil, shortcut.matches(candidate) { return true }
        let identifier = EventHotKeyID(signature: 0x4A495455, id: nextHotKeyID)
        nextHotKeyID &+= 1
        var replacement: EventHotKeyRef?
        let status = RegisterEventHotKey(candidate.key, candidate.modifiers, identifier,
                                        GetApplicationEventTarget(), UInt32(kEventHotKeyExclusive), &replacement)
        guard status == noErr, let replacement else { return false }
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = replacement
        return true
    }

    private func updateMenu() {
        let registered = hotKey != nil
        status.button?.toolTip = registered ? "Grab · \(shortcut.label)" : "Grab"
        let menu = NSMenu()
        let start = menu.addItem(withTitle: registered ? "区域截图  \(shortcut.label)" : "区域截图",
                                 action: #selector(startCapture), keyEquivalent: "")
        start.target = self
        if !registered {
            menu.addItem(withTitle: "\(shortcut.label) 无法注册", action: nil, keyEquivalent: "")
        }
        menu.addItem(withTitle: "快捷键设置…", action: #selector(changeShortcut), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "退出 Grab", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        status.menu = menu
    }

    @objc private func changeShortcut() {
        guard !editingShortcut, !capturing, overlay == nil else { return }
        editingShortcut = true
        defer { editingShortcut = false }
        let alert = NSAlert()
        alert.messageText = "截图快捷键"
        alert.informativeText = "当前：\(shortcut.label)\n按下功能键，或使用 ⌃、⌥、⌘⇧ 搭配其他键。"
        let value = NSTextField(labelWithString: "请按下新的快捷键…")
        value.frame = CGRect(x: 0, y: 0, width: 320, height: 30)
        value.font = .systemFont(ofSize: 15, weight: .medium)
        value.alignment = .center
        value.lineBreakMode = .byTruncatingTail
        alert.accessoryView = value
        let save = alert.addButton(withTitle: "保存")
        save.isEnabled = false
        let cancel = alert.addButton(withTitle: "取消")
        cancel.keyEquivalent = "\u{1b}"
        alert.addButton(withTitle: "恢复默认")
        var pending: CaptureShortcut?
        let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.window == alert.window else { return event }
            let modifierKeys: NSEvent.ModifierFlags = [.command, .option, .control, .shift]
            if event.modifierFlags.intersection(modifierKeys).isEmpty,
               [kVK_Escape, kVK_Return, kVK_Tab].contains(Int(event.keyCode)) { return event }
            pending = CaptureShortcut.recording(event)
            value.stringValue = pending?.label ?? "请使用功能键或带 ⌃、⌥、⌘⇧ 的组合"
            save.isEnabled = pending != nil
            return nil
        }
        NSApp.activate(ignoringOtherApps: true)
        let result = alert.runModal()
        if let monitor { NSEvent.removeMonitor(monitor) }
        let candidate = result == .alertThirdButtonReturn ? CaptureShortcut.defaultValue :
            (result == .alertFirstButtonReturn ? pending : nil)
        guard let candidate else { return }
        guard register(candidate) else {
            let message = hotKey != nil ? "已保留原来的快捷键，请试试其他组合。" : "请选择其他组合。"
            showMessage("\(candidate.label) 无法注册", message)
            return
        }
        shortcut = candidate
        if let data = try? JSONEncoder().encode(candidate) {
            UserDefaults.standard.set(data, forKey: CaptureShortcut.preferencesKey)
        }
        updateMenu()
    }

    @objc private func startCapture() { capture() }

    func capture() {
        guard !capturing, !editingShortcut, overlay == nil,
              let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main,
              let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return }
        capturing = true
        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
            showMessage("需要屏幕录制权限", "请在「系统设置 → 隐私与安全性 → 屏幕与系统音频录制」中启用「Grab」，然后重新打开应用。")
            capturing = false
            return
        }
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

    func pixelRect(for selection: CGRect) -> CGRect {
        let sx = CGFloat(source.width) / bounds.width
        let sy = CGFloat(source.height) / bounds.height
        let pixels = CGRect(x: selection.minX * sx, y: selection.minY * sy,
                            width: selection.width * sx, height: selection.height * sy).integral
        return pixels.intersection(CGRect(x: 0, y: 0, width: source.width, height: source.height))
    }

    static func cornerRadius(for selection: CGRect) -> CGFloat {
        min(5, selection.width / 2, selection.height / 2)
    }

    func render(selection: CGRect, marks: [Mark], roundedCorners: Bool = true) -> CGImage? {
        let crop = pixelRect(for: selection)
        guard !crop.isEmpty, let base = source.cropping(to: crop) else { return nil }
        if marks.isEmpty, !roundedCorners { return base }
        let sx = CGFloat(source.width) / bounds.width
        let sy = CGFloat(source.height) / bounds.height
        guard let context = CGContext(data: nil, width: base.width, height: base.height,
                                      bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let imageBounds = CGRect(x: 0, y: 0, width: base.width, height: base.height)
        if roundedCorners {
            let radius = Self.cornerRadius(for: selection)
            let boundary = CGPath(roundedRect: imageBounds, cornerWidth: radius * sx,
                                  cornerHeight: radius * sy, transform: nil)
            context.addPath(boundary)
            context.clip()
        }
        context.draw(base, in: imageBounds)
        if marks.isEmpty { return context.makeImage() }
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

struct SelectionHandle {
    let x: CGFloat
    let y: CGFloat

    static let all = [
        SelectionHandle(x: -1, y: -1), SelectionHandle(x: 1, y: -1),
        SelectionHandle(x: -1, y: 1), SelectionHandle(x: 1, y: 1),
        SelectionHandle(x: 0, y: -1), SelectionHandle(x: 0, y: 1),
        SelectionHandle(x: -1, y: 0), SelectionHandle(x: 1, y: 0)
    ]

    var isCorner: Bool { x != 0 && y != 0 }

    func hitArea(in rect: CGRect) -> CGRect {
        let edgeX = rect.midX + x * rect.width / 2
        let edgeY = rect.midY + y * rect.height / 2
        let halfWidth = x == 0 ? rect.width / 2 : min(6, rect.width / 3)
        let halfHeight = y == 0 ? rect.height / 2 : min(6, rect.height / 3)
        return CGRect(x: edgeX - halfWidth, y: edgeY - halfHeight,
                      width: 2 * halfWidth, height: 2 * halfHeight)
    }

    func resize(_ rect: CGRect, by offset: CGPoint, inside bounds: CGRect) -> CGRect {
        let minimum = CGFloat(4)
        let left = x < 0 ? max(bounds.minX, min(rect.maxX - minimum, rect.minX + offset.x)) : rect.minX
        let right = x > 0 ? min(bounds.maxX, max(rect.minX + minimum, rect.maxX + offset.x)) : rect.maxX
        let top = y < 0 ? max(bounds.minY, min(rect.maxY - minimum, rect.minY + offset.y)) : rect.minY
        let bottom = y > 0 ? min(bounds.maxY, max(rect.minY + minimum, rect.maxY + offset.y)) : rect.maxY
        return CGRect(x: left, y: top, width: right - left, height: bottom - top)
    }
}

final class DimensionsReadout: NSVisualEffectView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

@MainActor final class Editor: NSView {
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    var finish: (() -> Void)?
    private let capture: CaptureImage
    private let bar = NSView()
    private let material = NSVisualEffectView()
    private let controls = NSStackView()
    private let dimensions = DimensionsReadout()
    private weak var undoButton: NSButton?
    private let measure = NSTextField(labelWithString: "")
    private var toolButtons: [NSButton] = []
    private var selection = CGRect.zero
    private var anchor: CGPoint?
    private enum SelectionDrag {
        case move
        case resize(SelectionHandle)
    }
    private var selectionDrag: SelectionDrag?
    private var startingSelection = CGRect.zero
    private static let selectionBlue = NSColor(srgbRed: 0.02, green: 0.37, blue: 1, alpha: 1)
    private static let guide = NSColor(srgbRed: 0.72, green: 0.77, blue: 1.0, alpha: 1)
    private static let ink = NSColor(srgbRed: 0.09, green: 0.10, blue: 0.13, alpha: 1)
    private static let toolbarText = NSColor(srgbRed: 0.89, green: 0.90, blue: 0.93, alpha: 1)
    private var tool: Tool?
    private var color = NSColor.systemRed
    private var marks: [Mark] = []
    private var draft: Mark?
    private var busy = false
    private var hasSelection: Bool { selection.width >= 4 && selection.height >= 4 }
    private var canExport: Bool { hasSelection && !busy && anchor == nil && draft == nil }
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
        bar.layer?.shadowOpacity = 0.24
        bar.layer?.shadowRadius = 11
        bar.layer?.shadowOffset = CGSize(width: 0, height: -4)
        configureMaterial(material, radius: 14)
        material.autoresizingMask = [.width, .height]
        bar.addSubview(material)
        controls.spacing = 3
        controls.alignment = .centerY
        controls.edgeInsets = NSEdgeInsets(top: 6, left: 7, bottom: 6, right: 7)
        controls.autoresizingMask = [.width, .height]
        material.addSubview(controls)
        for tool in Tool.allCases {
            let button = addButton(tool.label, icon: tool.icon, action: #selector(pickTool(_:)))
            button.tag = tool.rawValue
            toolButtons.append(button)
        }
        addButton("颜色", icon: "circle.inset.filled", action: #selector(pickColor(_:))).contentTintColor = color
        addDivider()
        undoButton = addButton("撤销 ⌘Z", icon: "arrow.uturn.backward", action: #selector(undoMark))
        addButton("重选", icon: "viewfinder", action: #selector(reset))
        addButton("识别文字", icon: "text.viewfinder", action: #selector(recognize))
        addDivider()
        addButton("取消 Esc", icon: "xmark", action: #selector(cancel))
        addButton("保存 PNG · ⌘S", action: #selector(save), caption: "保存")
        addButton("复制到剪贴板 · Return / ⌘C", action: #selector(copyImage), caption: "复制", prominent: true)
        addSubview(bar)

        configureMaterial(dimensions, radius: 8)
        measure.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        measure.textColor = Self.toolbarText
        measure.alignment = .center
        dimensions.addSubview(measure)
        addSubview(dimensions)
        placeControls()
    }

    private func configureMaterial(_ view: NSVisualEffectView, radius: CGFloat) {
        view.material = .hudWindow
        view.appearance = NSAppearance(named: .darkAqua)
        view.blendingMode = .withinWindow
        view.state = .active
        view.wantsLayer = true
        view.layer?.cornerRadius = radius
        view.layer?.masksToBounds = true
        view.layer?.borderWidth = 0.5
        view.layer?.borderColor = NSColor.white.withAlphaComponent(0.23).cgColor
    }

    private func addDivider() {
        let divider = NSBox()
        divider.boxType = .separator
        divider.widthAnchor.constraint(equalToConstant: 1).isActive = true
        divider.heightAnchor.constraint(equalToConstant: 17).isActive = true
        controls.addArrangedSubview(divider)
    }

    @discardableResult private func addButton(_ title: String, icon: String? = nil, action: Selector,
                                               caption: String? = nil, prominent: Bool = false) -> NSButton {
        let button = NSButton()
        if let icon {
            let symbol = NSImage(systemSymbolName: icon, accessibilityDescription: title)
            button.image = symbol?.withSymbolConfiguration(.init(pointSize: 15, weight: .medium))
            button.imagePosition = .imageOnly
        }
        let foreground = prominent ? Self.ink : Self.toolbarText
        if let caption {
            button.attributedTitle = NSAttributedString(string: caption, attributes: [
                .font: NSFont.systemFont(ofSize: 13, weight: prominent ? .semibold : .medium),
                .foregroundColor: foreground
            ])
        }
        button.contentTintColor = foreground
        button.isBordered = false
        button.wantsLayer = true
        button.layer?.cornerRadius = 9
        if prominent { button.layer?.backgroundColor = Self.toolbarText.cgColor }
        button.target = self
        button.action = action
        button.toolTip = title
        button.setAccessibilityLabel(title)
        button.widthAnchor.constraint(equalToConstant: caption == nil ? 30 : 54).isActive = true
        button.heightAnchor.constraint(equalToConstant: 32).isActive = true
        controls.addArrangedSubview(button)
        return button
    }

    private func placeControls() {
        dimensions.isHidden = !hasSelection
        undoButton?.isEnabled = !marks.isEmpty
        bar.isHidden = !hasSelection || anchor != nil
        if anchor == nil { window?.invalidateCursorRects(for: self) }
        if hasSelection {
            let pixels = capture.pixelRect(for: selection)
            measure.stringValue = "\(Int(pixels.width)) × \(Int(pixels.height))"
            let width = ceil(measure.fittingSize.width) + 18
            let y = selection.minY >= 36 ? selection.minY - 31 : selection.minY + 12
            dimensions.frame = CGRect(x: max(6, min(selection.minX, bounds.width - width - 6)),
                                      y: y, width: width, height: 23)
            measure.frame = CGRect(x: 0, y: 4, width: width, height: 15)
        }
        if !bar.isHidden {
            let size = controls.fittingSize
            let x = max(8, min(selection.midX - size.width / 2, bounds.width - size.width - 8))
            let below = selection.maxY + 12
            let above = selection.minY - size.height - 12
            let bottomLimit = bounds.height - size.height - 12
            let y = below <= bottomLimit ? below : (above >= 12 ? above : max(12, bottomLimit))
            bar.frame = CGRect(origin: CGPoint(x: x, y: y), size: size)
            material.frame = bar.bounds
            controls.frame = material.bounds
        }
        needsDisplay = true
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
        if !selection.isEmpty, anchor == nil {
            if tool == nil { addCursorRect(selection, cursor: .openHand) }
            for handle in SelectionHandle.all.reversed() {
                let cursor: NSCursor = handle.isCorner ? .crosshair : (handle.x == 0 ? .resizeUpDown : .resizeLeftRight)
                addCursorRect(handle.hitArea(in: selection).intersection(bounds), cursor: cursor)
            }
        }
        if !bar.isHidden { addCursorRect(bar.frame, cursor: .arrow) }
    }

    override func draw(_ dirtyRect: NSRect) {
        capture.preview.draw(in: bounds, from: .zero, operation: .copy, fraction: 1, respectFlipped: true, hints: nil)
        let radius = CaptureImage.cornerRadius(for: selection)
        let cutout = NSBezierPath(roundedRect: selection, xRadius: radius, yRadius: radius)
        let shade = NSBezierPath(rect: bounds)
        shade.append(cutout)
        shade.windingRule = .evenOdd
        NSColor.black.withAlphaComponent(0.32).setFill()
        shade.fill()
        if !selection.isEmpty {
            NSGraphicsContext.saveGraphicsState()
            cutout.addClip()
            if anchor == nil || selectionDrag != nil {
                for mark in marks { mark.draw(mosaic: capture.mosaic, screenBounds: bounds) }
            }
            draft?.draw(mosaic: capture.mosaic, screenBounds: bounds)
            NSGraphicsContext.restoreGraphicsState()
            if hasSelection {
                let outline = selection.insetBy(dx: 1, dy: 1)
                let border = NSBezierPath(roundedRect: outline, xRadius: radius - 1, yRadius: radius - 1)
                Self.selectionBlue.setStroke()
                border.lineWidth = 2
                border.stroke()
            }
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
        if !selection.isEmpty, let handle = SelectionHandle.all.first(where: { $0.hitArea(in: selection).contains(point) }) {
            startingSelection = selection
            selectionDrag = .resize(handle)
            anchor = point
        } else if selection.contains(point), event.clickCount == 2, tool == nil {
            copyImage()
        } else if let tool, selection.contains(point) {
            if tool == .text { enterText(at: point) }
            else { draft = Mark(tool: tool, color: color, points: [point, point]) }
        } else if selection.contains(point) {
            startingSelection = selection
            selectionDrag = .move
            anchor = point
            NSCursor.closedHand.set()
        } else {
            startingSelection = selection
            anchor = point
        }
    }

    override func mouseDragged(with event: NSEvent) {
        if let anchor {
            let point = location(event, within: bounds)
            let delta = CGPoint(x: point.x - anchor.x, y: point.y - anchor.y)
            switch selectionDrag {
            case .resize(let handle):
                selection = handle.resize(startingSelection, by: delta, inside: bounds)
            case .move:
                let x = max(bounds.minX, min(bounds.maxX - startingSelection.width, startingSelection.minX + delta.x))
                let y = max(bounds.minY, min(bounds.maxY - startingSelection.height, startingSelection.minY + delta.y))
                let shift = CGPoint(x: x - selection.minX, y: y - selection.minY)
                selection.origin = CGPoint(x: x, y: y)
                for index in marks.indices {
                    marks[index].points = marks[index].points.map { CGPoint(x: $0.x + shift.x, y: $0.y + shift.y) }
                }
            case nil:
                selection = CGRect(x: min(anchor.x, point.x), y: min(anchor.y, point.y),
                                   width: abs(delta.x), height: abs(delta.y))
            }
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
        if anchor != nil, selectionDrag == nil {
            if hasSelection {
                marks.removeAll()
                tool = nil
                updateTools()
            } else {
                selection = startingSelection
            }
        }
        anchor = nil
        selectionDrag = nil
        if let draft, let first = draft.points.first,
           draft.points.contains(where: { hypot($0.x - first.x, $0.y - first.y) > 1 }) {
            marks.append(draft)
        }
        draft = nil
        placeControls()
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
        window?.invalidateCursorRects(for: self)
    }

    private func updateTools() {
        for button in toolButtons {
            let selected = button.tag == tool?.rawValue
            button.contentTintColor = selected ? Self.guide : Self.toolbarText
            button.layer?.backgroundColor = selected ? Self.guide.withAlphaComponent(0.22).cgColor : nil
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
        anchor = nil
        selectionDrag = nil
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
        guard canExport, let png = pngData() else { return }
        let board = NSPasteboard.general
        board.clearContents()
        if board.setData(png, forType: .png) { finish?() }
        else { showMessage("无法复制到剪贴板") }
    }

    @objc private func save() {
        guard canExport, let window, let png = pngData() else { return }
        busy = true
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        let stamp = Date.now.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false).timeSeparator(.omitted).timeZone(separator: .omitted))
        panel.nameFieldStringValue = "Grab-\(stamp).png"
        panel.canCreateDirectories = true
        panel.beginSheetModal(for: window) { [weak self] response in
            guard let self else { return }
            self.busy = false
            window.makeFirstResponder(self)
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
        guard canExport, let image = capture.render(selection: selection, marks: marks, roundedCorners: false) else { return }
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
