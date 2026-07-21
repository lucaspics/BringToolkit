import Foundation

/// Preferências persistentes do toolkit (atalhos). Notifica quando muda.
final class SettingsStore {
    static let shared = SettingsStore()
    static let didChange = Notification.Name("BringToolkitSettingsDidChange")

    private let defaults = UserDefaults.standard
    private let switcherKey = "switcherCombo"
    private let clipboardKey = "clipboardCombo"
    private let voiceFlowKey = "voiceFlowCombo"
    private let voiceFlowLLMKey = "voiceFlowLLMEnabled"
    private let remapsKey = "keyRemaps"
    private let presetsKey = "enabledPresets"
    private let exclusionsKey = "presetExclusions"

    var switcherCombo: KeyCombo {
        didSet { persist(switcherCombo, key: switcherKey); notify() }
    }
    var clipboardCombo: KeyCombo {
        didSet { persist(clipboardCombo, key: clipboardKey); notify() }
    }
    /// Atalho push-to-talk do ditado por voz (segurar para falar).
    var voiceFlowCombo: KeyCombo {
        didSet { persist(voiceFlowCombo, key: voiceFlowKey); notify() }
    }
    /// Polir o texto ditado com um LLM local (Ollama), quando disponível.
    var voiceFlowLLMEnabled: Bool {
        didSet { defaults.set(voiceFlowLLMEnabled, forKey: voiceFlowLLMKey); notify() }
    }
    var keyRemaps: [KeyRemap] {
        didSet { persist(keyRemaps, key: remapsKey); notify() }
    }
    /// Ids (rawValue) dos presets "estilo Windows" ativos.
    var enabledPresets: Set<String> {
        didSet { defaults.set(Array(enabledPresets), forKey: presetsKey); notify() }
    }
    /// Apps (bundle id) onde CADA preset não deve ser aplicado. presetID → [bundle ids].
    var presetExclusions: [String: [String]] {
        didSet { defaults.set(presetExclusions, forKey: exclusionsKey); notify() }
    }

    private init() {
        switcherCombo = Self.load(switcherKey, from: defaults) ?? .defaultSwitcher
        clipboardCombo = Self.load(clipboardKey, from: defaults) ?? .defaultClipboard
        voiceFlowCombo = Self.load(voiceFlowKey, from: defaults) ?? .defaultVoiceFlow
        voiceFlowLLMEnabled = defaults.bool(forKey: voiceFlowLLMKey)
        keyRemaps = Self.loadArray(remapsKey, from: defaults) ?? []
        let storedPresets = Set(defaults.stringArray(forKey: presetsKey) ?? [])
        var presets = storedPresets
        // Migração: o ⌘Space passou a abrir o Launchpad (era Terminal).
        if presets.remove("openTerminal") != nil { presets.insert("openLaunchpad") }
        // Migração: presets de texto (editing/homeEnd/wordJump/save) foram descontinuados
        // (delegados ao Karabiner) — remove ids órfãos para não contarem/persistirem.
        let validPresetIDs = Set(WindowsPreset.allCases.map { $0.rawValue })
        presets = presets.intersection(validPresetIDs)
        if presets != storedPresets {
            defaults.set(Array(presets), forKey: presetsKey)
        }
        enabledPresets = presets

        var loadedExclusions = (defaults.dictionary(forKey: exclusionsKey) as? [String: [String]]) ?? [:]
        if let ex = loadedExclusions.removeValue(forKey: "openTerminal") { loadedExclusions["openLaunchpad"] = ex }
        // Remove exceções de presets que não existem mais (ex.: o seed antigo do WhatsApp
        // no homeEnd, agora sem efeito).
        let cleanedExclusions = loadedExclusions.filter { validPresetIDs.contains($0.key) }
        if cleanedExclusions.count != loadedExclusions.count {
            loadedExclusions = cleanedExclusions
            defaults.set(loadedExclusions, forKey: exclusionsKey)
        }
        presetExclusions = loadedExclusions
    }

    // MARK: - Exceções por preset

    func exclusions(for presetID: String) -> [String] {
        presetExclusions[presetID] ?? []
    }

    func addExclusion(_ bundleID: String, to presetID: String) {
        var list = presetExclusions[presetID] ?? []
        guard !list.contains(bundleID) else { return }
        list.append(bundleID)
        presetExclusions[presetID] = list
    }

    func removeExclusion(_ bundleID: String, from presetID: String) {
        guard var list = presetExclusions[presetID] else { return }
        list.removeAll { $0 == bundleID }
        if list.isEmpty { presetExclusions[presetID] = nil } else { presetExclusions[presetID] = list }
    }

    func isPresetEnabled(_ id: String) -> Bool { enabledPresets.contains(id) }

    func setPreset(_ id: String, enabled: Bool) {
        if enabled { enabledPresets.insert(id) } else { enabledPresets.remove(id) }
    }

    func addRemap(from: KeyCombo, to: KeyCombo) {
        var list = keyRemaps.filter { $0.from != from }   // um destino por acorde de origem
        list.append(KeyRemap(from: from, to: to))
        keyRemaps = list
    }

    func removeRemap(id: String) {
        keyRemaps = keyRemaps.filter { $0.id != id }
    }

    func resetToDefaults() {
        switcherCombo = .defaultSwitcher
        clipboardCombo = .defaultClipboard
        voiceFlowCombo = .defaultVoiceFlow
        voiceFlowLLMEnabled = false
        keyRemaps = []
        enabledPresets = []
        presetExclusions = [:]
    }

    private func persist<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: key)
        }
    }

    private func notify() {
        NotificationCenter.default.post(name: Self.didChange, object: self)
    }

    private static func load(_ key: String, from defaults: UserDefaults) -> KeyCombo? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(KeyCombo.self, from: data)
    }

    private static func loadArray(_ key: String, from defaults: UserDefaults) -> [KeyRemap]? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode([KeyRemap].self, from: data)
    }
}

/// Portão global para suspender os atalhos enquanto o usuário grava um novo atalho
/// na janela de Ajustes (senão apertar ⌥Tab durante a gravação dispararia o switcher).
enum HotkeyGate {
    static var suspended = false
}

/// Portão global para o monitor de clipboard ignorar mudanças transitórias no pasteboard
/// (ex.: o ditado por voz escreve o transcript, cola e restaura o conteúdo anterior —
/// nada disso deve entrar no Histórico do Clipboard).
enum PasteboardGate {
    static var suppressed = false
}
