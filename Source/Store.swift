import SwiftUI
import Combine
import ServiceManagement

enum EditorRequest: Identifiable {
    case edit(Item), settings
    var id: String {
        switch self {
        case .edit(let item): return item.id.uuidString
        case .settings: return "settings"
        }
    }
}

@MainActor
final class Store: ObservableObject {
    @Published private(set) var library = Library()
    @Published var filter: CollectionFilter = .all
    @Published var query = ""
    @Published var sheet: EditorRequest?
    @Published var removal: Item?
    @Published var message: String?
    @Published var problem: String?
    @Published private(set) var loadFailure: String?
    @Published private(set) var login = SMAppService.mainApp.status
    @Published private(set) var syncLocation: URL?
    @Published private(set) var syncFailure: String?
    @Published private(set) var syncedAt: Date?
    @Published private(set) var syncing = false
    @Published private(set) var keys: [String: HotKey] = [:]
    @Published private(set) var keyFailures: [String] = []
    @Published var recording = false {
        didSet { if recording != oldValue { installKeys() } }
    }
    let writer: String
    let directory: URL
    private(set) var createdLibrary = false
    private var file: URL { directory.appendingPathComponent("Library.json") }
    private let prefs = UserDefaults.standard
    private var syncAgain = false
    private var session = UUID()
    private var timer: Timer?
    private var bannerTask: Task<Void, Never>?
    private let workQueue = DispatchQueue(label: "CopyShelf.sync", qos: .utility)
    private var shortcuts: ShortcutCenter?
    var onOpen: (() -> Void)?
    var onCopy: ((Item) -> Void)?
    var onShortcut: ((String) -> Void)?
    var pickerKey: HotKey? { keys["picker"] }
    var shared: Bool { prefs.data(forKey: "folderBookmark") != nil }

    init() {
        writer = prefs.string(forKey: "device") ?? UUID().uuidString
        prefs.set(writer, forKey: "device")
        directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("CopyShelf", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: file.path) {
                library = try Snapshot.read(from: file)
            } else {
                library = .starter
                try Snapshot.write(library, to: file)
                createdLibrary = true
            }
        } catch {
            loadFailure = "Couldn’t load the library. The original file has been left in place. " + error.localizedDescription
        }
        if let data = prefs.data(forKey: "keys"), let stored = try? JSONDecoder().decode([String: HotKey].self, from: data) {
            keys = stored
        } else { keys = ["picker": .defaultPicker] }
    }

    func start() {
        shortcuts = ShortcutCenter { [weak self] identifier in self?.onShortcut?(identifier) }
        installKeys()
        guard loadFailure == nil, let data = prefs.data(forKey: "folderBookmark") else { return }
        do {
            var stale = false
            let url = try URL(resolvingBookmarkData: data, options: [.withSecurityScope, .withoutUI], bookmarkDataIsStale: &stale)
            guard url.startAccessingSecurityScopedResource() else { throw Issue("Allow access to your sync folder again.") }
            if stale {
                do { try remember(url) }
                catch { url.stopAccessingSecurityScopedResource(); throw error }
            }
            beginSync(url)
        } catch { syncFailure = error.localizedDescription }
    }

    func commit(_ candidate: Library, remote: Bool = false) throws {
        if let loadFailure { throw Issue(loadFailure) }
        guard candidate != library else { return }
        try Snapshot.write(candidate, to: file)
        library = candidate
        if let id = filter.parent, candidate[id] == nil { filter = .all }
        let cleaned = keys.filter { name, _ in
            name == "picker" || UUID(uuidString: name).flatMap { candidate[$0] } != nil
        }
        if cleaned != keys { updateKeys(cleaned) }
        if !remote { refreshSync() }
    }

    func change(_ body: (inout Library) throws -> Void) {
        do {
            var copy = library
            try body(&copy)
            try commit(copy)
        } catch { problem = error.localizedDescription }
    }

    func save(_ item: Item, original: Item, shortcut: HotKey?) throws {
        let existing = library[item.id]
        if let existing, existing.modified != original.modified || existing.writer != original.writer {
            throw Issue("This item changed on another Mac. Copy your edits before reopening it.")
        }
        var copy = library
        try copy.save(item, by: writer)
        if !item.isFolder { try validate(shortcut, for: item.id.uuidString) }
        try commit(copy)
        if !item.isFolder {
            setKey(shortcut, for: item.id.uuidString)
            query = ""
            if !library.filtered(filter).contains(where: { $0.id == item.id }) {
                filter = item.parent.map(CollectionFilter.folder) ?? .all
            }
        }
    }

    func toggleFavorite(_ id: UUID) {
        guard var item = library[id] else { return }
        item.favorite.toggle()
        change { try $0.save(item, by: writer) }
    }

    func move(_ id: UUID, to target: CollectionFilter) {
        guard var item = library[id], !item.isFolder else { return }
        if target == .favorites { item.favorite = true } else { item.parent = target.parent }
        change { try $0.save(item, by: writer) }
    }

    func newSnippet(in folder: UUID? = nil, favorite: Bool = false) {
        sheet = .edit(Item(parent: folder, favorite: favorite))
    }

    func toast(_ text: String) {
        bannerTask?.cancel()
        message = text
        bannerTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(1300))
            guard !Task.isCancelled else { return }
            self?.message = nil
        }
    }

    func refreshLogin() { login = SMAppService.mainApp.status }
    func setLogin(_ enabled: Bool) throws {
        defer { refreshLogin() }
        if enabled { try SMAppService.mainApp.register() }
        else { try SMAppService.mainApp.unregister() }
    }

    func validate(_ value: HotKey?, for identifier: String) throws {
        guard let value else { return }
        if let other = keys.first(where: { $0.key != identifier && $0.value == value })?.key {
            let title = UUID(uuidString: other).flatMap { library[$0]?.name } ?? "Open CopyShelf"
            throw Issue("That shortcut is assigned to “\(title)”. Choose another.")
        }
        if keys[identifier] != value && !ShortcutCenter.available(value) {
            throw Issue("macOS or another app is using that shortcut. Choose another.")
        }
    }

    func setKey(_ key: HotKey?, for identifier: String) {
        if keys[identifier] == key { return }
        var copy = keys
        copy[identifier] = key
        updateKeys(copy)
    }
    private func updateKeys(_ updated: [String: HotKey]) {
        keys = updated
        if let data = try? JSONEncoder().encode(updated) { prefs.set(data, forKey: "keys") }
        installKeys()
    }
    private func installKeys() {
        guard let shortcuts else { return }
        keyFailures = shortcuts.install(recording ? [:] : keys).map { name in
            UUID(uuidString: name).flatMap { library[$0]?.name } ?? "Open CopyShelf"
        }
    }

    func selectFolder(suggested: URL? = nil) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = suggested == nil
        panel.prompt = "Enable Sync"
        panel.message = "Choose iCloud Drive or a private folder inside it. Your snippets will be saved as plain text in a CopyShelf Sync folder and merged with any existing library there."
        if let suggested {
            panel.directoryURL = suggested
            panel.message = "Select CopyShelf Sync in iCloud Drive → Documents → CopyShelf to merge your snippets with this Mac. The files are readable JSON. Click Cancel to keep this Mac local."
        }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        do {
            if suggested != nil {
                let values = try url.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemIsSharedKey])
                guard url.lastPathComponent == FolderSync.directoryName, values.isUbiquitousItem == true,
                      values.ubiquitousItemIsShared != true else {
                    throw Issue("Choose the private CopyShelf Sync folder in iCloud Drive. Retry in Settings → Choose Sync Folder.")
                }
                let names = try FileManager.default.contentsOfDirectory(atPath: url.path)
                guard names.contains(where: { ($0.hasPrefix("shelf-") && $0.hasSuffix(".json")) ||
                                               ($0.hasPrefix(".shelf-") && $0.hasSuffix(".json.icloud")) }) else {
                    throw Issue("No library has downloaded here yet. Once iCloud Drive finishes syncing, use Settings → Choose Sync Folder.")
                }
            }
            try remember(url)
            beginSync(url)
        } catch {
            if scoped { url.stopAccessingSecurityScopedResource() }
            if suggested != nil { problem = error.localizedDescription }
            else { syncFailure = error.localizedDescription }
        }
    }
    private func remember(_ url: URL) throws {
        let data = try url.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil)
        prefs.set(data, forKey: "folderBookmark")
    }
    private func beginSync(_ url: URL) {
        stopSync()
        syncLocation = url
        timer = Timer.scheduledTimer(withTimeInterval: 45, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshSync() }
        }
        timer?.tolerance = 8
        refreshSync()
    }
    func disconnect() {
        stopSync()
        prefs.removeObject(forKey: "folderBookmark")
    }
    private func stopSync() {
        session = UUID()
        timer?.invalidate()
        timer = nil
        syncLocation?.stopAccessingSecurityScopedResource()
        syncLocation = nil
        syncFailure = nil
        syncedAt = nil
        syncing = false
        syncAgain = false
    }
    func refreshSync() {
        guard let url = syncLocation, loadFailure == nil else { return }
        if syncing { syncAgain = true; return }
        let token = session
        let share = FolderSync(root: url, writer: writer)
        let local = library
        syncing = true
        workQueue.async { [weak self] in
            let result = Result { try share.exchange(local) }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.session == token else { return }
                self.syncing = false
                do {
                    let pulled = try result.get()
                    var merged = self.library
                    merged.merge(Array(pulled.records.values))
                    try self.commit(merged, remote: true)
                    self.syncFailure = nil
                    self.syncedAt = Date()
                } catch { self.syncFailure = error.localizedDescription }
                if self.syncAgain {
                    self.syncAgain = false
                    self.refreshSync()
                }
            }
        }
    }
}
