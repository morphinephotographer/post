import SwiftUI
import AppKit
import PostWorkspace

@main struct PostApplication: App {
    @StateObject private var model=AppModel()
    @StateObject private var loginItem=LoginItemController()
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    var body: some Scene {
        WindowGroup("post.",id:"workspace") {
            LightWorkspaceView().environmentObject(model)
                .frame(width:440,height:470)
                .tint(Color.accent)
                .onAppear {delegate.model=model}
                .background(PostStatusItemBridge(model:model,loginItem:loginItem,delegate:delegate))
        }.windowStyle(.hiddenTitleBar).defaultSize(width:480,height:600).windowResizability(.contentSize)
            .commands { PostCommands(model:model) }
        Settings { SettingsView().environmentObject(model) }
        Window("Результаты сессии",id:"results") { PostSecondaryWindow(title:"Session results") { ResultsView() }.environmentObject(model) }
    }
}
@MainActor final class AppDelegate: NSObject,NSApplicationDelegate {
    weak var model:AppModel?
    let statusController=PostStatusItemController()
    private var terminating=false
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply {
        guard let model,model.hasActiveWorker else{return .terminateNow}
        guard !terminating else{return .terminateLater}
        terminating=true
        Task {
            await model.prepareForTermination()
            sender.reply(toApplicationShouldTerminate:true)
        }
        return .terminateLater
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        if let iconURL = Bundle.main.url(forResource: "PostIcon", withExtension: "icns"),
           let icon = NSImage(contentsOf: iconURL) {
            NSApp.applicationIconImage = icon
        }
        NSApp.setActivationPolicy(.regular);NSApp.activate(ignoringOtherApps:true)}
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication)->Bool {false}
}
struct PostCommands: Commands {
    @ObservedObject var model: AppModel
    @Environment(\.openWindow) var openWindow
    var body: some Commands {
        CommandGroup(replacing:.appTermination) {
            Button("Quit post.") {NSApp.terminate(nil)}.keyboardShortcut("q")
        }
        CommandGroup(replacing:.newItem) {Button("Добавить фотографии…",action:model.chooseFiles).keyboardShortcut("o")}
        CommandMenu("Режим") {
            ForEach(Array(PostWorkspace.PresentationMode.allCases.enumerated()),id:\.element) { i,mode in
                Button {model.changeMode(mode)} label: {if model.workspace.mode==mode {Label(mode.rawValue,systemImage:"checkmark")}else{Text(mode.rawValue)}}.keyboardShortcut(KeyEquivalent(Character("\(i+1)")),modifiers:[.command,.option])
            }
        }
        CommandMenu("Экспорт") {
            Button("Экспортировать очередь",action:model.exportPending).keyboardShortcut("e").disabled(model.waiting==0)
            Button("Отменить обработку",action:model.cancelAll).keyboardShortcut(".")
            Divider()
            Button("Результаты и ошибки сессии") {openWindow(id:"results")}
            Button("Очистить завершённые",action:model.clearFinished)
        }
    }
}
extension Color {
    static let accent=Color(red:0.91,green:0.30,blue:0.20)
    static let surface=Color(nsColor:.windowBackgroundColor)
    static let panel=Color(nsColor:.controlBackgroundColor)
}

// Keep the actual native window fitted to the compact design, including restored sessions.
struct CompactWindowHost:NSViewRepresentable {
    var simple:Bool
    func makeNSView(context:Context)->NSView { WindowProbe() }
    func updateNSView(_ view:NSView,context:Context) {
        DispatchQueue.main.async { (view as? WindowProbe)?.configure(compact:simple) }
    }
    private final class WindowProbe:NSView {
        override func viewDidMoveToWindow() {super.viewDidMoveToWindow();configure()}
        func configure(compact:Bool = true) {
            guard let window else{return}
            window.styleMask = [.borderless]
            window.isOpaque=false
            window.backgroundColor = .clear
            window.hasShadow=false
            window.isMovableByWindowBackground=true
            let target=NSRect(origin:window.frame.origin,size:NSSize(width:440,height:470))
            if window.frame.size != target.size {window.setFrame(target,display:true)}
            window.contentView?.wantsLayer=true
            window.contentView?.layer?.borderWidth=0
            window.contentView?.layer?.cornerRadius=48
            window.contentView?.layer?.masksToBounds=true

        }
    }
}

struct NativeWindowControls:NSViewRepresentable {
    func makeNSView(context:Context)->NSView {
        let button=NSButton(image:NSImage(systemSymbolName:"xmark",accessibilityDescription:"Close")!,target:context.coordinator,action:#selector(Coordinator.close(_:)))
        button.symbolConfiguration=NSImage.SymbolConfiguration(pointSize:15,weight:.medium)
        button.isBordered=false
        button.contentTintColor = .secondaryLabelColor
        button.setAccessibilityLabel("Close window")
        return button
    }
    func updateNSView(_ nsView:NSView,context:Context) {}
    func makeCoordinator()->Coordinator {Coordinator()}
    @MainActor final class Coordinator:NSObject {
        @objc func close(_ sender:NSButton) {
            if sender.window?.identifier?.rawValue.hasPrefix("workspace") == true {sender.window?.orderOut(nil)}
            else {sender.window?.close()}
        }
    }
}
struct WindowGlass:NSViewRepresentable {
    var opaque:Bool
    func makeNSView(context:Context)->NSVisualEffectView {
        let view=NSVisualEffectView();view.blendingMode = .behindWindow;view.material = .hudWindow;view.state = .active
        return view
    }
    func updateNSView(_ view:NSVisualEffectView,context:Context) {
        view.wantsLayer=true;view.layer?.cornerRadius=30;view.layer?.masksToBounds=true
        view.material = opaque ? .windowBackground:.hudWindow
    }
}

// Native drag handling avoids SwiftUI backgrounds swallowing title-region mouse events.
struct WindowDragHandle:NSViewRepresentable {
    func makeNSView(context:Context)->NSView {DragView()}
    func updateNSView(_ view:NSView,context:Context) {}
    private final class DragView:NSView {
        override var mouseDownCanMoveWindow:Bool {true}
        override func mouseDown(with event:NSEvent) {window?.performDrag(with:event)}
    }
}
