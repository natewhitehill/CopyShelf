import AppKit
import Carbon.HIToolbox
import SwiftUI

struct HotKey: Hashable, Codable {
    let code: UInt32
    let flags: UInt32
    static let defaultPicker = HotKey(code: UInt32(kVK_Space), flags: UInt32(controlKey | optionKey))

    var display: String {
        var label = ""
        if flags & UInt32(controlKey) != 0 { label += "⌃" }
        if flags & UInt32(optionKey) != 0 { label += "⌥" }
        if flags & UInt32(shiftKey) != 0 { label += "⇧" }
        if flags & UInt32(cmdKey) != 0 { label += "⌘" }
        return label + (Self.names[code] ?? "?")
    }
    private static let names: [UInt32: String] = [
        0:"A", 1:"S", 2:"D", 3:"F", 4:"H", 5:"G", 6:"Z", 7:"X", 8:"C", 9:"V", 11:"B",
        12:"Q", 13:"W", 14:"E", 15:"R", 16:"Y", 17:"T", 18:"1", 19:"2", 20:"3", 21:"4",
        22:"6", 23:"5", 24:"=", 25:"9", 26:"7", 27:"−", 28:"8", 29:"0", 30:"]", 31:"O",
        32:"U", 33:"[", 34:"I", 35:"P", 37:"L", 38:"J", 39:"'", 40:"K", 41:";", 42:"\\",
        43:",", 44:"/", 45:"N", 46:"M", 47:".", 49:"Space", 50:"`"
    ]
    static func capture(_ event: NSEvent) -> HotKey? {
        let c = UInt32(event.keyCode)
        guard names[c] != nil else { return nil }
        var flags: UInt32 = 0
        if event.modifierFlags.contains(.control) { flags |= UInt32(controlKey) }
        if event.modifierFlags.contains(.option) { flags |= UInt32(optionKey) }
        if event.modifierFlags.contains(.command) { flags |= UInt32(cmdKey) }
        if event.modifierFlags.contains(.shift) { flags |= UInt32(shiftKey) }
        guard flags.nonzeroBitCount >= 2 else { return nil }
        return HotKey(code: c, flags: flags)
    }
}

// System hot keys deliver only the registered combinations to this process.
// No keystroke monitoring or Accessibility permissions are needed.
final class ShortcutCenter {
    private static let signature: OSType = 0x43534846
    private var references: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    private var routes: [UInt32: String] = [:]
    private var next: UInt32 = 1
    let action: (String) -> Void

    init(action: @escaping (String) -> Void) {
        self.action = action
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context -> OSStatus in
            guard let context, let event else { return OSStatus(eventNotHandledErr) }
            var key = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &key)
            guard status == noErr, key.signature == ShortcutCenter.signature else { return OSStatus(eventNotHandledErr) }
            let center = Unmanaged<ShortcutCenter>.fromOpaque(context).takeUnretainedValue()
            if let name = center.routes[key.id] { center.action(name) }
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    static func available(_ key: HotKey) -> Bool {
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(key.code, key.flags, EventHotKeyID(signature: signature, id: 0),
                                         GetApplicationEventTarget(), 0, &ref)
        if let ref { UnregisterEventHotKey(ref) }
        return status == noErr
    }

    func install(_ keys: [String: HotKey]) -> [String] {
        clear()
        var unavailable = [String]()
        for (name, key) in keys {
            let id = next
            next &+= 1
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(key.code, key.flags, EventHotKeyID(signature: Self.signature, id: id),
                                             GetApplicationEventTarget(), 0, &ref)
            if let ref, status == noErr, handler != nil {
                routes[id] = name
                references.append(ref)
            } else {
                if let ref { UnregisterEventHotKey(ref) }
                unavailable.append(name)
            }
        }
        return unavailable
    }

    private func clear() {
        for ref in references { UnregisterEventHotKey(ref) }
        references.removeAll()
        routes.removeAll()
    }
    deinit {
        clear()
        if let handler { RemoveEventHandler(handler) }
    }
}

struct Recorder: View {
    @EnvironmentObject private var store: Store
    @Binding var key: HotKey?
    @State private var monitor: Any?
    @State private var hint: String?

    var body: some View {
        VStack(alignment: .trailing, spacing: 5) {
            HStack(spacing: 6) {
                Button(monitor == nil ? (key?.display ?? "Record shortcut") : "Press shortcut…") {
                    if monitor == nil { start() } else { finish() }
                }
                .buttonStyle(.bordered)
                .monospacedDigit()
                if key != nil && monitor == nil {
                    Button { key = nil } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).foregroundStyle(.secondary).help("Remove shortcut")
                }
            }
            if let hint {
                Text(hint).font(.caption).foregroundStyle(.secondary)
            }
        }
        .onDisappear { finish() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in finish() }
    }

    private func start() {
        store.recording = true
        hint = "Use two modifiers and a key. Esc cancels."
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == kVK_Escape { finish(); return nil }
            guard let captured = HotKey.capture(event) else {
                hint = "Try Control + Option and a letter."
                NSSound.beep()
                return nil
            }
            key = captured
            finish()
            return nil
        }
    }

    private func finish() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
            store.recording = false
        }
        hint = nil
    }
}
