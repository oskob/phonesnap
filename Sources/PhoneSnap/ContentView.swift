import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @ObservedObject var capture: Capture
    @State private var crop: CGRect?
    @State private var notice = ""
    private var reviewing: Bool { capture.image != nil || capture.video != nil }
    var body: some View {
        VStack(spacing:0) {
            HStack(spacing:12) {
                Image(systemName:"viewfinder").font(.system(size:26,weight:.medium)).foregroundStyle(.mint)
                VStack(alignment:.leading,spacing:3) {
                    Text("PhoneSnap").font(.system(size:19,weight:.semibold,design:.rounded))
                    Text(reviewing ? "Din tagning, redo att dela." : "Från din iPhone. Rakt in i ditt arbetsflöde.").font(.system(size:11)).foregroundStyle(.secondary)
                }
                Spacer()
                if !reviewing {
                    Picker("Kamera", selection:$capture.selected) {
                        if capture.cameras.isEmpty { Text("Ingen kamera").tag("") }
                        ForEach(capture.cameras,id:\.uniqueID) { camera in Text(camera.localizedName).tag(camera.uniqueID) }
                    }.labelsHidden().frame(maxWidth:240).disabled(capture.busy)
                    Toggle(isOn:Binding(get:{capture.microphone},set:{capture.setMicrophone($0)})) { Image(systemName:capture.microphone ? "mic.fill" : "mic.slash") }.toggleStyle(.button).help("Ljud i videoinspelning").disabled(capture.busy)
                } else {
                    Label(capture.image != nil ? "FOTO" : "VIDEO",systemImage:capture.image != nil ? "photo" : "film").font(.system(size:11,weight:.bold)).foregroundStyle(.secondary)
                }
            }.padding(22)
            ZStack {
                Color.black
                // Keep the preview layer attached for the window's lifetime. Removing it
                // while stopRunning waits for the main thread deadlocks AVFoundation.
                CameraPreview(session:capture.session)
                    .opacity(reviewing ? 0 : 1)
                    .allowsHitTesting(!reviewing)
                    .accessibilityHidden(reviewing)
                if let frozen = capture.frozenPreview, !reviewing {
                    Color.black
                    Image(nsImage:frozen).resizable().scaledToFit()
                        .accessibilityLabel("Bilden bearbetas")
                }
                if let image = capture.image {
                    CropPreview(image:image,crop:$crop)
                } else if let url = capture.video {
                    MoviePreview(url:url).id(url)
                } else {
                    if !capture.ready {
                        VStack(spacing:18) {
                            Image(systemName:"iphone.gen3.radiowaves.left.and.right").font(.system(size:48,weight:.ultraLight)).foregroundStyle(.mint)
                            Text("Redo när du är").font(.title2.weight(.semibold))
                            Text(capture.message).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth:430)
                            Button("Anslut igen") { capture.start() }.buttonStyle(.bordered)
                        }.padding(32)
                    }
                    if capture.recording {
                        VStack { HStack { Circle().fill(.red).frame(width:9,height:9); Text("SPELAR IN").font(.system(size:12,weight:.bold)); TimelineView(.periodic(from:.now,by:1)) { _ in Text("Släpp mellanslag för att avsluta").font(.system(size:12)) }; Spacer() }.padding(16).background(.black.opacity(0.65)); Spacer() }
                    }
                }
            }.clipShape(RoundedRectangle(cornerRadius:14)).padding(.horizontal,18)
            HStack(spacing:14) {
                if reviewing {
                    Button { crop = nil; notice = ""; capture.retake() } label: { Label("Ta om",systemImage:"arrow.counterclockwise") }.keyboardShortcut("r",modifiers:.command)
                    if capture.image != nil {
                        Text(crop == nil ? "Dra i bilden för att beskära" : "Beskärning vald").font(.system(size:12)).foregroundStyle(.secondary)
                        if crop != nil { Button("Återställ") { crop = nil } }
                    }
                    Spacer()
                    if !notice.isEmpty { Text(notice).font(.system(size:12)).foregroundStyle(.mint) }
                    Button("Spara som…",action:save).keyboardShortcut("s",modifiers:.command)
                    Button(action:copy) { Label("Copy to Clipboard",systemImage:"doc.on.doc") }.keyboardShortcut("c",modifiers:.command).buttonStyle(.borderedProminent).tint(.mint).foregroundStyle(.black)
                } else {
                    VStack(alignment:.leading,spacing:5) {
                        Text(capture.recording ? "Inspelning pågår" : (capture.busy ? "Bilden bearbetas…" : "Ett tryck. En bild.")).font(.system(size:14,weight:.semibold))
                        Text(capture.recording ? "Släpp för att förhandsgranska videon." : (capture.busy ? "Förhandsvisningen är fryst medan fotot blir klart." : "Tryck mellanslag för foto · håll inne för video")).font(.system(size:12)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if capture.busy && !capture.recording { ProgressView().controlSize(.small) }
                    Button { capture.snap() } label: { Image(systemName:"camera.fill").font(.system(size:22)).frame(width:48,height:34) }.buttonStyle(.borderedProminent).tint(.mint).foregroundStyle(.black).disabled(!capture.ready || capture.busy).help("Ta en bild")
                    Text("⌘ ⇧ 2").font(.system(size:12,weight:.medium,design:.monospaced)).foregroundStyle(.secondary).padding(8).background(.white.opacity(0.06),in:RoundedRectangle(cornerRadius:6)).help("Öppna PhoneSnap var du än är")
                }
            }.padding(22)
        }.frame(minWidth:780,minHeight:560).background(Color(red:0.075,green:0.085,blue:0.10)).preferredColorScheme(.dark)
        .onChange(of:capture.selected) { capture.configure() }
        .onChange(of:capture.image) { crop = nil; notice = "" }
    }
    private func outputImage() -> NSImage? {
        guard let image = capture.image else { return nil }
        guard let crop else { return image }
        guard let cg = image.cgImage(forProposedRect:nil,context:nil,hints:nil) else { return nil }
        let rect = CGRect(x:crop.minX * CGFloat(cg.width),y:crop.minY * CGFloat(cg.height),width:crop.width * CGFloat(cg.width),height:crop.height * CGFloat(cg.height)).integral.intersection(CGRect(x:0,y:0,width:cg.width,height:cg.height))
        guard let cropped = cg.cropping(to:rect) else { return nil }
        return NSImage(cgImage:cropped,size:NSSize(width:cropped.width,height:cropped.height))
    }
    private func png() -> Data? {
        guard let image = outputImage(), let data = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data:data) else { return nil }
        return bitmap.representation(using:.png,properties:[:])
    }
    private func copy() {
        let board = NSPasteboard.general
        if let video = capture.video {
            board.clearContents(); notice = board.writeObjects([video as NSURL]) ? "Video kopierad" : "Kunde inte kopiera"
        } else if let data = png() {
            board.clearContents(); notice = board.setData(data,forType:.png) ? "Bild kopierad" : "Kunde inte kopiera"
        } else { notice = "Kunde inte läsa bilden" }
    }
    private func save() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = capture.video == nil ? [.png] : [.quickTimeMovie]
        let stamp = DateFormatter(); stamp.dateFormat = "yyyy-MM-dd HH.mm.ss"
        panel.nameFieldStringValue = "PhoneSnap \(stamp.string(from:Date())).\(capture.video == nil ? "png" : "mov")"
        guard let window = NSApp.keyWindow else { return }
        panel.beginSheetModal(for:window) { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                if let source = capture.video {
                    if source.standardizedFileURL != url.standardizedFileURL {
                        let data = try Data(contentsOf:source,options:.mappedIfSafe); try data.write(to:url,options:.atomic)
                    }
                } else if let data = png() { try data.write(to:url,options:.atomic) }
                else { notice = "Kunde inte läsa bilden"; return }
                notice = "Sparad"
            } catch { notice = "Kunde inte spara: \(error.localizedDescription)" }
        }
    }
}
