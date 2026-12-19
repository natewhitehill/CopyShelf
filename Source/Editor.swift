import SwiftUI
import ServiceManagement

struct ItemEditor: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    let original: Item
    @State private var item: Item
    @State private var key: HotKey?
    @State private var choosingIcon = false
    @State private var error: String?
    @FocusState private var focus: Field?
    private enum Field { case title, body }

    init(_ item: Item, shortcut: HotKey?) {
        self.original = item
        _item = State(initialValue: item)
        _key = State(initialValue: shortcut)
    }

    private var isNew: Bool { original.modified == 0 && original.writer.isEmpty && original.name.isEmpty }
    private var title: String {
        if item.isFolder { return isNew ? "New Folder" : "Edit Folder" }
        return isNew ? "New Snippet" : "Edit Snippet"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text(title).font(.title2.weight(.semibold))
                Spacer()
                if !item.isFolder {
                    Button { item.favorite.toggle() } label: {
                        Image(systemName: item.favorite ? "star.fill" : "star")
                            .foregroundStyle(item.favorite ? .orange : .secondary)
                            .font(.system(size: 15)).frame(width: 24, height: 24)
                    }.buttonStyle(.plain).help(item.favorite ? "Remove from Favorites" : "Add to Favorites")
                    .accessibilityLabel("Favorite").accessibilityValue(item.favorite ? "Yes" : "No")
                }
            }
            HStack(spacing: 13) {
                if item.isFolder { ItemIcon(item: item, size: 44) }
                else {
                    Button { choosingIcon.toggle() } label: {
                        ItemIcon(item: item, size: 46)
                            .overlay(alignment: .bottomTrailing) {
                                Image(systemName: "chevron.down.circle.fill").symbolRenderingMode(.palette)
                                    .foregroundStyle(.white, .gray).font(.system(size: 13))
                                    .offset(x: 2, y: 2)
                            }
                    }.buttonStyle(.plain).help("Choose an icon and color")
                        .accessibilityLabel("Choose an icon and color")
                        .popover(isPresented: $choosingIcon) { IconPicker(item: $item) }
                }
                VStack(alignment: .leading, spacing: 5) {
                    Text("Name").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    TextField(item.isFolder ? "Folder name" : "E.g. Work email", text: $item.name)
                        .accessibilityLabel("Name").focused($focus, equals: .title)
                        .textFieldStyle(.roundedBorder).controlSize(.large)
                        .onSubmit { if !item.isFolder { focus = .body } }
                }
            }
            if !item.isFolder {
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text("Text to copy").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                        Spacer()
                        Text("\(item.text.count) characters").foregroundStyle(.tertiary).font(.caption)
                    }
                    PlainTextEditor(text: $item.text)
                        .frame(height: 152)
                        .padding(6)
                        .background(Color(nsColor: .textBackgroundColor), in: .rect(cornerRadius: 9))
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(.quaternary))
                        .focused($focus, equals: .body)
                }
            }
            VStack(spacing: 12) {
                HStack {
                    Text(item.isFolder ? "Parent folder" : "Folder")
                    Spacer()
                    Picker("Folder", selection: $item.parent) {
                        Text(item.isFolder ? "Top level" : "Unfiled").tag(nil as UUID?)
                        ForEach(store.library.folderList(excluding: item.id)) { row in
                            Text(row.path).tag(Optional(row.id))
                        }
                    }.labelsHidden().frame(maxWidth: 255)
                }
                if !item.isFolder {
                    Divider()
                    HStack(alignment: .firstTextBaseline) {
                        Text("Copy shortcut")
                        Spacer()
                        Recorder(key: $key)
                    }
                }
            }
            if let error { ProblemNote(text: error) }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(isNew ? (item.isFolder ? "Create Folder" : "Save Snippet") : "Save Changes") { save() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(store.recording || item.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                              (!item.isFolder && item.text.isEmpty))
                    .help("Save with Command + Return")
            }.controlSize(.large)
        }
        .padding(24).frame(width: 484)
        .interactiveDismissDisabled()
        .onAppear { focus = .title }
    }

    private func save() {
        do {
            try store.save(item, original: original, shortcut: key)
            dismiss()
            store.toast(isNew ? (item.isFolder ? "Folder created" : "Snippet saved") : "Changes saved")
        } catch { self.error = error.localizedDescription }
    }
}

// Plain NSTextView preserves straight quotes, dashes, indentation and URLs verbatim.
struct PlainTextEditor: NSViewRepresentable {
    @Binding var text: String

    final class Coordinator: NSObject, NSTextViewDelegate {
        var binding: Binding<String>
        init(_ value: Binding<String>) { binding = value }
        func textDidChange(_ notification: Notification) {
            if let view = notification.object as? NSTextView { binding.wrappedValue = view.string }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator($text) }
    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        let editor = scroll.documentView as! NSTextView
        editor.delegate = context.coordinator
        editor.isRichText = false
        editor.importsGraphics = false
        editor.isAutomaticLinkDetectionEnabled = false
        editor.isAutomaticTextReplacementEnabled = false
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.isAutomaticSpellingCorrectionEnabled = false
        editor.isContinuousSpellCheckingEnabled = false
        editor.isAutomaticDataDetectionEnabled = false
        editor.allowsUndo = true
        editor.drawsBackground = false
        scroll.drawsBackground = false
        editor.font = .systemFont(ofSize: 14)
        editor.textContainerInset = NSSize(width: 2, height: 4)
        editor.setAccessibilityLabel("Text to copy")
        editor.string = text
        return scroll
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) {
        if let editor = scroll.documentView as? NSTextView, editor.string != text { editor.string = text }
    }
}
