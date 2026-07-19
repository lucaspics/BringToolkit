import AppKit

/// Módulo de remapeamento de teclas (estilo Karabiner simples): troca uma tecla por outra.
/// Configurável na janela de Ajustes.
final class KeyRemapFeature: Feature {
    let name = "Key Remap"

    private let remapper = KeyRemapper()
    private var retryTimer: Timer?

    func start() {
        applyRemaps()
        NotificationCenter.default.addObserver(
            forName: SettingsStore.didChange, object: nil, queue: .main
        ) { [weak self] _ in self?.applyRemaps() }

        if PermissionsManager.ensureAccessibility(prompt: false), remapper.start() {
            NSLog("[BringToolkit] \(name): tap ativo.")
        } else {
            NSLog("[BringToolkit] \(name): aguardando permissão de Acessibilidade…")
            scheduleStart()
        }
    }

    private func applyRemaps() {
        // Remaps manuais (globais) + regras dos presets ativos.
        var rules = SettingsStore.shared.keyRemaps.map {
            RemapRule(from: $0.from, to: $0.to, onlyBundleID: nil)
        }
        var actions: [ActionBinding] = []
        for id in SettingsStore.shared.enabledPresets {
            if let preset = WindowsPreset(rawValue: id) {
                rules.append(contentsOf: preset.rules)
                actions.append(contentsOf: preset.actionBindings)
            }
        }
        remapper.setRules(rules)
        remapper.setActionBindings(actions)
    }

    private func scheduleStart() {
        retryTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            guard PermissionsManager.ensureAccessibility(prompt: false) else { return }
            if self.remapper.start() {
                NSLog("[BringToolkit] \(self.name): tap ativo.")
                t.invalidate()
            }
        }
    }
}
