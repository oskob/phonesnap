import AppKit
import SwiftUI
import Carbon

@main
struct PhoneSnapApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    var body: some Scene { Settings { EmptyView() } }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let capture = Capture()
    let workspace = Workspace()
    let screenRecorder = ScreenRecorder()
    private var window: NSWindow!
    private var status: NSStatusItem!
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private var keyboard: Any?
    private var pending: DispatchWorkItem?
    private var spaceDown = false
    private var holding = false
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        window = NSWindow(contentRect:NSRect(x:0,y:0,width:1000,height:720),styleMask:[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
        window.title = "PhoneSnap"; window.titlebarAppearsTransparent = true
        window.minSize = NSSize(width:780,height:590); window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView:WorkspaceView(workspace:workspace,capture:capture,screen:screenRecorder)); window.delegate = self; window.center()
        screenRecorder.hideWindow = { [weak self] in self?.window.orderOut(nil) }
        screenRecorder.showWindow = { [weak self] in self?.show() }
        status = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName:"camera.viewfinder",accessibilityDescription:"PhoneSnap")
        let menu = NSMenu()
        menu.addItem(withTitle:"Öppna PhoneSnap   ⌘⇧2",action:#selector(show),keyEquivalent:"").target = self
        menu.addItem(withTitle:"Stoppa skärminspelning",action:#selector(stopScreenRecording),keyEquivalent:"").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle:"Avsluta PhoneSnap",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        status.menu = menu
        var event = EventTypeSpec(eventClass:OSType(kEventClassKeyboard),eventKind:UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, pointer in
            guard let pointer else { return OSStatus(eventNotHandledErr) }
            let app = Unmanaged<AppDelegate>.fromOpaque(pointer).takeUnretainedValue()
            DispatchQueue.main.async { app.handleShortcut() }
            return noErr
        },1,&event,Unmanaged.passUnretained(self).toOpaque(),&handler)
        let result = RegisterEventHotKey(UInt32(kVK_ANSI_2),UInt32(cmdKey | shiftKey),EventHotKeyID(signature:0x50534E50,id:1),GetApplicationEventTarget(),0,&hotKey)
        if result != noErr {
            let alert = NSAlert(); alert.messageText = "Kortkommandot ⌘⇧2 kunde inte registreras"; alert.informativeText = "En annan app kan använda det. PhoneSnap går fortfarande att öppna från menyraden."; alert.runModal()
        }
        keyboard = NSEvent.addLocalMonitorForEvents(matching:[.keyDown,.keyUp]) { [weak self] event in
            guard let self, event.window === self.window, self.window.attachedSheet == nil else { return event }
            guard self.workspace.mode == .camera else {
                if event.keyCode == 53, event.type == .keyDown, self.screenRecorder.phase == .recording { self.screenRecorder.stop(); return nil }
                return event
            }
            if event.keyCode == 53 {
                self.cancelPress()
                if self.capture.recording { self.capture.endVideo() } else { self.window.performClose(nil) }
                return nil
            }
            guard event.keyCode == 49, event.modifierFlags.intersection([.command,.control,.option]).isEmpty, self.capture.image == nil, self.capture.video == nil else { return event }
            if event.type == .keyDown {
                guard !event.isARepeat, !self.spaceDown, self.capture.ready, !self.capture.busy else { return nil }
                self.spaceDown = true
                let task = DispatchWorkItem { [weak self] in
                    guard let self, self.spaceDown else { return }
                    self.holding = true; self.capture.beginVideo()
                }
                self.pending = task; DispatchQueue.main.asyncAfter(deadline:.now()+0.28,execute:task)
            } else if self.spaceDown {
                self.pending?.cancel(); self.pending = nil; self.spaceDown = false
                if self.holding { self.holding = false; self.capture.endVideo() } else { self.capture.snap() }
            }
            return nil
        }
        if CommandLine.arguments.contains("--demo") {
            let image = NSImage(size:NSSize(width:1200,height:800))
            image.lockFocus()
            NSGradient(starting:NSColor(calibratedRed:0.08,green:0.35,blue:0.38,alpha:1),ending:NSColor(calibratedRed:0.65,green:0.82,blue:0.55,alpha:1))?.draw(in:NSRect(x:0,y:0,width:1200,height:800),angle:35)
            let attrs: [NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:80,weight:.bold),.foregroundColor:NSColor.white]
            ("PhoneSnap" as NSString).draw(at:NSPoint(x:100,y:360),withAttributes:attrs)
            image.unlockFocus(); capture.image = image
        }
        show()
    }
    @objc func show() {
        NSApp.activate(ignoringOtherApps:true); window.makeKeyAndOrderFront(nil)
        if workspace.mode == .camera { capture.start() }
    }
    @objc func stopScreenRecording() { screenRecorder.stop() }
    private func handleShortcut() {
        if screenRecorder.phase == .recording { screenRecorder.stop() }
        else if screenRecorder.phase == .countdown || screenRecorder.phase == .selecting { screenRecorder.cancel() }
        else { show() }
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if screenRecorder.active {
            show()
            let alert = NSAlert()
            alert.messageText = "Avsluta inspelningen först"
            alert.informativeText = "Tryck Stopp och vänta tills videofilen är klar innan du avslutar PhoneSnap."
            alert.runModal()
            return .terminateCancel
        }
        return .terminateNow
    }
    private func cancelPress() {
        pending?.cancel(); pending = nil; spaceDown = false
        if holding { holding = false; capture.endVideo() }
    }
    func windowDidResignKey(_ notification: Notification) { cancelPress() }
    func windowWillClose(_ notification: Notification) { cancelPress(); capture.stop() }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationShouldHandleReopen(_ sender: NSApplication,hasVisibleWindows flag: Bool) -> Bool { show(); return true }
    func applicationWillTerminate(_ notification: Notification) {
        cancelPress(); capture.stop()
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let handler { RemoveEventHandler(handler) }
        if let keyboard { NSEvent.removeMonitor(keyboard) }
    }
}
