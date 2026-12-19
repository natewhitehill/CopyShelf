#if QA
import AppKit
import SwiftUI
import Carbon.HIToolbox

// Built only by Tools/app-check.sh with a distinct ID, private pasteboard and container.
@MainActor
enum QA {
    static func run(store: Store, state: PickerState, panel: NSPopover, show: @escaping () -> Void,
                    manage: @escaping (EditorRequest?) -> Void) {
        precondition(Bundle.main.bundleIdentifier == "com.natewhitehill.CopyShelf.QA")
        guard CommandLine.arguments.contains("--run-checks") else { NSApp.terminate(nil); return }
        Task { @MainActor in
            var count = 0
            func check(_ condition: Bool, _ why: String) {
                guard condition else {
                    print("FAIL: \(why)")
                    fflush(stdout)
                    exit(2)
                }
                count += 1
                print("OK: \(why)")
                fflush(stdout)
            }
            func pause(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
            @MainActor func send(_ code: Int, modifiers: NSEvent.ModifierFlags = [], text: String = "") {
                let key = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers,
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.contentViewController?.view.window?.windowNumber ?? 0,
                    context: nil, characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: UInt16(code))!
                check(state.keyDown(key), "picker accepted key \(code)")
            }
            do {
                await pause(450)
                try store.commit(.starter)
                check(store.library.snippets.isEmpty && !store.shared, "fresh library has no snippets or sync connection")
                // Keep the installed copy's global shortcut available during QA.
                store.setKey(HotKey(code: UInt32(kVK_ANSI_8), flags: UInt32(cmdKey | controlKey | optionKey | shiftKey)), for: "picker")
                print("Login status before any interaction: \(store.login.rawValue)")
                check(store.loadFailure == nil, "local application container available")
                check(store.keyFailures.isEmpty, "global picker shortcut registration")
                let work = store.library.folderList()[0].id
                let contacts = Item.folder("Contacts", parent: work)
                try store.save(contacts, original: contacts, shortcut: nil)
                let contact = Item(name: "Work email", text: "hello@example.com", parent: contacts.id, symbol: "envelope", tint: "indigo", favorite: true)
                let hotkey = HotKey(code: UInt32(kVK_ANSI_9), flags: UInt32(cmdKey | controlKey | optionKey))
                try store.save(contact, original: contact, shortcut: hotkey)
                check(store.keys[contact.id.uuidString] == hotkey && store.keyFailures.isEmpty, "per-snippet shortcut registered")
                do {
                    try store.validate(hotkey, for: "picker")
                    check(false, "duplicate shortcut rejected")
                } catch { check(true, "duplicate shortcut rejected") }
                let note = Item(name: "Mailing address", text: "  123 Example Street\nSuite 2B\nSão Paulo 🇧🇷\n", symbol: "house", tint: "orange")
                try store.save(note, original: note, shortcut: nil)
                let persisted = try Snapshot.read(from: store.directory.appendingPathComponent("Library.json"))
                check(persisted[note.id]?.text == note.text, "edits saved exactly to disk")
                let drag = LibraryDrag()
                let host = NSHostingController(rootView: Manager(drag: drag).environmentObject(store))
                let testWindow = NSWindow(contentViewController: host)
                testWindow.setContentSize(NSSize(width: 825, height: 535))
                testWindow.contentView?.layoutSubtreeIfNeeded()
                testWindow.displayIfNeeded()
                await pause(250)
                let destination = store.library.folderList().first { $0.item.name == "Personal" }!.id
                guard let folderRect = drag.frames[.category(.folder(destination))],
                      let rowRect = drag.frames[.snippet(contact.id)] else {
                    throw Issue("Missing drop frames in the library view (\(drag.frames.count) frames)")
                }
                check(folderRect.width > 40 && rowRect.height > 32, "drop targets measured in the library view")
                drag.finish(note.id, CGPoint(x: folderRect.midX, y: folderRect.midY), store: store)
                check(store.library[note.id]?.parent == destination, "drop on sidebar folder")
                drag.finish(note.id, CGPoint(x: rowRect.midX, y: rowRect.minY + 2), store: store)
                check(store.library.snippets.last?.id == contact.id, "drop above row")
                drag.finish(note.id, CGPoint(x: rowRect.midX, y: rowRect.maxY - 2), store: store)
                check(store.library.snippets.last?.id == note.id, "drop below row")
                let before = store.library
                drag.finish(note.id, CGPoint(x: -10, y: -10), store: store)
                check(before == store.library && drag.target == nil && drag.source == nil, "cancel drop outside targets")
                store.move(note.id, to: .unfiled)
                testWindow.contentViewController = nil
                if CommandLine.arguments.contains("--logic-only") {
                    print("PASS: \(count) non-interactive app checks")
                    fflush(stdout)
                    NSApp.terminate(nil)
                    return
                }
                let previous = NSWorkspace.shared.frontmostApplication
                show()
                await pause(380)
                check(panel.isShown, "menu bar picker presented")
                check(panel.contentViewController?.view.window?.isKeyWindow == true, "picker accepts keyboard input")
                print("Search responder: \(String(describing: panel.contentViewController?.view.window?.firstResponder.map { type(of: $0) }))")
                state.query = "sao"
                await pause(200)
                check(state.rows.map(\.id) == [note.id], "picker search")
                send(kVK_Return)
                await pause(270)
                let board = NSPasteboard(name: .init("com.natewhitehill.CopyShelf.QA.clipboard"))
                check(board.string(forType: .string) == note.text && !panel.isShown, "copy returns exact text and closes")
                if let previous, previous.processIdentifier != ProcessInfo.processInfo.processIdentifier {
                    check(NSWorkspace.shared.frontmostApplication == previous, "previous application regained focus")
                } else { print("Focus test skipped because the probe already had focus.") }
                show()
                await pause(200)
                state.select(store.library[work]!)
                check(state.rows.contains(where: { $0.id == contacts.id }), "folder navigation")
                state.select(contacts)
                check(state.rows.first?.id == contact.id, "nested navigation")
                send(kVK_LeftArrow)
                check(state.folder == work, "left arrow returns to parent")
                send(kVK_Escape)
                check(state.folder == nil, "escape returns to root")
                send(kVK_ANSI_1, modifiers: .command, text: "1")
                check(board.string(forType: .string) == contact.text, "numbered quick copy")
                board.clearContents()
                store.onShortcut?(contact.id.uuidString)
                check(board.string(forType: .string) == contact.text, "direct shortcut routing")
                board.releaseGlobally()
                manage(nil)
                await pause(480)
                check(NSApp.windows.contains(where: { $0.isVisible && $0.title == "Snippet Library" }), "manager visible")
                manage(.edit(note))
                await pause(450)
                check(NSApp.windows.contains(where: { $0.attachedSheet != nil }), "editor visible")
                store.sheet = nil
                await pause(420)
                manage(.settings)
                await pause(420)
                check(NSApp.windows.contains(where: { $0.attachedSheet != nil }), "settings visible")
                store.sheet = nil
                await pause(440)
                print("PASS: \(count) app checks")
                fflush(stdout)
                if CommandLine.arguments.contains("--inspect") { show() }
                else { NSApp.terminate(nil) }
            } catch {
                check(false, error.localizedDescription)
            }
        }
    }
}
#endif
