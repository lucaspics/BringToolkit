import AppKit
import CoreGraphics

/// Orquestra o HUD do histórico e a colagem do item escolhido.
final class ClipboardController {
    private let store: ClipboardStore
    private let monitor: ClipboardMonitor
    private let panel = ClipboardPanel()

    private var selectedIndex = 0
    private(set) var isOpen = false
    private var outsideClickMonitor: Any?

    init(store: ClipboardStore, monitor: ClipboardMonitor) {
        self.store = store
        self.monitor = monitor
        panel.onSelectItem = { [weak self] index in self?.select(index) }
        panel.onHoverItem = { [weak self] index in self?.highlight(index) }
    }

    /// Move o destaque para `index` sem colar (usado pelo hover do mouse).
    func highlight(_ index: Int) {
        guard isOpen, store.items.indices.contains(index) else { return }
        selectedIndex = index
        panel.update(selectedIndex: index)
    }

    func open() {
        guard !store.items.isEmpty else { NSSound.beep(); return }
        selectedIndex = 0
        isOpen = true
        panel.present(items: store.items, selectedIndex: selectedIndex)

        // Clique em qualquer lugar fora do painel (outro app/janela) fecha o HUD.
        // Cliques nas linhas são eventos locais — não disparam este monitor global.
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] _ in
            self?.cancel()
        }
    }

    func next() { move(by: 1) }
    func prev() { move(by: -1) }

    func select(_ index: Int) {
        guard isOpen, store.items.indices.contains(index) else { return }
        selectedIndex = index
        paste()
    }

    func paste() {
        guard isOpen, store.items.indices.contains(selectedIndex) else { return }
        let item = store.items[selectedIndex]
        hide()

        // Item colado passa a ser o mais recente (topo da lista na próxima abertura).
        store.add(item)

        item.write(to: NSPasteboard.general)
        monitor.ignorePendingChange()

        // Cola no app em foco (o painel é nonactivating, então o foco não mudou).
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            PasteSimulator.paste()
        }
    }

    func cancel() {
        if isOpen { hide() }
    }

    private func move(by delta: Int) {
        guard isOpen, !store.items.isEmpty else { return }
        let n = store.items.count
        selectedIndex = ((selectedIndex + delta) % n + n) % n
        panel.update(selectedIndex: selectedIndex)
    }

    private func hide() {
        isOpen = false
        panel.dismiss()
        if let monitor = outsideClickMonitor {
            NSEvent.removeMonitor(monitor)
            outsideClickMonitor = nil
        }
    }
}

/// Simula ⌘V para colar no app em foco.
enum PasteSimulator {
    static func paste() {
        let source = CGEventSource(stateID: .combinedSessionState)
        let vKey: CGKeyCode = 9
        let down = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: true)
        let up = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: false)
        down?.flags = .maskCommand
        up?.flags = .maskCommand
        down?.post(tap: .cgAnnotatedSessionEventTap)
        up?.post(tap: .cgAnnotatedSessionEventTap)
    }
}
