import SwiftUI

enum DropTarget: Hashable {
    case snippet(UUID)
    case category(CollectionFilter)
}

private struct TargetFrames: PreferenceKey {
    static let defaultValue: [DropTarget: CGRect] = [:]
    static func reduce(value: inout [DropTarget: CGRect], nextValue: () -> [DropTarget: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, latest in latest })
    }
}

private extension View {
    func dropFrame(_ target: DropTarget) -> some View {
        background(GeometryReader { proxy in
            Color.clear.preference(key: TargetFrames.self, value: [target: proxy.frame(in: .named("library"))])
        })
    }
}

// Dragging moves a local ID inside this window. No snippet data leaves the process.
@MainActor
final class LibraryDrag: ObservableObject {
    var frames: [DropTarget: CGRect] = [:]
    @Published var source: UUID?
    @Published var target: DropTarget?
    @Published var after = false

    func update(_ id: UUID, _ point: CGPoint) {
        if source != id { source = id }
        let hit = frames.first { $0.value.contains(point) && $0.key != .snippet(id) && $0.key != .category(.all) }
        let bottom = point.y >= (hit?.value.midY ?? 0)
        if after != bottom { after = bottom }
        if target != hit?.key { target = hit?.key }
    }

    func finish(_ id: UUID, _ point: CGPoint, store: Store) {
        update(id, point)
        switch target {
        case .category(let filter): store.move(id, to: filter)
        case .snippet(let other):
            store.change { $0.reorder(id, relativeTo: other, after: after, by: store.writer) }
        case nil: break
        }
        reset()
    }

    func reset() { source = nil; target = nil }
}

struct Manager: View {
    @EnvironmentObject private var store: Store
    @StateObject private var drag: LibraryDrag

    init(drag: LibraryDrag? = nil) {
        _drag = StateObject(wrappedValue: drag ?? LibraryDrag())
    }
    @State private var collapsed = Set<UUID>()
    @FocusState private var searching: Bool

    private var title: String {
        switch store.filter {
        case .all: return "All Snippets"
        case .favorites: return "Favorites"
        case .unfiled: return "Unfiled"
        case .folder(let id): return store.library[id]?.name ?? "All Snippets"
        }
    }

    var body: some View {
        let list = store.library.filtered(store.filter, query: store.query)
        HStack(spacing: 0) {
            sidebar.frame(minWidth: 196, idealWidth: 212, maxWidth: 235, maxHeight: .infinity)
                .glassEffect(.regular, in: .rect(cornerRadius: 19))
                .padding([.vertical, .leading], 10)
            VStack(alignment: .leading, spacing: 0) {
                header
                SearchBox(text: $store.query, placeholder: "Search \(title.lowercased())")
                    .focused($searching).padding(.bottom, 14)
                if let failure = store.loadFailure {
                    ProblemNote(text: failure)
                } else if let problem = store.syncFailure {
                    Button { store.sheet = .settings } label: { ProblemNote(text: problem) }.buttonStyle(.plain)
                        .padding(.bottom, 8)
                }
                if list.isEmpty {
                    emptyState
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(list) { item in
                                LibraryRow(item: item, list: list)
                                if list.last?.id != item.id { Divider().padding(.leading, 74) }
                            }
                        }
                    }
                    .id(store.filter)
                }
                Divider()
                HStack {
                    Text("\(list.count) \(list.count == 1 ? "snippet" : "snippets")")
                    Spacer()
                    if let message = store.message {
                        Label(message, systemImage: "checkmark.circle.fill").foregroundStyle(.green).lineLimit(1)
                    } else {
                        Button { store.onOpen?() } label: {
                            HStack {
                                Text("Open picker")
                                if let key = store.pickerKey { ShortcutLabel(text: key.display) }
                            }
                        }.buttonStyle(.plain)
                    }
                }
                .font(.callout).foregroundStyle(.secondary).frame(height: 44)
            }.padding(.horizontal, 24).padding(.top, 21).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .coordinateSpace(name: "library")
        .environmentObject(drag)
        .onPreferenceChange(TargetFrames.self) { value in drag.frames = value }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in drag.reset() }
        .background(Color(nsColor: .windowBackgroundColor))
        .frame(minWidth: 724, minHeight: 470)
        .background {
            Button("Find") { searching = true }.keyboardShortcut("f").hidden()
        }
        .sheet(item: $store.sheet) { request in
            switch request {
            case .edit(let item): ItemEditor(item, shortcut: store.keys[item.id.uuidString]).environmentObject(store)
            case .settings: Preferences().environmentObject(store)
            }
        }
        .alert("Remove “\(store.removal?.name ?? "")”?", isPresented: Binding(
            get: { store.removal != nil }, set: { if !$0 { store.removal = nil } }
        ), presenting: store.removal) { item in
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive) {
                store.change { $0.remove(item.id, by: store.writer) }
            }
        } message: { item in
            Text(item.isFolder ? "Snippets and subfolders will move up one level." : "This removes the snippet from your library and synced Macs.")
        }
        .alert("CopyShelf", isPresented: Binding(
            get: { store.problem != nil }, set: { if !$0 { store.problem = nil } }
        )) { Button("OK") {} } message: { Text(store.problem ?? "") }
        .onChange(of: store.filter) { _, _ in store.query = "" }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text(title).font(.system(size: 23, weight: .bold)).lineLimit(1)
            if let id = store.filter.parent, let folder = store.library[id] {
                Menu {
                    folderActions(folder)
                } label: { Image(systemName: "ellipsis.circle") }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("Folder actions")
            }
            Spacer()
            Button(action: addSnippet) {
                Label("New Snippet", systemImage: "plus").fontWeight(.medium)
            }
            .buttonStyle(.glassProminent).controlSize(.large).keyboardShortcut("n")
            .disabled(store.loadFailure != nil)
        }.padding(.bottom, 17)
    }

    private func addSnippet() {
        store.newSnippet(in: store.filter.parent, favorite: store.filter == .favorites)
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label(store.query.isEmpty ? "No snippets yet" : "No results", systemImage: store.query.isEmpty ? "square.on.square" : "magnifyingglass")
        } description: {
            Text(store.query.isEmpty ? "Save a link, an address or any text you reuse." : "Try another name or a word in the snippet.")
        } actions: {
            if store.query.isEmpty {
                Button("New Snippet", action: addSnippet).disabled(store.loadFailure != nil)
            } else { Button("Clear Search") { store.query = "" } }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 34, height: 34)
                Text("CopyShelf").font(.title3.weight(.semibold))
            }
            .padding(.horizontal, 12).padding(.top, 20).padding(.bottom, 16)
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    sideRow("All Snippets", symbol: "square.stack", filter: .all)
                    sideRow("Favorites", symbol: "star.fill", filter: .favorites)
                    sideRow("Unfiled", symbol: "tray", filter: .unfiled)
                    HStack {
                        Text("Folders").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                        Spacer()
                        Button { store.sheet = .edit(.folder()) } label: {
                            Image(systemName: "folder.badge.plus").frame(width: 21, height: 21)
                        }
                        .buttonStyle(.plain).foregroundStyle(.secondary).help("New folder")
                        .keyboardShortcut("n", modifiers: [.command, .shift])
                        .disabled(store.loadFailure != nil)
                    }.padding(.horizontal, 10).padding(.top, 17).padding(.bottom, 3)
                    ForEach(store.library.folderList()) { row in
                        if collapsed.isDisjoint(with: store.library.ancestors(of: row.item)) {
                            let nested = store.library.children(row.id).contains(where: \.isFolder)
                            sideRow(row.item.name, symbol: "folder", filter: .folder(row.id), depth: row.depth, nested: nested)
                                .contextMenu { folderActions(row.item) }
                        }
                    }
                }.padding(.horizontal, 10)
            }
            Divider().padding(.horizontal, 12)
            HStack {
                Button { store.sheet = .settings } label: { Label("Settings", systemImage: "gearshape") }
                    .buttonStyle(.plain).keyboardShortcut(",")
                Spacer()
                if store.shared {
                    Image(systemName: store.syncFailure != nil ? "exclamationmark.icloud" : "icloud")
                        .foregroundStyle(.secondary).help(store.syncFailure ?? "Folder sync enabled")
                }
            }.padding(16)
        }
    }

    private func sideRow(_ name: String, symbol: String, filter: CollectionFilter, depth: Int = 0, nested: Bool = false) -> some View {
        SidebarItem(name: name, symbol: symbol, filter: filter, depth: depth, nested: nested, collapsed: $collapsed)
    }

    @ViewBuilder private func folderActions(_ folder: Item) -> some View {
        Button("New Snippet") { store.newSnippet(in: folder.id) }
        Button("New Subfolder") {
            collapsed.remove(folder.id)
            store.sheet = .edit(.folder(parent: folder.id))
        }
        Divider()
        Button("Edit Folder…") { store.sheet = .edit(folder) }
        Button("Remove Folder…", role: .destructive) { store.removal = folder }
    }
}

private struct SidebarItem: View {
    @EnvironmentObject private var store: Store
    let name: String
    let symbol: String
    let filter: CollectionFilter
    let depth: Int
    let nested: Bool
    @Binding var collapsed: Set<UUID>
    @EnvironmentObject private var drag: LibraryDrag
    @State private var hover = false

    var body: some View {
        let selected = store.filter == filter
        HStack(spacing: 5) {
            if let id = filter.parent, nested {
                Button {
                    if !collapsed.insert(id).inserted { collapsed.remove(id) }
                } label: {
                    Image(systemName: collapsed.contains(id) ? "chevron.right" : "chevron.down")
                        .font(.system(size: 9, weight: .semibold)).frame(width: 10, height: 24).contentShape(Rectangle())
                }.buttonStyle(.plain).help("Toggle subfolders")
            }
            Button { store.filter = filter } label: {
                HStack(spacing: 9) {
                    Image(systemName: symbol).frame(width: 17)
                        .foregroundStyle(filter == .favorites ? Color.orange : Color.accentColor)
                    Text(name).lineLimit(1).fontWeight(selected ? .medium : .regular)
                    Spacer(minLength: 0)
                    Text("\(store.library.filtered(filter).count)").font(.caption).foregroundStyle(.secondary)
                }.frame(height: 32).contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
        .padding(.leading, CGFloat(min(depth, 5) * 13 + (nested ? 4 : 10))).padding(.trailing, 10)
        .background(RoundedRectangle(cornerRadius: 9).fill(selected ? Color.accentColor.opacity(0.16) :
                        Color.primary.opacity(hover ? 0.055 : 0)))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color.accentColor, lineWidth: drag.target == .category(filter) ? 2 : 0))
        .onHover { hover = $0 }
        .dropFrame(.category(filter))
    }
}

private struct LibraryRow: View {
    @EnvironmentObject private var store: Store
    let item: Item
    let list: [Item]
    @State private var hover = false
    @EnvironmentObject private var drag: LibraryDrag

    var body: some View {
        HStack(spacing: 10) {
            VStack(spacing: 2) {
                ForEach(0..<3, id: \.self) { _ in
                    HStack(spacing: 2) {
                        Circle().frame(width: 2.5, height: 2.5)
                        Circle().frame(width: 2.5, height: 2.5)
                    }
                }
            }.foregroundStyle(.tertiary).frame(width: 11, height: 28)
                .help("Drag to reorder or move to a folder")
            ItemIcon(item: item, size: 37)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 7) {
                    Text(item.name).font(.system(size: 14, weight: .medium)).lineLimit(1).layoutPriority(1)
                    if let parent = store.library.parent(of: item), let folder = store.library[parent], store.filter.parent != parent {
                        Text(folder.name).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            .padding(.horizontal, 6).padding(.vertical, 2).background(.quaternary, in: Capsule())
                    }
                }
                Text(verbatim: item.preview).lineLimit(1).foregroundStyle(.secondary).font(.callout)
            }
            Spacer(minLength: 0)
            if let key = store.keys[item.id.uuidString] { ShortcutLabel(text: key.display) }
            Button { store.toggleFavorite(item.id) } label: {
                Image(systemName: item.favorite ? "star.fill" : "star")
                    .foregroundStyle(item.favorite ? .orange : .secondary)
            }.buttonStyle(.plain).help(item.favorite ? "Remove from Favorites" : "Add to Favorites")
            Button { store.onCopy?(item) } label: { Image(systemName: "doc.on.doc").frame(width: 20, height: 22) }
                .buttonStyle(.plain).help("Copy \(item.name)")
            Menu { actions } label: { Image(systemName: "ellipsis").frame(width: 20, height: 22) }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("Snippet actions")
        }
        .padding(.horizontal, 10).frame(height: 68)
        .background(Color.primary.opacity(hover ? 0.048 : 0), in: .rect(cornerRadius: 10))
        .overlay(alignment: drag.after ? .bottom : .top) {
            if drag.target == .snippet(item.id) {
                Capsule().fill(Color.accentColor).frame(height: 2)
            }
        }
        .opacity(drag.source == item.id ? 0.45 : 1)
        .contentShape(Rectangle()).onTapGesture { store.sheet = .edit(item) }
        .onHover { hover = $0 }
        .contextMenu { actions }
        .dropFrame(.snippet(item.id))
        .simultaneousGesture(
            DragGesture(minimumDistance: 5, coordinateSpace: .named("library"))
                .onChanged { drag.update(item.id, $0.location) }
                .onEnded { drag.finish(item.id, $0.location, store: store) }
        )
    }

    @ViewBuilder private var actions: some View {
        Button("Copy") { store.onCopy?(item) }
        Button("Edit…") { store.sheet = .edit(item) }
        Button(item.favorite ? "Remove from Favorites" : "Add to Favorites") { store.toggleFavorite(item.id) }
        Menu("Move to Folder") {
            Button("Unfiled") { store.move(item.id, to: .unfiled) }
            ForEach(store.library.folderList()) { row in
                Button(row.path) { store.move(item.id, to: .folder(row.id)) }
            }
        }
        if let position = list.firstIndex(where: { $0.id == item.id }) {
            if position > 0 {
                Button("Move Up") { store.change { $0.reorder(item.id, relativeTo: list[position-1].id, after: false, by: store.writer) } }
            }
            if position + 1 < list.count {
                Button("Move Down") { store.change { $0.reorder(item.id, relativeTo: list[position+1].id, after: true, by: store.writer) } }
            }
        }
        Divider()
        Button("Remove…", role: .destructive) { store.removal = item }
    }
}

struct SearchBox: View {
    @Binding var text: String
    let placeholder: String
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField(placeholder, text: $text).textFieldStyle(.plain)
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                    .buttonStyle(.plain).help("Clear search")
            }
        }
        .font(.system(size: 14)).padding(.horizontal, 12).frame(height: 36)
        .background(.primary.opacity(0.052), in: .rect(cornerRadius: 11))
    }
}
