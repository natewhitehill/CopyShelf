import SwiftUI

enum ShelfStyle {
    static let colors: [(String, Color)] = [
        ("blue", .blue), ("teal", .teal), ("green", .green), ("orange", .orange),
        ("red", .red), ("pink", .pink), ("purple", .purple), ("indigo", .indigo), ("gray", .gray)
    ]
    static let symbols = [
        "text.alignleft", "doc.on.doc", "globe", "link", "safari", "network",
        "envelope", "at", "phone", "message", "house", "mappin.and.ellipse",
        "building.2", "briefcase", "person", "person.2", "person.text.rectangle", "signature",
        "calendar", "clock", "book.closed", "doc.text", "quote.opening", "textformat",
        "bubble.left.and.bubble.right", "paperplane", "megaphone", "newspaper", "cart", "tag",
        "number", "chevron.left.forwardslash.chevron.right", "terminal", "curlybraces", "laptopcomputer", "iphone",
        "sparkles", "bolt", "bookmark", "heart", "flag", "star"
    ]
    static func color(_ name: String) -> Color { colors.first { $0.0 == name }?.1 ?? .blue }
}

struct ItemIcon: View {
    let item: Item
    var size: CGFloat = 32
    var body: some View {
        let color = ShelfStyle.color(item.tint)
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).fill(color.opacity(0.13))
            if item.emoji.isEmpty {
                Image(systemName: item.symbol).font(.system(size: size * 0.49, weight: .medium))
                    .foregroundStyle(color)
            } else {
                Text(item.emoji).font(.system(size: size * 0.56)).lineLimit(1)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct IconPicker: View {
    @Binding var item: Item
    @State private var custom = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                ForEach(ShelfStyle.colors, id: \.0) { name, color in
                    Button { item.tint = name } label: {
                        Circle().fill(color).frame(width: 21, height: 21)
                            .overlay {
                                if item.tint == name {
                                    Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(.white)
                                }
                            }
                    }.buttonStyle(.plain).help(name.capitalized)
                }
            }
            Divider()
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 6), spacing: 5) {
                ForEach(ShelfStyle.symbols, id: \.self) { symbol in
                    Button {
                        item.symbol = symbol
                        item.emoji = ""
                        custom = ""
                    } label: {
                        Image(systemName: symbol).font(.system(size: 16)).frame(width: 32, height: 30)
                            .background(RoundedRectangle(cornerRadius: 7).fill(item.symbol == symbol && item.emoji.isEmpty
                                        ? ShelfStyle.color(item.tint).opacity(0.2) : Color.clear))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).help(symbol)
                }
            }
            Divider()
            HStack {
                TextField("Emoji or initial", text: $custom)
                    .onChange(of: custom) { _, value in
                        let stripped = String(value.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1))
                        item.emoji = stripped
                        if stripped != value { custom = stripped }
                    }
                Button { NSApp.orderFrontCharacterPalette(nil) } label: { Image(systemName: "face.smiling") }
                    .help("Emoji & Symbols")
            }
        }
        .frame(width: 256)
        .padding(16)
        .onAppear { custom = item.emoji }
    }
}

struct ProblemNote: View {
    let text: String
    var body: some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
    }
}

struct ShortcutLabel: View {
    let text: String
    var body: some View {
        Text(text).font(.system(size: 11, weight: .medium)).monospacedDigit()
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6).padding(.vertical, 3)
            .background(.secondary.opacity(0.1), in: .rect(cornerRadius: 5))
            .fixedSize()
    }
}
