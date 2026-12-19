import SwiftUI
import ServiceManagement

struct Preferences: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var key: HotKey?
    @State private var failure: String?
    @State private var confirming = false
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text("CopyShelf").font(.title2.weight(.semibold))
                    Text("Settings").foregroundStyle(.secondary)
                }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction).disabled(store.recording)
            }.padding(.horizontal, 22).padding(.top, 18)
            Form {
                Section {
                    Toggle("Launch at login", isOn: Binding(get: {
                        store.login == .enabled || store.login == .requiresApproval
                    }, set: { value in
                        do { try store.setLogin(value); failure = nil } catch { failure = error.localizedDescription }
                    }))
                    if store.login == .requiresApproval {
                        Button("Allow CopyShelf in Login Items…") { SMAppService.openSystemSettingsLoginItems() }
                    }
                    LabeledContent("Open CopyShelf") { Recorder(key: $key) }
                    if let failure { ProblemNote(text: failure) }
                    if !store.keyFailures.isEmpty {
                        ProblemNote(text: "Shortcut unavailable for " + store.keyFailures.joined(separator: ", ") + ". Choose a different shortcut.")
                    }
                } footer: {
                    Text("With the picker open, use the arrow keys and Return, or Command + 1–9. You can also set a global shortcut for each snippet.")
                }
                Section {
                    if let location = store.syncLocation {
                        let sync = FolderSync(root: location, writer: store.writer)
                        LabeledContent("Folder") {
                            Button(sync.directory.lastPathComponent) { NSWorkspace.shared.open(sync.directory) }
                                .buttonStyle(.link).help(sync.directory.path)
                        }
                        if let synced = store.syncedAt {
                            LabeledContent("Last checked") { Text(synced, style: .time).foregroundStyle(.secondary) }
                        }
                    } else if !store.shared {
                        Label("Saved on this Mac", systemImage: "internaldrive")
                    }
                    if let note = store.syncFailure { ProblemNote(text: note) }
                    HStack {
                        if store.syncLocation != nil {
                            Button(store.syncing ? "Checking…" : "Sync Now") { store.refreshSync() }.disabled(store.syncing)
                        } else {
                            Button("Choose Sync Folder…") { store.selectFolder() }.disabled(store.loadFailure != nil)
                        }
                        Spacer()
                        if store.shared {
                            Button("Disconnect…") { confirming = true }
                                .disabled(store.syncing)
                        }
                    }
                } header: {
                    Label("iCloud Drive", systemImage: "icloud")
                } footer: {
                    Text("Choose the same private iCloud Drive folder on each Mac. CopyShelf merges snippets and folders there as readable JSON. Keyboard shortcuts stay on this Mac. Keep passwords in a password manager.")
                }
                Section {
                    Button("Show Local Library in Finder") { NSWorkspace.shared.open(store.directory) }
                }
            }.formStyle(.grouped).scrollContentBackground(.hidden)
        }
        .frame(width: 460, height: 534)
        .onAppear { key = store.pickerKey; store.refreshLogin() }
        .onChange(of: key) { _, value in
            guard key != store.pickerKey else { return }
            do {
                try store.validate(value, for: "picker")
                store.setKey(value, for: "picker")
                failure = nil
            } catch {
                key = store.pickerKey
                failure = error.localizedDescription
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in store.refreshLogin() }
        .alert("Disconnect this Mac?", isPresented: $confirming) {
            Button("Cancel", role: .cancel) {}
            Button("Disconnect") { store.disconnect() }
        } message: { Text("Both copies of your library will remain in place. Future changes will stay on this Mac.") }
    }
}
