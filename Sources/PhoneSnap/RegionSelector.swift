import AppKit

struct ScreenRegion {
    let displayID: CGDirectDisplayID
    /// Top-left origin, in display-local points (not pixels).
    let rect: CGRect
    let scale: CGFloat
    var pixelSize: CGSize { Self.pixelSize(rect: rect, scale: scale) }
    static func pixelSize(rect: CGRect, scale: CGFloat) -> CGSize {
        // H.264 needs even dimensions. Bound large Retina selections to 4K.
        let factor = min(scale, 3840 / max(rect.width, rect.height))
        return CGSize(width: max(2, floor(rect.width * factor / 2) * 2), height: max(2, floor(rect.height * factor / 2) * 2))
    }
}

@MainActor
final class RegionSelector {
    private var windows: [NSWindow] = []
    private var completion: ((ScreenRegion?) -> Void)?
    func begin(_ completion: @escaping (ScreenRegion?) -> Void) {
        self.completion = completion
        for screen in NSScreen.screens {
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32 else { continue }
            let window = SelectionWindow(contentRect:screen.frame, styleMask:.borderless, backing:.buffered, defer:false)
            window.isOpaque = false; window.backgroundColor = .clear
            window.level = .screenSaver; window.isReleasedWhenClosed = false
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            let view = SelectionView(frame:CGRect(origin:.zero,size:screen.frame.size))
            view.done = { [weak self] rect in
                self?.finish(rect.map { ScreenRegion(displayID:id, rect:$0, scale:screen.backingScaleFactor) })
            }
            window.contentView = view; windows.append(window)
            window.makeKeyAndOrderFront(nil); window.makeFirstResponder(view)
        }
        NSCursor.crosshair.push()
    }
    func cancel() { finish(nil) }
    private func finish(_ result: ScreenRegion?) {
        guard let completion else { return }
        self.completion = nil
        windows.forEach { $0.orderOut(nil) }; windows.removeAll()
        NSCursor.pop()
        completion(result)
    }
}
private final class SelectionWindow: NSWindow {
    override var canBecomeKey: Bool { true }
}
private final class SelectionView: NSView {
    var done: ((CGRect?) -> Void)?
    private var start: CGPoint?
    private var selection: CGRect?
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func resetCursorRects() { addCursorRect(bounds,cursor:.crosshair) }
    override func draw(_ dirtyRect: NSRect) {
        let shade = NSBezierPath(rect:bounds)
        if let selection { shade.appendRect(selection); shade.windingRule = .evenOdd }
        NSColor.black.withAlphaComponent(0.42).setFill(); shade.fill()
        if let selection {
            NSColor.systemMint.setStroke()
            let border = NSBezierPath(rect:selection); border.lineWidth = 2; border.stroke()
        }
        let text = selection.map { "\(Int($0.width)) × \(Int($0.height)) · Släpp för att välja · Esc avbryter" } ?? "Dra för att välja området du vill spela in · Esc avbryter"
        (text as NSString).draw(at:CGPoint(x:32,y:32),withAttributes:[.font:NSFont.systemFont(ofSize:20,weight:.semibold),.foregroundColor:NSColor.white])
    }
    override func mouseDown(with event: NSEvent) { window?.makeKey(); start = convert(event.locationInWindow,from:nil) }
    override func mouseDragged(with event: NSEvent) {
        guard let start else { return }
        selection = CropGeometry.selection(from:start,to:convert(event.locationInWindow,from:nil),within:bounds)
        needsDisplay = true
    }
    override func mouseUp(with event: NSEvent) {
        mouseDragged(with:event)
        guard let selection, selection.width >= 32, selection.height >= 32 else { return }
        done?(selection)
    }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { done?(nil) } else { super.keyDown(with:event) }
    }
}
