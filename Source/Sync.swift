import Foundation

// Each Mac owns exactly one snapshot. Separate files avoid conflicting overwrites
// when two clients work offline. Merging is per item, including deletion markers.
struct FolderSync {
    static let directoryName = "CopyShelf Sync"
    let root: URL
    let writer: String

    var directory: URL {
        root.lastPathComponent == Self.directoryName ? root : root.appendingPathComponent(Self.directoryName, isDirectory: true)
    }

    private func read(_ url: URL) throws -> Library {
        var error: NSError?
        var readResult: Result<Library, Error>?
        NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &error) { file in
            readResult = Result { try Snapshot.read(from: file) }
        }
        if let error { throw error }
        guard let readResult else { throw Issue("The shared library couldn’t be read.") }
        return try readResult.get()
    }

    private func publish(_ library: Library, to url: URL) throws {
        var error: NSError?
        var failure: Error?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &error) { file in
            do { try Snapshot.write(library, to: file) } catch { failure = error }
        }
        if let error { throw error }
        if let failure { throw failure }
    }

    func exchange(_ local: Library) throws -> Library {
        let fm = FileManager.default
        guard fm.fileExists(atPath: root.path) else {
            throw Issue("The sync folder is unavailable. Copies and edits still work on this Mac.")
        }
        if directory != root && !fm.fileExists(atPath: directory.path) {
            try fm.createDirectory(at: directory, withIntermediateDirectories: false)
        }
        let files = try fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [
            .isSymbolicLinkKey, .isRegularFileKey, .ubiquitousItemDownloadingStatusKey
        ])
        var merged = local
        let mine = "shelf-\(writer).json"
        var previous: Library?
        var waiting = false
        for file in files {
            let placeholder = file.lastPathComponent.hasPrefix(".shelf-") && file.pathExtension == "icloud"
            guard placeholder || (file.lastPathComponent.hasPrefix("shelf-") && file.pathExtension == "json") else { continue }
            let values = try file.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey, .ubiquitousItemDownloadingStatusKey])
            guard values.isSymbolicLink != true, values.isRegularFile == true else { throw Issue("An unexpected file is in the sync folder.") }
            if placeholder || values.ubiquitousItemDownloadingStatus == .notDownloaded {
                let url = placeholder ? directory.appendingPathComponent(String(file.deletingPathExtension().lastPathComponent.dropFirst())) : file
                try fm.startDownloadingUbiquitousItem(at: url)
                waiting = true
                continue
            }
            let library = try read(file)
            if file.lastPathComponent == mine { previous = library }
            merged.merge(Array(library.records.values))
        }
        guard !waiting else { throw Issue("Waiting for iCloud Drive to download the library. CopyShelf will retry automatically.") }
        if previous != merged { try publish(merged, to: directory.appendingPathComponent(mine)) }
        return merged
    }
}
