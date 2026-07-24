import AppKit

/// Módulo do seletor de janelas estilo Alt+Tab (⌥Tab).
/// Conecta o atalho global (`HotkeyManager`) ao controlador do HUD (`SwitcherController`).
final class WindowSwitcherFeature: Feature {
    let name = "Window Switcher (⌥Tab)"

    private let hotkey = HotkeyManager()
    private let switcher = SwitcherController()
    private var retryTimer: Timer?

    func start() {
        hotkey.onInvoke  = { [weak self] in self?.switcher.invoke() }
        hotkey.onReverse = { [weak self] in self?.switcher.reverse() }
        hotkey.onCommit  = { [weak self] in self?.switcher.commit() }
        hotkey.onCancel  = { [weak self] in self?.switcher.cancel() }
        hotkey.isActive  = { [weak self] in self?.switcher.isVisible ?? false }

        // Rastreia a ordem de foco (MRU) para o ⌥Tab seguir as janelas usadas por último.
        MRUTracker.shared.start()

        applyShortcut()
        NotificationCenter.default.addObserver(
            forName: SettingsStore.didChange, object: nil, queue: .main
        ) { [weak self] _ in self?.applyShortcut() }

        // O event tap exige Acessibilidade; se ainda não houver, faz polling até liberar.
        if PermissionsManager.ensureAccessibility(prompt: false), hotkey.start() {
            NSLog("[BringToolkit] \(name): event tap ativo.")
        } else {
            NSLog("[BringToolkit] \(name): aguardando permissão de Acessibilidade…")
            scheduleStart()
        }
    }

    private func applyShortcut() {
        let combo = SettingsStore.shared.switcherCombo
        hotkey.requiredModifiers = combo.cgFlags
        hotkey.cycleKeyCode = Int64(combo.keyCode)
    }

    private func scheduleStart() {
        retryTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            guard PermissionsManager.ensureAccessibility(prompt: false) else { return }
            if self.hotkey.start() {
                NSLog("[BringToolkit] \(self.name): event tap ativo.")
                t.invalidate()
            }
        }
    }
}
