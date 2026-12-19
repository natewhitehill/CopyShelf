import Foundation

struct Item: Codable, Identifiable, Hashable {
    enum Kind: String, Codable { case snippet, folder }
    var id = UUID()
    var kind: Kind = .snippet
    var name = ""
    var text = ""
    var parent: UUID?
    var symbol = "text.alignleft"
    var emoji = ""
    var tint = "blue"
    var favorite = false
    var order: Int64 = 0
    var modified: Int64 = 0
    var writer = ""
    var deleted = false

    var isFolder: Bool { kind == .folder }
    var preview: String {
        text.prefix(400).split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }
    static func folder(_ name: String = "", parent: UUID? = nil) -> Item {
        Item(kind: .folder, name: name, parent: parent, symbol: "folder.fill")
    }
    func isNewer(than other: Item) -> Bool {
        (modified, writer) > (other.modified, other.writer)
    }
}

enum CollectionFilter: Hashable {
    case all, favorites, unfiled, folder(UUID)
    var parent: UUID? { if case let .folder(id) = self { return id }; return nil }
}

struct FolderPath: Identifiable {
    var item: Item
    var depth: Int
    var path: String
    var id: UUID { item.id }
}

struct Library: Equatable {
    private(set) var records: [UUID: Item] = [:]
    private var clock: Int64 = 0
    var items: [Item] { records.values.filter { !$0.deleted }.sorted(by: Self.ordered) }
    var snippets: [Item] { items.filter { !$0.isFolder } }
    subscript(_ id: UUID) -> Item? {
        guard let item = records[id], !item.deleted else { return nil }
        return item
    }
    static func ordered(_ lhs: Item, _ rhs: Item) -> Bool {
        (lhs.order, lhs.id.uuidString) < (rhs.order, rhs.id.uuidString)
    }

    // Built-in examples have stable IDs so two fresh Macs merge without duplicates.
    static var starter: Self {
        var result = Self()
        var work = Item.folder("Work")
        work.id = UUID(uuidString: "4739A5A6-D180-4D05-B58D-5FA327DDDACE")!
        var personal = Item.folder("Personal")
        personal.id = UUID(uuidString: "B6E9FF54-22D8-479C-AE27-4E63126951C4")!
        personal.order = 1
        let website = Item(id: UUID(uuidString: "359FAF53-E3CD-4D2B-9DDF-735AD227DD9F")!,
                           name: "CryptoSlate website", text: "https://cryptoslate.com/",
                           parent: work.id, symbol: "globe", tint: "teal", favorite: true)
        result.merge([work, personal, website])
        return result
    }

    // Offline moves on two Macs may form a cycle. Keep the affected folders accessible.
    func parent(of item: Item) -> UUID? {
        guard let first = item.parent, self[first]?.isFolder == true else { return nil }
        if !item.isFolder { return first }
        var seen = Set([item.id])
        var next: UUID? = first
        while let id = next, let value = self[id], value.isFolder {
            if !seen.insert(id).inserted { return nil }
            next = value.parent
        }
        return first
    }

    func children(_ id: UUID?) -> [Item] { items.filter { parent(of: $0) == id } }

    func ancestors(of item: Item) -> [UUID] {
        var ids: [UUID] = []
        var next = parent(of: item)
        while let id = next, let folder = self[id] {
            ids.append(id)
            next = parent(of: folder)
        }
        return ids.reversed()
    }

    func folderList(excluding excluded: UUID? = nil) -> [FolderPath] {
        let folders = items.filter { $0.isFolder && $0.id != excluded }
        let groups = Dictionary(grouping: folders, by: parent(of:))
        var paths = [FolderPath]()
        var stack = (groups[nil] ?? []).reversed().map { FolderPath(item: $0, depth: 0, path: $0.name) }
        while let row = stack.popLast() {
            paths.append(row)
            for child in (groups[row.id] ?? []).reversed() {
                stack.append(FolderPath(item: child, depth: row.depth + 1, path: row.path + " / " + child.name))
            }
        }
        return paths
    }

    func filtered(_ filter: CollectionFilter, query: String = "") -> [Item] {
        let words = query.split(whereSeparator: { $0.isWhitespace })
        return snippets.filter { item in
            switch filter {
            case .all: break
            case .favorites: if !item.favorite { return false }
            case .unfiled: if parent(of: item) != nil { return false }
            case .folder(let id): if !ancestors(of: item).contains(id) { return false }
            }
            guard !words.isEmpty else { return true }
            let path = ancestors(of: item).compactMap { self[$0]?.name }.joined(separator: " ")
            let target = [item.name, item.text, path].joined(separator: " ")
            return words.allSatisfy { target.localizedStandardContains(String($0)) }
        }
    }

    func pickerRows(in folder: UUID?, query: String) -> [Item] {
        if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let hits = filtered(.all, query: query)
            return hits.filter(\.favorite) + hits.filter { !$0.favorite }
        }
        let here = children(folder)
        let pins = folder == nil ? filtered(.favorites) : []
        return pins + here.filter(\.isFolder) + here.filter { !$0.isFolder && (folder != nil || !$0.favorite) }
    }

    mutating func merge(_ incoming: [Item]) {
        for item in incoming {
            if let current = records[item.id], !item.isNewer(than: current) { continue }
            records[item.id] = item
            clock = max(clock, item.modified)
        }
    }

    private mutating func stamp(_ value: Item, by writer: String) {
        var item = value
        clock = max(clock + 1, Int64(Date().timeIntervalSince1970 * 1_000_000))
        item.modified = clock
        item.writer = writer
        records[item.id] = item
    }

    mutating func save(_ value: Item, by writer: String) throws {
        var item = value
        item.name = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !item.name.isEmpty, !item.deleted else { throw Issue("Give this item a name.") }
        if !item.isFolder && item.text.isEmpty { throw Issue("Enter some text to copy.") }
        if let parent = item.parent {
            guard let folder = self[parent], folder.isFolder, parent != item.id,
                  !ancestors(of: folder).contains(item.id) else {
                throw Issue("Choose a different folder. A folder can’t contain itself.")
            }
        }
        if item.isFolder {
            item.favorite = false
            item.text = ""
        }
        if let current = records[item.id] {
            guard !current.deleted, current.kind == item.kind else { throw Issue("This item was removed on another Mac.") }
            item.order = current.order
        } else {
            item.order = (items.last?.order ?? -1) + 1
        }
        stamp(item, by: writer)
    }

    mutating func remove(_ id: UUID, by writer: String) {
        guard let item = self[id] else { return }
        if item.isFolder {
            for var child in children(id) {
                child.parent = parent(of: item)
                stamp(child, by: writer)
            }
        }
        // Keep only an ID and revision for deleted records so offline Macs cannot restore them.
        stamp(Item(id: id, kind: item.kind, deleted: true), by: writer)
    }

    mutating func reorder(_ source: UUID, relativeTo destination: UUID, after: Bool, by writer: String) {
        guard let item = self[source], source != destination, self[destination]?.kind == item.kind else { return }
        var list = items.filter { $0.kind == item.kind && $0.id != source }
        guard let index = list.firstIndex(where: { $0.id == destination }) else { return }
        list.insert(item, at: index + (after ? 1 : 0))
        for (index, var current) in list.enumerated() where current.order != Int64(index) {
            current.order = Int64(index)
            stamp(current, by: writer)
        }
    }
}

struct Issue: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

struct Snapshot: Codable {
    var version = 1
    var records: [Item]
    init(_ library: Library) {
        records = library.records.values.sorted { $0.id.uuidString < $1.id.uuidString }
    }

    static func read(from url: URL) throws -> Library {
        let snapshot = try JSONDecoder().decode(Snapshot.self, from: Data(contentsOf: url))
        guard snapshot.version == 1 else { throw Issue("A newer version of CopyShelf is required to read this library.") }
        guard snapshot.records.allSatisfy({ $0.modified >= 0 && $0.modified < Int64.max / 2 && absSafe($0.order) }) else {
            throw Issue("Invalid library data in \(url.lastPathComponent).")
        }
        var library = Library()
        library.merge(snapshot.records)
        return library
    }
    private static func absSafe(_ n: Int64) -> Bool { n >= 0 && n < Int64.max / 2 }

    static func write(_ library: Library, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(Snapshot(library)).write(to: url, options: .atomic)
    }
}
