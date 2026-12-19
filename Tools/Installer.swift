import AppKit
import Security

struct InstallFailure: LocalizedError {
    var message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

struct CopyShelfInstall {
    let source: URL
    let home: URL

    var destination: URL {
        home.appendingPathComponent("Applications/CopyShelf.app", isDirectory: true)
    }

    var suggestedFolder: URL {
        home.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs/Documents/CopyShelf/CopyShelf Sync", isDirectory: true)
    }

    func verify(_ bundle: URL) throws {
        var code: SecStaticCode?
        guard Bundle(url: bundle)?.bundleIdentifier == "com.natewhitehill.CopyShelf",
              SecStaticCodeCreateWithPath(bundle as CFURL, SecCSFlags(), &code) == errSecSuccess,
              let code, SecStaticCodeCheckValidity(code, SecCSFlags(rawValue: kSecCSCheckAllArchitectures), nil) == errSecSuccess else {
            throw InstallFailure("The app did not pass signature verification. Wait for the disk image to finish downloading and reopen it.")
        }
    }

    func install() throws {
        let fm = FileManager.default
        let parent = destination.deletingLastPathComponent()
        guard !fm.fileExists(atPath: destination.path), !fm.fileExists(atPath: "/Applications/CopyShelf.app") else {
            throw InstallFailure("CopyShelf is already installed. Open it and choose Settings → Choose Sync Folder, then select CopyShelf Sync in iCloud Drive → Documents → CopyShelf.")
        }
        try verify(source)
        try fm.createDirectory(at: parent, withIntermediateDirectories: true)
        let staging = parent.appendingPathComponent(".CopyShelf-" + UUID().uuidString + ".app", isDirectory: true)
        defer { try? fm.removeItem(at: staging) }
        try fm.copyItem(at: source, to: staging)
        try verify(staging)
        try fm.moveItem(at: staging, to: destination)
    }
}

#if !INSTALL_CHECKS
@main
@MainActor
final class Installer: NSObject, NSApplicationDelegate {
    static func main() {
        let app = NSApplication.shared
        let delegate = Installer()
        app.setActivationPolicy(.regular)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.activate()
        let package = CopyShelfInstall(
            source: Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/CopyShelf.app", isDirectory: true),
            home: FileManager.default.homeDirectoryForCurrentUser
        )
        let alert = NSAlert()
        alert.messageText = "Install CopyShelf on this Mac?"
        alert.informativeText = "CopyShelf will go in your Applications folder and run in the menu bar. Click Enable Sync in the next window to connect the CopyShelf Sync folder in iCloud Drive."
        alert.addButton(withTitle: "Install & Open")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { NSApp.terminate(nil); return }
        do {
            try package.install()
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.arguments = ["--setup-icloud", package.suggestedFolder.path]
            configuration.activates = true
            NSWorkspace.shared.openApplication(at: package.destination, configuration: configuration) { _, error in
                DispatchQueue.main.async {
                    if let error { NSAlert(error: error).runModal() }
                    NSApp.terminate(nil)
                }
            }
        } catch {
            let notice = NSAlert()
            notice.messageText = "CopyShelf installation"
            notice.informativeText = error.localizedDescription
            notice.runModal()
            NSApp.terminate(nil)
        }
    }
}
#endif
