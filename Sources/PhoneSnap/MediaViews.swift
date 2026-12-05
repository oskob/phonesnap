import SwiftUI
import AVKit

struct CameraPreview: NSViewRepresentable {
    let session: AVCaptureSession
    func makeNSView(context: Context) -> PreviewView { PreviewView(session: session) }
    func updateNSView(_ view: PreviewView, context: Context) {}
}
final class PreviewView: NSView {
    let preview: AVCaptureVideoPreviewLayer
    init(session: AVCaptureSession) {
        preview = AVCaptureVideoPreviewLayer(session: session)
        super.init(frame: .zero)
        wantsLayer = true
        preview.videoGravity = .resizeAspect
        layer?.addSublayer(preview)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layout() { super.layout(); preview.frame = bounds }
}

enum CropGeometry {
    static func fit(_ size: CGSize, in bounds: CGRect) -> CGRect {
        guard size.width > 0, size.height > 0 else { return .zero }
        let scale = min(bounds.width / size.width, bounds.height / size.height)
        let s = CGSize(width: size.width * scale, height: size.height * scale)
        return CGRect(x: bounds.midX - s.width / 2, y: bounds.midY - s.height / 2, width: s.width, height: s.height)
    }
    static func selection(from start: CGPoint, to end: CGPoint, within rect: CGRect) -> CGRect {
        let a = CGPoint(x: min(max(start.x, rect.minX), rect.maxX), y: min(max(start.y, rect.minY), rect.maxY))
        let b = CGPoint(x: min(max(end.x, rect.minX), rect.maxX), y: min(max(end.y, rect.minY), rect.maxY))
        return CGRect(x: min(a.x,b.x), y: min(a.y,b.y), width: abs(a.x-b.x), height: abs(a.y-b.y))
    }
}
struct CropPreview: NSViewRepresentable {
    let image: NSImage
    @Binding var crop: CGRect?
    func makeNSView(context: Context) -> CropView { let v = CropView(); v.image = image; v.changed = { crop = $0 }; return v }
    func updateNSView(_ view: CropView, context: Context) { view.image = image; view.normalized = crop; view.changed = { crop = $0 }; view.needsDisplay = true }
}
final class CropView: NSView {
    var image = NSImage()
    var normalized: CGRect?
    var changed: ((CGRect?) -> Void)?
    private var anchor: CGPoint?
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        let rect = CropGeometry.fit(image.size, in: bounds.insetBy(dx: 24, dy: 24))
        image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        if let n = normalized {
            let r = CGRect(x: rect.minX + n.minX * rect.width, y: rect.minY + n.minY * rect.height, width: n.width * rect.width, height: n.height * rect.height)
            let shade = NSBezierPath(rect: rect); shade.appendRect(r); shade.windingRule = .evenOdd
            NSColor.black.withAlphaComponent(0.55).setFill(); shade.fill()
            NSColor.white.setStroke(); let border = NSBezierPath(rect: r); border.lineWidth = 2; border.stroke()
            for p in [CGPoint(x:r.minX,y:r.minY), CGPoint(x:r.maxX,y:r.minY), CGPoint(x:r.minX,y:r.maxY), CGPoint(x:r.maxX,y:r.maxY)] {
                NSColor.white.setFill(); NSBezierPath(roundedRect: CGRect(x:p.x-4,y:p.y-4,width:8,height:8), xRadius:2,yRadius:2).fill()
            }
        }
    }
    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let rect = CropGeometry.fit(image.size, in: bounds.insetBy(dx:24,dy:24))
        if rect.contains(point) { anchor = point; normalized = nil; changed?(nil); needsDisplay = true }
    }
    override func mouseDragged(with event: NSEvent) {
        guard let anchor else { return }
        let rect = CropGeometry.fit(image.size, in: bounds.insetBy(dx:24,dy:24))
        let r = CropGeometry.selection(from:anchor,to:convert(event.locationInWindow,from:nil),within:rect)
        normalized = r.width > 3 && r.height > 3 ? CGRect(x:(r.minX-rect.minX)/rect.width,y:(r.minY-rect.minY)/rect.height,width:r.width/rect.width,height:r.height/rect.height) : nil
        changed?(normalized); needsDisplay = true
    }
    override func mouseUp(with event: NSEvent) { anchor = nil }
}
struct MoviePreview: NSViewRepresentable {
    let url: URL
    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView(); view.player = AVPlayer(url:url); view.controlsStyle = .floating; return view
    }
    func updateNSView(_ view: AVPlayerView, context: Context) {}
    static func dismantleNSView(_ view: AVPlayerView, coordinator: ()) { view.player?.pause(); view.player = nil }
}
