import AppKit

/// Um item do histórico de área de transferência.
enum ClipboardItem: Equatable {
    case text(String)
    case image(NSImage)

    static func == (lhs: ClipboardItem, rhs: ClipboardItem) -> Bool {
        switch (lhs, rhs) {
        case let (.text(a), .text(b)): return a == b
        case let (.image(a), .image(b)): return a === b   // identidade basta para dedup consecutivo
        default: return false
        }
    }

    /// Texto para exibir na lista.
    var previewText: String {
        switch self {
        case .text(let s):
            let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? s : trimmed
        case .image(let img):
            return "Imagem  \(Int(img.size.width))×\(Int(img.size.height))"
        }
    }

    var image: NSImage? {
        if case .image(let img) = self { return img }
        return nil
    }

    /// Escreve o item no pasteboard indicado (para colar).
    func write(to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        switch self {
        case .text(let s): pasteboard.setString(s, forType: .string)
        case .image(let img): pasteboard.writeObjects([img])
        }
    }
}
