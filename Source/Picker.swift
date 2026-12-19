import SwiftUI
import Carbon.HIToolbox

@MainActor
final class PickerState: ObservableObject {
    @Published var query = "" { didSet { selection = 0 } }
    @Published var folder: UUID?
    @Published var selection = 0
    @Published var focusToken = 0
    weak var store: Store?
    var close: () -> Void = {}
    var manage: (EditorRequest?) -> Void = { _ in }
    var isSearching: Bool { !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var rows: [Item] { store?.library.pickerRows(in: folder, query: query) ?? [] }

    func reset() {
        query = ""
        folder = nil
        selection = 0
        focusToken += 1
    }

    func select(_ item: Item) {
        if item.isFolder {
            folder = item.id
            query = ""
            focusToken += 1
        } else {
            store?.onCopy?(item)
        }
    }

    func back() {
        guard let id = folder, let library = store?.library, let current = library[id] else { reset(); return }
        folder = library.parent(of: current)
        query = ""
        selection = rows.firstIndex { $0.id == id } ?? 0
        focusToken += 1
    }

    func keyDown(_ event: NSEvent) -> Bool {
        let options = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if options.contains(.command) {
            if let key = event.charactersIgnoringModifiers, let digit = Int(key), digit > 0, digit < 10 {
                let snippets = rows.filter { !$0.isFolder }
                if digit <= snippets.count { select(snippets[digit - 1]) } else { NSSound.beep() }
                return true
            }
            switch event.keyCode {
            case UInt16(kVK_ANSI_N):
                manage(.edit(options.contains(.shift) ? .folder(parent: folder) : Item(parent: folder)))
            case UInt16(kVK_ANSI_Comma): manage(.settings)
            case UInt16(kVK_ANSI_F): focusToken += 1
            case UInt16(kVK_ANSI_M): manage(nil)
            default: return false
            }
            return true
        }
        guard options.isEmpty else { return false }
        let current = rows
        switch Int(event.keyCode) {
        case kVK_Escape:
            if !query.isEmpty { query = "" } else if folder != nil { back() } else { close() }
        case kVK_UpArrow, kVK_DownArrow:
            if !current.isEmpty {
                selection = (selection + (event.keyCode == kVK_UpArrow ? -1 : 1) + current.count) % current.count
            }
        case kVK_LeftArrow, kVK_Delete:
            if query.isEmpty, folder != nil { back() } else { return false }
        case kVK_RightArrow:
            if query.isEmpty, current.indices.contains(selection), current[selection].isFolder {
                select(current[selection])
            } else { return false }
        case kVK_Return, kVK_ANSI_KeypadEnter:
            if current.indices.contains(selection) { select(current[selection]) }
        default: return false
        }
        return true
    }
}

struct PickerPanel: View {
    @EnvironmentObject private var store: Store
    @ObservedObject var state: PickerState
    @FocusState private var searching: Bool

    var body: some View {
        let items = state.rows
        let numbers = Dictionary(uniqueKeysWithValues: items.filter { !$0.isFolder }.prefix(9).enumerated().map { ($1.id, $0 + 1) })
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                if let folder = state.folder, let item = store.library[folder], !state.isSearching {
                    Button(action: state.back) { Image(systemName: "chevron.left").frame(width: 20, height: 23) }
                        .buttonStyle(.plain).help("Back")
                    Text(item.name).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                } else {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 27, height: 27)
                    Text("CopyShelf").font(.system(size: 15, weight: .semibold))
                }
                Spacer()
                if store.syncFailure != nil || !store.keyFailures.isEmpty {
                    Button { state.manage(.settings) } label: { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
                        .buttonStyle(.plain).help("Check settings")
                }
                Menu {
                    Button("New Snippet…") { state.manage(.edit(Item(parent: state.folder))) }.keyboardShortcut("n")
                    Button("New Folder…") { state.manage(.edit(.folder(parent: state.folder))) }.keyboardShortcut("n", modifiers: [.command, .shift])
                    Divider()
                    Button("Manage Snippets…") { state.manage(nil) }.keyboardShortcut("m")
                    Button("Settings…") { state.manage(.settings) }.keyboardShortcut(",")
                    Divider()
                    Button("Quit CopyShelf") { NSApp.terminate(nil) }.keyboardShortcut("q")
                } label: { Image(systemName: "ellipsis.circle").font(.system(size: 16)) }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .help("More actions").accessibilityLabel("CopyShelf menu")
            }.padding(.horizontal, 15).frame(height: 46)
            SearchBox(text: $state.query, placeholder: "Search all snippets").focused($searching)
                .padding(.horizontal, 12).padding(.bottom, 5)
            if let error = store.loadFailure {
                ProblemNote(text: error).padding()
            } else if items.isEmpty {
                VStack(spacing: 7) {
                    Image(systemName: state.isSearching ? "magnifyingglass" : "folder")
                        .font(.system(size: 25)).foregroundStyle(.tertiary)
                    Text(state.isSearching ? "No matching snippets" : "This folder is empty").font(.headline)
                    Text(state.isSearching ? "Try a different name or phrase." : "Use New Snippet to add one.").foregroundStyle(.secondary)
                }.frame(height: 142)
            } else {
                ScrollViewReader { reader in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                                let group = category(item)
                                if index == 0 || category(items[index-1]) != group {
                                    Text(group).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                                        .padding(.leading, 9).frame(height: 27)
                                }
                                pickerRow(item, index: index, number: numbers[item.id]).id(item.id)
                            }
                        }.padding(.horizontal, 8)
                    }
                    .frame(height: height(items))
                    .onChange(of: state.selection) { _, selected in
                        if items.indices.contains(selected) { reader.scrollTo(items[selected].id) }
                    }
                    .onChange(of: state.query) { _, _ in
                        if let first = items.first { reader.scrollTo(first.id, anchor: .top) }
                    }
                }
            }
            Divider().padding(.horizontal, 12).padding(.top, 7)
            HStack {
                Button { state.manage(.edit(Item(parent: state.folder))) } label: {
                    Label("New Snippet", systemImage: "plus").fontWeight(.medium)
                }.buttonStyle(.glass).disabled(store.loadFailure != nil)
                Spacer()
                Button { state.manage(nil) } label: {
                    Label("Manage", systemImage: "square.grid.2x2")
                }.buttonStyle(.plain).foregroundStyle(.secondary).help("Manage snippets")
                Button { state.manage(.settings) } label: {
                    Image(systemName: "gearshape").frame(width: 23, height: 22)
                }.buttonStyle(.plain).foregroundStyle(.secondary).help("Settings")
            }.padding(.horizontal, 14).frame(height: 50)
        }
        .frame(width: 354)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { searching = true }
        .onChange(of: state.focusToken) { _, _ in searching = true }
        .onChange(of: store.library) { _, next in
            if let id = state.folder, next[id] == nil { state.reset() }
            if state.selection >= state.rows.count { state.selection = 0 }
        }
    }

    private func category(_ item: Item) -> String {
        if state.isSearching { return "Search results" }
        if item.isFolder { return "Folders" }
        if state.folder == nil && item.favorite { return "Favorites" }
        return "Snippets"
    }

    private func height(_ items: [Item]) -> CGFloat {
        var sum: CGFloat = 0
        var last = ""
        for item in items {
            let group = category(item)
            if group != last { sum += 27; last = group }
            sum += item.isFolder ? 38 : 52
        }
        return min(373, sum + 2)
    }

    private func pickerRow(_ item: Item, index: Int, number: Int?) -> some View {
        Button { state.select(item) } label: {
            HStack(spacing: 10) {
                if item.isFolder {
                    Image(systemName: "folder").font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Color.accentColor).frame(width: 31)
                    Text(item.name).lineLimit(1).font(.system(size: 13, weight: .medium))
                    Spacer()
                    Text("\(store.library.filtered(.folder(item.id)).count)").font(.caption).foregroundStyle(.secondary)
                    Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
                } else {
                    ItemIcon(item: item, size: 31)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                        Text(verbatim: item.preview).lineLimit(1).font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                    if let key = store.keys[item.id.uuidString] { ShortcutLabel(text: key.display) }
                    else if let number { ShortcutLabel(text: "⌘\(number)") }
                }
            }
            .padding(.horizontal, 10)
            .frame(height: item.isFolder ? 38 : 52)
            .background(Color.accentColor.opacity(state.selection == index ? 0.145 : 0), in: .rect(cornerRadius: 10))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onContinuousHover { phase in
            if case .active = phase, state.selection != index { state.selection = index }
        }
        .accessibilityLabel((item.isFolder ? "Open " : "Copy ") + item.name)
        .contextMenu {
            if !item.isFolder {
                Button("Copy") { state.select(item) }
                Button(item.favorite ? "Remove from Favorites" : "Add to Favorites") { store.toggleFavorite(item.id) }
            } else {
                Button("New Subfolder…") { state.manage(.edit(.folder(parent: item.id))) }
            }
            Button("Edit…") { state.manage(.edit(item)) }
        }
    }
}
