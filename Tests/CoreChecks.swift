import Foundation

@main
struct CoreChecks {
    static func main() throws {
        var count = 0
        func check(_ condition: Bool, _ why: String) {
            precondition(condition, why)
            count += 1
        }
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true).appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        var a = Library.starter
        var b = Library.starter
        check(a.records.count == 2 && a.items.allSatisfy { $0.isFolder && $0.text.isEmpty }, "fresh libraries contain only empty folders")
        check(a.folderList().map(\.path) == ["Work", "Personal"], "starter folders")
        check(a == b, "stable folder IDs across new installations")
        let fresh = root.appendingPathComponent("fresh.json")
        try Snapshot.write(a, to: fresh)
        check(try Snapshot.read(from: fresh).snippets.isEmpty, "no snippets are written on first launch")
        let work = a.folderList()[0].id
        let link = Item(name: "Project link", text: "https://example.com/", parent: work, favorite: true)
        try a.save(link, by: "A")
        let sub = Item.folder("Contacts", parent: work)
        let deep = Item.folder("Lisbon", parent: sub.id)
        try a.save(sub, by: "A")
        try a.save(deep, by: "A")
        let address = Item(name: "Shipping address", text: "  Rua São João\nLisboa 🇵🇹\n", parent: deep.id, emoji: "🏡")
        try a.save(address, by: "A")
        check(a.ancestors(of: address) == [work, sub.id, deep.id], "folder path")
        check(!a.folderList(excluding: sub.id).contains { $0.id == deep.id }, "exclude subtree")
        check(a.filtered(.all, query: "contacts SAO shipping").first == a[address.id], "global term search")
        check(a.filtered(.folder(work)).count == 2, "nested scope includes children")
        check(a.pickerRows(in: nil, query: "").first?.favorite == true, "favorites first")
        var parent = a[work]!
        parent.parent = deep.id
        do {
            try a.save(parent, by: "A")
            fatalError("accepted cyclic parent")
        } catch { check(true, "reject loop") }
        let remote = Item(name: "Email", text: "test@example.org", favorite: true)
        try b.save(remote, by: "B")
        check(b.pickerRows(in: nil, query: "").filter({ $0.id == remote.id }).count == 1, "unfiled pin is unique")
        let first = FolderSync(root: root, writer: "A")
        let second = FolderSync(root: root, writer: "B")
        a = try first.exchange(a)
        b = try second.exchange(b)
        a = try first.exchange(a)
        check(a == b, "two writers converge")
        check(a[address.id]?.text == address.text, "exact Unicode and line endings")
        check(a[remote.id] != nil, "independent offline changes survive")
        a.reorder(remote.id, relativeTo: address.id, after: false, by: "A")
        check(a.snippets.map(\.id).suffix(2) == [remote.id, address.id], "reorder")
        a.remove(sub.id, by: "A")
        check(a[deep.id]?.parent == work && a[address.id] != nil, "folder removal preserves contents")
        a.remove(address.id, by: "A")
        check(a.records[address.id]?.text == "", "tombstones omit body")
        a = try first.exchange(a)
        b = try second.exchange(b)
        check(b[address.id] == nil, "deletions propagate")
        check(a == b, "converge after removal")
        var x = Item.folder("x")
        let y = Item.folder("y", parent: x.id)
        x.parent = y.id
        b.merge([x,y])
        check(b.folderList().filter({ $0.id == x.id || $0.id == y.id }).count == 2, "concurrent cycles are browseable")
        let target = root.appendingPathComponent("readback.json")
        try Snapshot.write(b, to: target)
        check(try Snapshot.read(from: target) == b, "local persistence")
        let bad = first.directory.appendingPathComponent("shelf-unknown.json")
        try Data("invalid".utf8).write(to: bad)
        do {
            _ = try first.exchange(a)
            fatalError("ignored unreadable peer")
        } catch { check(true, "corrupt file is reported") }
        print("Passed \(count) library and sync checks")
    }
}
