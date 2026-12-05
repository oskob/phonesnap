import AppKit
import AVFoundation
import CoreImage

/// Retains just one video frame. No image conversion is done during normal streaming.
/// This output is independent of the full-resolution photo used for export.
final class PreviewFrames: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let output = AVCaptureVideoDataOutput()
    private let deliveryQueue = DispatchQueue(label: "PhoneSnap.previewFrames", qos: .userInitiated)
    private let lock = NSLock()
    private var latest: CVPixelBuffer?
    private let context = CIContext(options: [.cacheIntermediates: false])

    override init() {
        super.init()
        output.alwaysDiscardsLateVideoFrames = true
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        output.setSampleBufferDelegate(self, queue: deliveryQueue)
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lock.lock()
        latest = buffer
        lock.unlock()
    }

    func clear() {
        lock.lock()
        latest = nil
        lock.unlock()
    }

    func snapshot() -> NSImage? {
        lock.lock()
        let buffer = latest
        lock.unlock()
        guard let buffer else { return nil }
        let source = CIImage(cvPixelBuffer: buffer)
        // A preview-sized freeze is sufficient; the real photo replaces it on delivery.
        let scale = min(1, 1280 / max(source.extent.width, source.extent.height))
        let preview = source.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let cg = context.createCGImage(preview, from: preview.extent) else { return nil }
        return NSImage(cgImage: cg, size: CGSize(width: cg.width, height: cg.height))
    }
}
