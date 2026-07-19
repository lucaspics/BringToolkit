import AppKit

/// Módulo de histórico de área de transferência (estilo Windows + V), acionado por ⌘⇧V.
/// Guarda os últimos 10 itens (texto/imagem) e permite colar qualquer um deles.
final class ClipboardHistoryFeature: Feature {
    let name = "Clipboard History (⌘⇧V)"

    private let store = ClipboardStore(capacity: 10)
    private let monitor = ClipboardMonitor()
    private lazy var controller = ClipboardController(store: store, monitor: monitor)
    private let hotkey = ClipboardHotkeyManager()
    private var retryTimer: Timer?

    func start() {
        // IMPORTANTE: força a criação do controller (e do NSPanel dentro dele) aqui, na main
        // thread. Sem isto, o `lazy` seria inicializado no primeiro acesso — que vem do closure
        // `isOpen` na thread do tap — criando um NSPanel fora da main e abortando o app.
        _ = controller

        // O monitoramento do pasteboard não exige permissão — começa já.
        monitor.onChange = { [weak self] item in self?.store.add(item) }
        monitor.start()

        hotkey.isOpen   = { [weak self] in self?.controller.isOpen ?? false }
        hotkey.onOpen   = { [weak self] in self?.controller.open() }
        hotkey.onNext   = { [weak self] in self?.controller.next() }
        hotkey.onPrev   = { [weak self] in self?.controller.prev() }
        hotkey.onPaste  = { [weak self] in self?.controller.paste() }
        hotkey.onCancel = { [weak self] in self?.controller.cancel() }
        hotkey.onSelect = { [weak self] index in self?.controller.select(index) }

        applyShortcut()
        NotificationCenter.default.addObserver(
            forName: SettingsStore.didChange, object: nil, queue: .main
        ) { [weak self] _ in self?.applyShortcut() }

        // O atalho global e a colagem simulada exigem Acessibilidade.
        if PermissionsManager.ensureAccessibility(prompt: false), hotkey.start() {
            NSLog("[BringToolkit] \(name): atalho ativo.")
        } else {
            NSLog("[BringToolkit] \(name): aguardando permissão de Acessibilidade…")
            scheduleStart()
        }
    }

    private func applyShortcut() {
        let combo = SettingsStore.shared.clipboardCombo
        hotkey.requiredModifiers = combo.cgFlags
        hotkey.triggerKeyCode = Int64(combo.keyCode)
    }

    private func scheduleStart() {
        retryTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            guard PermissionsManager.ensureAccessibility(prompt: false) else { return }
            if self.hotkey.start() {
                NSLog("[BringToolkit] \(self.name): atalho ativo.")
                t.invalidate()
            }
        }
    }
}
