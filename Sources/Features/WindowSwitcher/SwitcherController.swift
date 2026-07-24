import AppKit

/// Orquestra o ciclo: mostrar o HUD, navegar entre janelas e ativar a escolhida.
final class SwitcherController {
    private let panel = SwitcherPanel()
    private var windows: [WindowInfo] = []
    private var selectedIndex = 0
    private var generation = 0        // invalida capturas de thumbnail de sessões antigas
    private(set) var isVisible = false

    init() {
        // Mouse: hover destaca a janela; clique seleciona e ativa.
        panel.onHoverItem = { [weak self] index in self?.hoverSelect(index) }
        panel.onSelectItem = { [weak self] index in self?.clickSelect(index) }
    }

    // MARK: - Mouse

    /// Hover: move o destaque para a célula sob o cursor (sem ativar).
    private func hoverSelect(_ index: Int) {
        guard isVisible, windows.indices.contains(index) else { return }
        selectedIndex = index
        panel.update(selectedIndex: index)
    }

    /// Clique: seleciona e ativa a janela (igual a soltar ⌥).
    private func clickSelect(_ index: Int) {
        guard isVisible, windows.indices.contains(index) else { return }
        selectedIndex = index
        commit()
    }

    // MARK: - Ações do atalho

    /// ⌥Tab: abre o HUD (seleciona a janela anterior) ou avança se já estiver aberto.
    func invoke() {
        if isVisible {
            advance(by: 1)
        } else {
            show(startAtPreviousWindow: true)
        }
    }

    /// ⌥⇧Tab: abre o HUD (seleciona a última) ou volta se já estiver aberto.
    func reverse() {
        if isVisible {
            advance(by: -1)
        } else {
            show(startAtPreviousWindow: false)
        }
    }

    /// Soltar ⌥: ativa a janela selecionada e fecha o HUD.
    func commit() {
        guard isVisible else { return }
        let target = windows.indices.contains(selectedIndex) ? windows[selectedIndex] : nil
        hide()
        if let target {
            // Promove já, sem esperar a notificação de ativação (que chega assíncrona).
            MRUTracker.shared.promote(target.windowID)
            WindowEnumerator.activate(target)
        }
    }

    /// Esc: fecha sem trocar de janela.
    func cancel() {
        if isVisible { hide() }
    }

    // MARK: - Interno

    private func show(startAtPreviousWindow: Bool) {
        let list = WindowEnumerator.currentWindows()
        guard !list.isEmpty else { NSSound.beep(); return }

        // Ordena por uso mais recente (estilo Windows), em vez da z-order crua.
        windows = MRUTracker.shared.ordered(list)
        generation += 1
        // Índice 0 = janela da frente; 1 = janela anterior (default estilo Alt+Tab).
        selectedIndex = startAtPreviousWindow
            ? min(1, windows.count - 1)
            : windows.count - 1

        isVisible = true
        panel.present(windows: windows, selectedIndex: selectedIndex)
        captureThumbnails(for: generation)
    }

    private func advance(by delta: Int) {
        guard !windows.isEmpty else { return }
        let n = windows.count
        selectedIndex = ((selectedIndex + delta) % n + n) % n
        panel.update(selectedIndex: selectedIndex)
    }

    private func hide() {
        isVisible = false
        panel.dismiss()
        windows = []
    }

    private func captureThumbnails(for gen: Int) {
        for (index, win) in windows.enumerated() {
            let id = win.windowID
            Task {
                let image = await ThumbnailCapturer.capture(windowID: id, maxDimension: 720)
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.isVisible, self.generation == gen else { return }
                    guard self.windows.indices.contains(index) else { return }
                    self.windows[index].thumbnail = image
                    self.panel.updateThumbnail(image, at: index)
                }
            }
        }
    }
}
