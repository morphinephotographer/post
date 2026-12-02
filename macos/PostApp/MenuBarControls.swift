import SwiftUI
import AppKit
import ServiceManagement

@MainActor final class LoginItemController:ObservableObject {
    @Published private(set) var status=SMAppService.mainApp.status
    @Published private(set) var error:String?
    var requested:Bool {status == .enabled || status == .requiresApproval}
    func refresh() {status=SMAppService.mainApp.status}
    func setEnabled(_ enabled:Bool) {
        error=nil
        do {
            if enabled {
                if status == .requiresApproval {SMAppService.openSystemSettingsLoginItems()}
                else if status != .enabled {try SMAppService.mainApp.register()}
            } else {try SMAppService.mainApp.unregister()}
        } catch {self.error="Login item: \(error.localizedDescription)"}
        refresh()
    }
}

// Left click toggles the workspace; right click retains app commands.
@MainActor final class PostStatusItemController:NSObject {
    private var item:NSStatusItem?
    private weak var window:NSWindow?
    private weak var model:AppModel?
    private weak var loginItem:LoginItemController?
    private var open:(()->Void)?
    func configure(window:NSWindow,model:AppModel,loginItem:LoginItemController,open:@escaping ()->Void) {
        self.window=window;self.model=model;self.loginItem=loginItem;self.open=open
        guard item == nil else{return}
        let item=NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        item.button?.image=NSImage(systemSymbolName:"photo.stack",accessibilityDescription:"post.")
        item.button?.image?.isTemplate=true
        item.button?.toolTip="post. · Click to show/hide · Right-click for options"
        item.button?.target=self;item.button?.action=#selector(clicked(_:))
        item.button?.sendAction(on:[.leftMouseUp,.rightMouseUp])
        self.item=item
    }
    @objc private func clicked(_ sender:Any?) {
        if NSApp.currentEvent?.type == .rightMouseUp {showMenu();return}
        if let window,window.isVisible,!window.isMiniaturized {window.orderOut(nil)}
        else {showWindow()}
    }
    @objc private func showWindow() {
        if let window {
            NSApp.activate(ignoringOtherApps:true)
            window.deminiaturize(nil);window.makeKeyAndOrderFront(nil)
        } else {
            open?()
            NSApp.activate(ignoringOtherApps:true)
        }
    }
    private func showMenu() {
        loginItem?.refresh()
        let menu=NSMenu()
        let show=menu.addItem(withTitle:"Open post.",action:#selector(showWindow),keyEquivalent:"");show.target=self
        menu.addItem(.separator())
        let launch=menu.addItem(withTitle:"Launch at login",action:#selector(toggleLogin),keyEquivalent:"");launch.target=self
        launch.state=loginItem?.requested == true ? .on:.off
        if loginItem?.status == .requiresApproval {
            let approval=menu.addItem(withTitle:"Approve in System Settings…",action:#selector(openLoginSettings),keyEquivalent:"");approval.target=self
        }
        if loginItem?.error != nil {
            let error=menu.addItem(withTitle:"Login item error…",action:#selector(showLoginError),keyEquivalent:"");error.target=self
        }
        menu.addItem(.separator())
        let quit=menu.addItem(withTitle:"Quit post.",action:#selector(quitApp),keyEquivalent:"q");quit.target=self
        guard let button=item?.button else{return}
        menu.popUp(positioning:nil,at:NSPoint(x:0,y:button.bounds.minY),in:button)
    }
    @objc private func toggleLogin() {loginItem?.setEnabled(!(loginItem?.requested ?? false))}
    @objc private func openLoginSettings() {SMAppService.openSystemSettingsLoginItems()}
    @objc private func showLoginError() {
        let alert=NSAlert();alert.messageText="Could not update launch at login";alert.informativeText=loginItem?.error ?? ""
        NSApp.activate(ignoringOtherApps:true);alert.runModal()
    }
    @objc private func quitApp() {NSApp.terminate(nil)}
}
struct PostStatusItemBridge:View {
    var model:AppModel
    var loginItem:LoginItemController
    var delegate:AppDelegate
    @Environment(\.openWindow) private var openWindow
    var body:some View {
        StatusWindowProbe {window in
            delegate.statusController.configure(window:window,model:model,loginItem:loginItem) {openWindow(id:"workspace")}
        }
    }
}
private struct StatusWindowProbe:NSViewRepresentable {
    var configure:(NSWindow)->Void
    func makeNSView(context:Context)->Probe {let view=Probe();view.configure=configure;return view}
    func updateNSView(_ view:Probe,context:Context) {view.configure=configure;if let window=view.window {configure(window)}}
    final class Probe:NSView {
        var configure:((NSWindow)->Void)?
        override func viewDidMoveToWindow() {super.viewDidMoveToWindow();if let window {configure?(window)}}
    }
}
