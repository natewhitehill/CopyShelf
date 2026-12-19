import AppKit
import SwiftUI

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate, NSWindowDelegate {
    private let store = Store()
    private let state = PickerState()
    private let panel = NSPopover()
    private var statusItem: NSStatusItem!
    private var window: NSWindow?
    private var monitor: Any?
    private var previousApp: NSRunningApplication?
    private var confirmation: Task<Void, Never>?

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenu()
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.action = #selector(toggle)
            button.target = self
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.setAccessibilityLabel("CopyShelf")
        }
        icon(copied: false)
        state.store = store
        state.close = { [weak self] in self?.closePicker(restore: true) }
        state.manage = { [weak self] sheet in
            guard let self else { return }
            if let folder = self.state.folder { self.store.filter = .folder(folder) }
            else { self.store.filter = .all }
            self.store.query = ""
            self.manage(sheet)
        }
        store.onOpen = { [weak self] in self?.showPicker() }
        store.onCopy = { [weak self] item in self?.copy(item) }
        store.onShortcut = { [weak self] name in
            guard let self, self.store.sheet == nil, !self.store.recording else { return }
            if name == "picker" { self.toggle() }
            else if let id = UUID(uuidString: name), let item = self.store.library[id] { self.copy(item) }
        }
        store.start()
        panel.animates = false
        panel.behavior = .transient
        panel.delegate = self
        let host = NSHostingController(rootView: PickerPanel(state: state).environmentObject(store))
        host.sizingOptions = [.preferredContentSize, .intrinsicContentSize]
        panel.contentViewController = host
        #if QA
        QA.run(store: store, state: state, panel: panel, show: showPicker, manage: manage)
        #else
        let arguments = CommandLine.arguments
        if let position = arguments.firstIndex(of: "--setup-icloud"), position + 1 < arguments.count,
           !store.shared, store.loadFailure == nil {
            let folder = URL(fileURLWithPath: arguments[position + 1], isDirectory: true)
            if folder.lastPathComponent == FolderSync.directoryName {
                DispatchQueue.main.async { [weak self] in
                    self?.manage(nil)
                    self?.store.selectFolder(suggested: folder)
                }
            }
        } else if store.createdLibrary && !store.shared {
            DispatchQueue.main.async { [weak self] in self?.manage(nil) }
        }
        #endif
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if let window, window.isVisible {
            window.makeKeyAndOrderFront(nil)
        } else if !panel.isShown { showPicker() }
        return true
    }

    private func icon(copied: Bool) {
        let symbol = copied ? "checkmark.circle.fill" : "square.on.square"
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: copied ? "Copied" : "CopyShelf")?
            .withSymbolConfiguration(.init(pointSize: 15, weight: .medium))
        image?.isTemplate = true
        statusItem.button?.image = image
        statusItem.button?.toolTip = copied ? "Copied" : "CopyShelf · Right-click to manage snippets"
    }

    @objc private func toggle() {
        if NSApp.currentEvent?.type == .rightMouseUp {
            manage(nil)
        } else if panel.isShown {
            closePicker(restore: true)
        } else { showPicker() }
    }

    private func showPicker() {
        guard let button = statusItem.button, !panel.isShown else { return }
        if window?.attachedSheet != nil {
            NSApp.activate()
            window?.makeKeyAndOrderFront(nil)
            return
        }
        let front = NSWorkspace.shared.frontmostApplication
        previousApp = front?.processIdentifier != ProcessInfo.processInfo.processIdentifier ? front : nil
        state.reset()
        store.refreshSync()
        NSApp.activate()
        panel.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        panel.contentViewController?.view.window?.makeKey()
        state.focusToken += 1
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.panel.isShown else { return event }
            return self.state.keyDown(event) ? nil : event
        }
    }

    private func closePicker(restore: Bool) {
        let back = previousApp
        previousApp = nil
        if panel.isShown { panel.close() }
        if restore, let back, !back.isTerminated {
            NSApp.yieldActivation(to: back)
            back.activate()
        }
    }

    func popoverDidClose(_ notification: Notification) {
        if let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil }
        previousApp = nil
    }

    private func copy(_ item: Item) {
        guard !item.isFolder else { return }
        #if QA
        let clipboard = NSPasteboard(name: .init("com.natewhitehill.CopyShelf.QA.clipboard"))
        #else
        let clipboard = NSPasteboard.general
        #endif
        clipboard.clearContents()
        guard clipboard.setString(item.text, forType: .string) else {
            manage(nil)
            store.problem = "Couldn’t copy the snippet. Please try again."
            return
        }
        if panel.isShown { closePicker(restore: true) }
        if window?.isVisible == true { store.toast("Copied " + item.name) }
        confirmation?.cancel()
        icon(copied: true)
        confirmation = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(950))
            if !Task.isCancelled { self?.icon(copied: false) }
        }
    }

    @objc private func settings() { manage(.settings) }
    @objc private func newItem() { manage(.edit(Item(parent: store.filter.parent, favorite: store.filter == .favorites))) }
    @objc private func newFolder() { manage(.edit(.folder(parent: store.filter.parent))) }

    private func manage(_ sheet: EditorRequest?) {
        closePicker(restore: false)
        if window == nil {
            let host = NSHostingController(rootView: Manager().environmentObject(store))
            let win = NSWindow(contentViewController: host)
            win.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            win.title = "Snippet Library"
            win.isReleasedWhenClosed = false
            win.titlebarAppearsTransparent = true
            win.setContentSize(NSSize(width: 825, height: 535))
            win.contentMinSize = NSSize(width: 724, height: 470)
            win.center()
            win.setFrameAutosaveName("CopyShelfLibrary")
            win.delegate = self
            window = win
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        if let sheet, store.sheet == nil {
            DispatchQueue.main.async { [weak self] in self?.store.sheet = sheet }
        }
    }

    func windowWillClose(_ notification: Notification) {
        store.query = ""
        store.sheet = nil
        store.removal = nil
    }

    private func buildMenu() {
        // Accessory applications still need an Edit menu for standard field shortcuts.
        let menu = NSMenu()
        func submenu(_ title: String) -> NSMenu {
            let root = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            let child = NSMenu(title: title)
            root.submenu = child
            menu.addItem(root)
            return child
        }
        let app = submenu("CopyShelf")
        app.addItem(withTitle: "Settings…", action: #selector(settings), keyEquivalent: ",").target = self
        app.addItem(.separator())
        app.addItem(withTitle: "Quit CopyShelf", action: #selector(NSApp.terminate(_:)), keyEquivalent: "q")
        let file = submenu("File")
        file.addItem(withTitle: "New Snippet", action: #selector(newItem), keyEquivalent: "n").target = self
        let folder = file.addItem(withTitle: "New Folder", action: #selector(newFolder), keyEquivalent: "N")
        folder.target = self
        folder.keyEquivalentModifierMask = [.shift, .command]
        file.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let edit = submenu("Edit")
        for (title, method, key) in [
            ("Undo", "undo:", "z"), ("Redo", "redo:", "Z"), ("Cut", "cut:", "x"), ("Copy", "copy:", "c"),
            ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a")
        ] { edit.addItem(withTitle: title, action: NSSelectorFromString(method), keyEquivalent: key) }
        NSApp.mainMenu = menu
    }
}
