import AppKit

/// Módulo de remapeamento de teclas (estilo Karabiner simples): troca uma tecla por outra.
/// Configurável na janela de Ajustes.
final class KeyRemapFeature: Feature {
    let name = "Key Remap"

    private let remapper = KeyRemapper()
    private var retryTimer: Timer?

    func start() {
        // Limpa bindings de navegação que uma versão antiga possa ter deixado no
        // DefaultKeyBinding.dict (o remapeamento de texto foi delegado ao Karabiner).
        KeyBindingsManager.removeManagedBindings()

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
                // Une as exceções por-app definidas pelo usuário (Ajustes) às built-in da regra.
                let userExclusions = Set(SettingsStore.shared.exclusions(for: id))
                rules.append(contentsOf: preset.rules.map { rule in
                    var r = rule
                    r.excludeBundleIDs.formUnion(userExclusions)
                    return r
                })
                actions.append(contentsOf: preset.actionBindings.map { binding in
                    var b = binding
                    b.excludeBundleIDs.formUnion(userExclusions)
                    return b
                })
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
