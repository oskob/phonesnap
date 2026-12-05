import AppKit
import AVFoundation
import Combine

final class Capture: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate, AVCaptureFileOutputRecordingDelegate {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "PhoneSnap.camera")
    private let photo = AVCapturePhotoOutput()
    private let movie = AVCaptureMovieFileOutput()
    private let previewFrames = PreviewFrames()
    private var stopRequested = false
    private var wantsRunning = false
    @Published var cameras: [AVCaptureDevice] = []
    @Published var selected = ""
    @Published var ready = false
    @Published var recording = false
    @Published var busy = false
    @Published var message = "Ansluter till kameran…"
    @Published var frozenPreview: NSImage?
    @Published var image: NSImage?
    @Published var video: URL?
    @Published var microphone = false
    private var observers: [NSObjectProtocol] = []

    override init() {
        super.init()
        for name in [AVCaptureDevice.wasConnectedNotification, AVCaptureDevice.wasDisconnectedNotification] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.refresh() })
        }
        observers.append(NotificationCenter.default.addObserver(forName: .AVCaptureSessionRuntimeError, object: session, queue: .main) { [weak self] note in
            self?.ready = false
            self?.message = (note.userInfo?[AVCaptureSessionErrorKey] as? Error)?.localizedDescription ?? "Kameran kopplades från. Försök ansluta igen."
        })
    }
    func refresh() {
        cameras = AVCaptureDevice.DiscoverySession(deviceTypes: [.continuityCamera, .builtInWideAngleCamera, .external], mediaType: .video, position: .unspecified).devices
        if !cameras.contains(where: { $0.uniqueID == selected }) {
            selected = cameras.first(where: { $0.isContinuityCamera })?.uniqueID ?? cameras.first?.uniqueID ?? ""
            if wantsRunning { configure() }
        }
    }
    func start() {
        wantsRunning = true
        if image != nil || video != nil { return }
        AVCaptureDevice.requestAccess(for: .video) { [weak self] allowed in
            DispatchQueue.main.async {
                guard let self, self.wantsRunning else { return }
                guard allowed else { self.message = "Tillåt kamera i Systeminställningar → Integritet och säkerhet → Kamera."; return }
                self.refresh()
                self.configure()
            }
        }
    }
    func configure() {
        guard wantsRunning, !busy, !recording else { return }
        ready = false
        guard let device = cameras.first(where: { $0.uniqueID == selected }) else {
            message = "Ingen kamera hittades. Ha din iPhone nära, slå på Wi-Fi och Bluetooth och aktivera Kontinuitetskamera på iPhone. USB fungerar också."
            queue.async { self.session.stopRunning() }
            return
        }
        message = "Ansluter till \(device.localizedName)…"
        let useAudio = microphone
        queue.async {
            self.previewFrames.clear()
            self.session.beginConfiguration()
            self.session.inputs.forEach { self.session.removeInput($0) }
            do {
                let input = try AVCaptureDeviceInput(device: device)
                guard self.session.canAddInput(input) else { throw CaptureError.unavailable }
                self.session.addInput(input)
                self.session.sessionPreset = .high
                if !self.session.outputs.contains(self.photo), self.session.canAddOutput(self.photo) { self.session.addOutput(self.photo) }
                if !self.session.outputs.contains(self.movie), self.session.canAddOutput(self.movie) { self.session.addOutput(self.movie) }
                if !self.session.outputs.contains(self.previewFrames.output), self.session.canAddOutput(self.previewFrames.output) {
                    self.session.addOutput(self.previewFrames.output)
                }
                if useAudio, let mic = AVCaptureDevice.default(for: .audio), let audio = try? AVCaptureDeviceInput(device: mic), self.session.canAddInput(audio) { self.session.addInput(audio) }
                self.session.commitConfiguration()
                self.session.startRunning()
                let running = self.session.isRunning
                DispatchQueue.main.async { self.ready = self.wantsRunning && running; self.message = self.ready ? device.localizedName : "Kameran kunde inte starta." }
            } catch {
                self.session.commitConfiguration()
                DispatchQueue.main.async { self.message = error.localizedDescription }
            }
        }
    }
    func setMicrophone(_ value: Bool) {
        if !value { microphone = false; configure(); return }
        AVCaptureDevice.requestAccess(for: .audio) { allowed in
            DispatchQueue.main.async { self.microphone = allowed; if !allowed { self.message = "Mikrofonåtkomst nekad. Video spelas in utan ljud." }; self.configure() }
        }
    }
    func snap() {
        guard ready, !busy, image == nil, video == nil else { return }
        busy = true
        queue.async {
            guard self.photo.connection(with: .video)?.isActive == true else { self.fail("Kameran är inte redo för foto."); return }
            self.photo.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
        }
        // Queue the real shutter first, then freeze without delaying capture.
        frozenPreview = previewFrames.snapshot()
    }
    func beginVideo() {
        guard ready, !busy, image == nil, video == nil else { return }
        busy = true; recording = true
        queue.async {
            self.stopRequested = false
            guard self.movie.connection(with: .video)?.isActive == true else { self.fail("Kameran är inte redo för video."); return }
            let directory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("PhoneSnap", isDirectory: true)
            do { try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true) }
            catch { self.fail(error.localizedDescription); return }
            self.movie.startRecording(to: directory.appendingPathComponent(UUID().uuidString + ".mov"), recordingDelegate: self)
        }
    }
    func endVideo() {
        queue.async {
            self.stopRequested = true
            if self.movie.isRecording { self.movie.stopRecording() }
        }
    }
    func stop() {
        wantsRunning = false; ready = false
        queue.async {
            if self.movie.isRecording { self.stopRequested = true; self.movie.stopRecording() }
            self.session.stopRunning()
        }
    }
    func retake() { frozenPreview = nil; image = nil; video = nil; start() }
    private func fail(_ text: String) {
        DispatchQueue.main.async { self.frozenPreview = nil; self.busy = false; self.recording = false; self.ready = false; self.message = text }
    }
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard let data = photo.fileDataRepresentation(), let result = NSImage(data: data), error == nil else { fail(error?.localizedDescription ?? "Bilden kunde inte tas."); return }
        DispatchQueue.main.async { self.image = result; self.frozenPreview = nil; self.busy = false; self.stop() }
    }
    func fileOutput(_ output: AVCaptureFileOutput, didStartRecordingTo fileURL: URL, from connections: [AVCaptureConnection]) {
        queue.async { if self.stopRequested { self.movie.stopRecording() } }
    }
    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL, from connections: [AVCaptureConnection], error: Error?) {
        if let error = error as NSError?, !(error.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool ?? false) { fail(error.localizedDescription); return }
        DispatchQueue.main.async { self.video = outputFileURL; self.busy = false; self.recording = false; self.stop() }
    }
}
enum CaptureError: LocalizedError {
    case unavailable
    var errorDescription: String? { "Kameran är upptagen eller kunde inte anslutas." }
}
