import AppKit

/// Módulo de ditado por voz (estilo Wispr Flow, 100% gratuito/offline):
/// segurar o atalho (padrão ⌥Space) → HUD com ondas de áudio → soltar →
/// texto transcrito e refinado é inserido no app em foco.
final class VoiceFlowFeature: Feature {
    let name = "Voice Flow"

    private let hotkey = PushToTalkHotkeyManager()
    private let controller = VoiceFlowController()

    func start() {
        applySettings()

        hotkey.onStart = { [weak self] in self?.controller.beginDictation() }
        hotkey.onStop = { [weak self] in self?.controller.endDictation() }

        if !hotkey.start() {
            NSLog("[VoiceFlow] Falha ao criar event tap — falta Acessibilidade?")
        }

        NotificationCenter.default.addObserver(
            forName: SettingsStore.didChange, object: nil, queue: .main
        ) { [weak self] _ in
            self?.applySettings()
        }
    }

    private func applySettings() {
        let combo = SettingsStore.shared.voiceFlowCombo
        hotkey.requiredModifiers = combo.cgFlags
        hotkey.triggerKeyCode = Int64(combo.keyCode)
    }
}
