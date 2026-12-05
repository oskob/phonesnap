import AppKit
import AVFoundation
import ScreenCaptureKit
import SwiftUI

@MainActor
final class ScreenRecorder: NSObject, ObservableObject, SCStreamDelegate {
    enum Phase { case idle, selecting, countdown, starting, recording, stopping }
    @Published private(set) var phase: Phase = .idle
    @Published var systemAudio = true
    @Published var microphone = false
    @Published private(set) var permissionRequired = false
    @Published private(set) var video: URL?
    @Published private(set) var message = "Välj ett område på skärmen och spela in med ljud."
    @Published private(set) var countdown = 3
    @Published private(set) var startedAt = Date()
    var active: Bool { phase != .idle }
    var hideWindow: (() -> Void)?
    var showWindow: (() -> Void)?
    private let selector = RegionSelector()
    private var task: Task<Void, Never>?
    private var stream: SCStream?
    private var recordingOutput: AnyObject?
    private var destination: URL?
    private var panel: NSPanel?
    private var generation = UUID()

    func selectRegion() {
        guard !active else { return }
        guard #available(macOS 15.0, *) else { message = "Skärminspelning kräver macOS 15 eller senare."; return }
        permissionRequired = false
        phase = .selecting; message = "Förbereder skärminspelning…"
        let token = UUID(); generation = token
        task = Task { [self] in
            do {
                if microphone {
                    guard await AVCaptureDevice.requestAccess(for:.audio) else {
                        throw ScreenError.message("Tillåt mikrofonen i Systeminställningar, eller slå av mikrofonen och försök igen.")
                    }
                }
                // ScreenCaptureKit presents the system screen/audio permission request.
                let content = try await SCShareableContent.excludingDesktopWindows(false,onScreenWindowsOnly:true)
                guard !Task.isCancelled, generation == token else { return }
                hideWindow?()
                selector.begin { [weak self] region in
                    guard let self else { return }
                    guard let region else { self.cancel(); return }
                    self.prepare(region, content:content)
                }
            } catch { if generation == token { fail(error) } }
        }
    }
    @available(macOS 15.0, *)
    private func prepare(_ region: ScreenRegion, content: SCShareableContent) {
        guard let display = content.displays.first(where: { $0.displayID == region.displayID }) else {
            fail(ScreenError.message("Skärmen kopplades från. Välj ett område igen.")); return
        }
        phase = .countdown; countdown = 3
        showControls()
        let token = generation
        task = Task { [self] in
            do {
                for value in (1...3).reversed() {
                    countdown = value
                    try await Task.sleep(nanoseconds:1_000_000_000)
                }
                guard !Task.isCancelled, generation == token else { return }
                phase = .starting
                let directory = FileManager.default.urls(for:.cachesDirectory,in:.userDomainMask)[0].appendingPathComponent("PhoneSnap",isDirectory:true)
                try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
                let url = directory.appendingPathComponent("Screen-\(UUID().uuidString).mp4")
                let excluded = content.applications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier }
                let filter = SCContentFilter(display:display,excludingApplications:excluded,exceptingWindows:[])
                let config = SCStreamConfiguration()
                config.sourceRect = region.rect
                config.width = Int(region.pixelSize.width); config.height = Int(region.pixelSize.height)
                config.minimumFrameInterval = CMTime(value:1,timescale:30)
                config.showsCursor = true
                config.capturesAudio = systemAudio
                config.excludesCurrentProcessAudio = true
                config.captureMicrophone = microphone
                config.sampleRate = 48000; config.channelCount = 2
                let outputConfig = SCRecordingOutputConfiguration()
                outputConfig.outputURL = url; outputConfig.outputFileType = .mp4; outputConfig.videoCodecType = .h264
                let output = SCRecordingOutput(configuration:outputConfig,delegate:self)
                let stream = SCStream(filter:filter,configuration:config,delegate:self)
                try stream.addRecordingOutput(output)
                self.stream = stream; recordingOutput = output; destination = url
                try await stream.startCapture()
            } catch {
                if !Task.isCancelled, generation == token { fail(error) }
            }
        }
    }
    func stop() {
        guard phase == .recording else { return }
        phase = .stopping; message = "Slutför videofilen…"
        Task {
            do { try await stream?.stopCapture() }
            catch { fail(error) }
            // Only the recording delegate can confirm that the file is finalized.
        }
    }
    func cancel() {
        guard phase == .selecting || phase == .countdown else { return }
        generation = UUID(); task?.cancel(); phase = .idle
        selector.cancel(); closeControls(); message = "Inspelning avbruten."; showWindow?()
    }
    func retake() { video = nil; message = "Välj ett område på skärmen och spela in med ljud." }
    private func showControls() {
        let panel = NSPanel(contentRect:NSRect(x:0,y:0,width:340,height:82),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.isFloatingPanel = true; panel.level = .floating; panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView:ScreenRecordingControls(recorder:self))
        panel.backgroundColor = .clear; panel.isOpaque = false; panel.hasShadow = true
        if let screen = NSScreen.main { panel.setFrameOrigin(CGPoint(x:screen.visibleFrame.midX-170,y:screen.visibleFrame.minY+24)) }
        self.panel = panel; panel.orderFrontRegardless()
    }
    private func closeControls() { panel?.orderOut(nil); panel = nil }
    private func fail(_ error: Error) {
        task?.cancel()
        let oldStream = stream
        stream = nil; recordingOutput = nil
        if let oldStream { Task { try? await oldStream.stopCapture() } }
        phase = .idle; closeControls()
        let nsError = error as NSError
        permissionRequired = nsError.domain == SCStreamErrorDomain && nsError.code == SCStreamError.Code.userDeclined.rawValue
        message = permissionRequired
            ? "Tillåt PhoneSnap under Skärm- och systemljudinspelning i Systeminställningar → Integritet och säkerhet. Starta sedan om appen om macOS ber om det."
            : "Kunde inte spela in: \(error.localizedDescription)"
        showWindow?()
    }
    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        Task { @MainActor in
            guard self.stream === stream else { return }
            if (error as NSError).code == SCStreamError.Code.userStopped.rawValue {
                // The system sharing control can stop capture too. Await the file delegate.
                self.phase = .stopping
            } else { self.fail(error) }
        }
    }
}
@available(macOS 15.0, *)
extension ScreenRecorder: SCRecordingOutputDelegate {
    nonisolated func recordingOutputDidStartRecording(_ output: SCRecordingOutput) {
        Task { @MainActor in
            guard self.recordingOutput === output, self.phase == .starting else { return }
            self.startedAt = Date(); self.phase = .recording; self.message = "Skärminspelning pågår."
        }
    }
    nonisolated func recordingOutput(_ output: SCRecordingOutput, didFailWithError error: Error) {
        Task { @MainActor in
            guard self.recordingOutput === output else { return }
            self.fail(error)
        }
    }
    nonisolated func recordingOutputDidFinishRecording(_ output: SCRecordingOutput) {
        Task { @MainActor in
            guard self.recordingOutput === output, let url = self.destination else { return }
            self.video = url; self.phase = .idle; self.message = "Videon är klar."
            self.stream = nil; self.recordingOutput = nil; self.closeControls(); self.showWindow?()
        }
    }
}
private enum ScreenError: LocalizedError {
    case message(String)
    var errorDescription: String? { if case let .message(text) = self { return text }; return nil }
}
struct ScreenRecordingControls: View {
    @ObservedObject var recorder: ScreenRecorder
    var body: some View {
        HStack(spacing:14) {
            Circle().fill(recorder.phase == .recording ? .red : .mint).frame(width:10,height:10)
            VStack(alignment:.leading,spacing:4) {
                Text(recorder.phase == .countdown ? "Startar om \(recorder.countdown)…" : (recorder.phase == .recording ? "Spelar in skärmen" : "Bearbetar…")).font(.headline)
                if recorder.phase == .recording {
                    Text(recorder.startedAt,style:.timer).monospacedDigit()
                } else { Text("⌘⇧2 stoppar inspelningen").font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            Button(recorder.phase == .countdown ? "Avbryt" : "Stopp") {
                if recorder.phase == .countdown { recorder.cancel() } else { recorder.stop() }
            }.disabled(recorder.phase == .starting || recorder.phase == .stopping)
        }.padding(18).background(.regularMaterial,in:RoundedRectangle(cornerRadius:14)).preferredColorScheme(.dark)
    }
}
