import Foundation

@main
struct InstallerChecks {
    static func main() throws {
        let payload = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("CopyShelfFixture-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temp) }
        let package = CopyShelfInstall(source: payload, home: temp)
        try package.install()
        try package.verify(package.destination)
        precondition(package.suggestedFolder.path.hasSuffix("/Documents/CopyShelf/CopyShelf Sync"))
        let check = package.destination.appendingPathComponent("Contents/MacOS/CopyShelf")
        let bytes = try Data(contentsOf: check)
        precondition(!bytes.isEmpty)
        do {
            try package.install()
            fatalError("Refusing to overwrite an existing app is required.")
        } catch is InstallFailure {}
        let after = try Data(contentsOf: check)
        precondition(bytes == after)
        print("Verified installer payload, sandbox-independent installation into an isolated folder, sync path, and existing-copy protection.")
    }
}
