import AppKit

/// Observa o NSPasteboard por polling do `changeCount` e emite cada novo conteúdo.
/// Não exige permissões especiais.
final class ClipboardMonitor {
    var onChange: ((ClipboardItem) -> Void)?

    private let pasteboard = NSPasteboard.general
    private var lastChangeCount: Int
    private var timer: Timer?

    init() {
        lastChangeCount = pasteboard.changeCount
    }

    func start() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
            self?.poll()
        }
    }

    /// Marca a mudança atual como já vista. Usar logo após escrevermos nós mesmos no
    /// pasteboard (ao colar), para não re-registrar o próprio item.
    func ignorePendingChange() {
        lastChangeCount = pasteboard.changeCount
    }

    private func poll() {
        let count = pasteboard.changeCount
        guard count != lastChangeCount else { return }
        lastChangeCount = count

        // Mudança transitória (ex.: ditado por voz colando o transcript) — marca como
        // vista e não registra no histórico.
        if PasteboardGate.suppressed { return }

        if let str = pasteboard.string(forType: .string),
           !str.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            onChange?(.text(str))
        } else if let image = NSImage(pasteboard: pasteboard) {
            onChange?(.image(image))
        }
    }
}
