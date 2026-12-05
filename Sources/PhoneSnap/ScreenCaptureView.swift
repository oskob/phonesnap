import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class Workspace: ObservableObject {
    enum Mode: String, CaseIterable { case camera = "Kamera", screen = "Skärm" }
    @Published var mode: Mode = .camera
}

struct WorkspaceView: View {
    @ObservedObject var workspace: Workspace
    @ObservedObject var capture: Capture
    @ObservedObject var screen: ScreenRecorder
    var body: some View {
        VStack(spacing:0) {
            Picker("Läge",selection:$workspace.mode) {
                ForEach(Workspace.Mode.allCases,id:\.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented).frame(width:240).padding(.top,12)
                .disabled(capture.busy || screen.active)
            ZStack {
                // Preserve the camera preview's identity across mode changes, too.
                ContentView(capture:capture)
                    .opacity(workspace.mode == .camera ? 1 : 0)
                    .allowsHitTesting(workspace.mode == .camera)
                    .disabled(workspace.mode != .camera)
                    .accessibilityHidden(workspace.mode != .camera)
                if workspace.mode == .screen { ScreenCaptureView(recorder:screen) }
            }
        }.background(Color(red:0.075,green:0.085,blue:0.10)).preferredColorScheme(.dark)
        .onChange(of:workspace.mode) {
            if workspace.mode == .camera { capture.start() } else { capture.stop() }
        }
    }
}

struct ScreenCaptureView: View {
    @ObservedObject var recorder: ScreenRecorder
    @State private var notice = ""
    var body: some View {
        VStack(spacing:0) {
            HStack(spacing:12) {
                Image(systemName:"rectangle.dashed.badge.record").font(.system(size:26)).foregroundStyle(.mint)
                VStack(alignment:.leading,spacing:3) {
                    Text("Spela in skärmen").font(.system(size:19,weight:.semibold,design:.rounded))
                    Text("Ett område. Bild och ljud. En färdig fil.").font(.system(size:11)).foregroundStyle(.secondary)
                }
                Spacer()
                if recorder.video == nil {
                    Toggle("Systemljud",isOn:$recorder.systemAudio).toggleStyle(.button)
                    Toggle("Mikrofon",isOn:$recorder.microphone).toggleStyle(.button)
                } else { Label("VIDEO",systemImage:"film").font(.caption.bold()).foregroundStyle(.secondary) }
            }.padding(22).disabled(recorder.active)
            ZStack {
                Color.black
                if let url = recorder.video { MoviePreview(url:url).id(url) }
                else {
                    VStack(spacing:18) {
                        Image(systemName:"record.circle").font(.system(size:58,weight:.ultraLight)).foregroundStyle(.mint)
                        Text(recorder.active ? "Inspelning förbereds eller pågår" : "Visa precis det du vill").font(.title2.weight(.semibold))
                        Text(recorder.message).multilineTextAlignment(.center).foregroundStyle(.secondary).frame(maxWidth:520)
                        if recorder.permissionRequired {
                            Button("Öppna Systeminställningar") {
                                if let url = URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") { NSWorkspace.shared.open(url) }
                            }
                        }
                        if !recorder.active {
                            Text("Dra ut ett område på valfri skärm. Inspelningen börjar efter tre sekunder.").multilineTextAlignment(.center).font(.callout).foregroundStyle(.secondary).frame(maxWidth:430)
                        }
                    }.padding(32)
                }
            }.clipShape(RoundedRectangle(cornerRadius:14)).padding(.horizontal,18)
            HStack(spacing:14) {
                if let url = recorder.video {
                    Button("Ny inspelning") { recorder.retake(); notice = "" }
                    Button("Visa i Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                    Spacer()
                    Text(notice).font(.caption).foregroundStyle(.mint)
                    Button("Spara som…") { save(url) }.keyboardShortcut("s",modifiers:.command)
                    Button("Copy to Clipboard") {
                        NSPasteboard.general.clearContents()
                        notice = NSPasteboard.general.writeObjects([url as NSURL]) ? "Video kopierad" : "Kunde inte kopiera"
                    }.keyboardShortcut("c",modifiers:.command).buttonStyle(.borderedProminent).tint(.mint).foregroundStyle(.black)
                } else {
                    VStack(alignment:.leading,spacing:5) {
                        Text("MP4 · 30 bilder/s").font(.headline)
                        Text("⌘⇧2 eller Stopp avslutar inspelningen").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if recorder.phase == .recording { Button("Stoppa inspelning") { recorder.stop() } }
                    else if recorder.phase == .selecting || recorder.phase == .countdown { Button("Avbryt") { recorder.cancel() } }
                    else {
                        Button { recorder.selectRegion() } label: { Label("Välj område",systemImage:"viewfinder") }
                            .buttonStyle(.borderedProminent).tint(.mint).foregroundStyle(.black).disabled(recorder.active)
                    }
                }
            }.padding(22)
        }.frame(minWidth:780,minHeight:560).background(Color(red:0.075,green:0.085,blue:0.10))
    }
    private func save(_ source: URL) {
        let panel = NSSavePanel(); panel.allowedContentTypes = [.mpeg4Movie]
        let formatter = DateFormatter(); formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        panel.nameFieldStringValue = "PhoneSnap Screen \(formatter.string(from:Date())).mp4"
        guard let window = NSApp.keyWindow else { return }
        panel.beginSheetModal(for:window) { response in
            guard response == .OK, let url = panel.url else { return }
            Task {
                do {
                    try await Task.detached(priority:.userInitiated) {
                        if source.standardizedFileURL != url.standardizedFileURL {
                            try Data(contentsOf:source,options:.mappedIfSafe).write(to:url,options:.atomic)
                        }
                    }.value
                    notice = "Sparad"
                } catch { notice = "Kunde inte spara: \(error.localizedDescription)" }
            }
        }
    }
}
